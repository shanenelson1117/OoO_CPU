# OoO_CPU v2: Pipeline Layout

The stages of the planned core and the data each stage reads, produces and passes on. This is a starting layout for the spec (`implementation_plan.md` §3), not the spec itself. Points the spec has to settle are marked **Decide:**.

Assumptions from the plan: physical register file with tag-only wakeup, decoupled FDIP frontend with an FTQ, checkpoints with branch masks, out-of-order loads, VIPT L1 caches, Sv32. Scalar (1 wide) to start; with width W, every per-instruction field below becomes W lanes.

---

## 1. Overview

```
 FRONTEND (decoupled; runs ahead)                     BACKEND (in order)              (out of order)                         (in order)
 ┌───────────────────┐   ┌─────┐  ┌──────────────────┐  ┌──────┐  ┌──────┐  ┌────────┐   ┌───────┐ ┌──────┐ ┌───────┐ ┌────┐   ┌────────┐
 │ BPU  B0 → B1 → B2 │──►│ FTQ │─►│ F1 → F2 → F3     │─►│ IBUF │─►│  D   │─►│   R    │─► │ IQ:   │►│  RR  │►│  EX   │►│ WB │ ─►│ COMMIT │
 │ (predict blocks)  │   │     │  │ ITLB+I$, predecode│  │      │  │decode│  │rename +│   │wakeup/│ │PRF   │ │ALU/BR/│ │PRF │   │ ROB    │
 └───────────────────┘   │     │  └──────────────────┘  └──────┘  └──────┘  │dispatch│   │select │ │read  │ │MUL/DIV│ │wr  │   │ head   │
          ▲              │     │◄─FDIP prefetch probe → I$ / L2            └────────┘   └───────┘ └──────┘ │LSU    │ └────┘   └────────┘
          │              └─────┘                                                                           └───────┘
          └──── redirects: B2 override, F3 predecode, EX branch mispredict, COMMIT trap / flush
```

Stage names used below: **B0–B2** branch prediction, **F1–F3** fetch, **D** decode, **R** rename and dispatch, **IS** issue (wakeup and select), **RR** register read, **EX** execute, **M0–M2** load/store pipeline, **WB** writeback, **C** commit.

---

## 2. Broadcast buses (every stage listens)

These are the "no ready" broadcasts from the plan (§4.3). Most stage descriptions below refer to them.

| Bus | Fields | Producer | Consumers |
|---|---|---|---|
| `wakeup` | `valid`, `pdst` | Select (fixed-latency ops, delayed by latency − 1), variable-latency FUs, load hit | IQ ready bits, busy table, rename's same-cycle bypass |
| `writeback` | `valid`, `pdst`, `value`, `rob_idx`, `exc{valid,cause,tval}` | Every FU / load pipeline | PRF write, bypass network, ROB complete/exception |
| `br_update` | `resolve_mask`, `kill_mask`, `mispredict`, `br_tag`, `rob_idx`, `ftq_idx`, `actual_taken`, `actual_target` | Branch unit | Every structure holding micro-ops (kill / clear bits); rename (checkpoint restore, free); ROB/LQ/SQ (tail reset); FTQ and BPU (redirect, history repair) |
| `commit_flush` | `valid`, `target_pc`, `cause` | Commit (trap, `mret`/`sret`, CSR side effects, `FENCE.I`, `SFENCE.VMA`, mispredict without a checkpoint, memory-order violation) | Everything: clear all speculative state |
| `fe_redirect` | `valid`, `pc`, `ftq_idx` | B2 override, F3 predecode | BPU, FTQ, fetch |

Every micro-op in flight also carries `valid`, `br_mask` and `rob_idx`. Every stage applies the same two rules each cycle:
- `valid` is cleared if `br_mask & kill_mask` (checked combinationally at outputs, so a killed op never writes back that cycle), or on `commit_flush`.
- `br_mask &= ~resolve_mask`.

---

## 3. Frontend

### B0–B2: branch prediction unit
Predicts **fetch blocks**: from a start PC, where does control leave the block, and to where.

| Stage | Reads | Does | Produces |
|---|---|---|---|
| B0 | `bpu_pc` (next block start), speculative global history | Micro-BTB / next-line lookup (one cycle) | A fast guess of the next block start, fed straight back to B0 next cycle |
| B1 | Block PC, global and path history | Read BTB/FTB, TAGE tables, ITTAGE, RAS top | Raw predictor outputs |
| B2 | B1 outputs, B0's guess | Choose the final prediction; if it differs from B0's guess, **override**: redirect B0 (one bubble) | An FTQ entry; speculative history and RAS update |

**Decide:** fetch-block size and alignment; which predictors answer at which stage; whether the RAS is updated speculatively at B2 (yes, normally) and how it's repaired.

### FTQ entry
One entry per predicted fetch block. Written at B2, read by fetch, FDIP, the branch unit and commit; freed when every instruction of the block has committed.

| Field | Used by |
|---|---|
| `start_pc` | Fetch; branch unit and `auipc`/`jal` link values (PC = `start_pc` + offset) |
| `pred_cfi_valid`, `pred_cfi_offset`, `pred_cfi_type` (br / jal / jalr / call / ret), `pred_taken` | Fetch (where the block ends), predecode check, branch unit |
| `pred_target` (next block start) | Branch unit compare; fetch's next block |
| `ghist`, `path_hist` snapshot | Restoring speculative history on a mispredict |
| `ras_ptr`, `ras_top` | RAS repair on a mispredict |
| Predictor metadata (TAGE provider/alt index, useful bits, BTB hit way, …) | Training at commit |
| `fetched`, `prefetched`, `committed_count` status | Fetch and FDIP pointers; freeing |

Pointers into the FTQ: **BPU write (tail)** → **FDIP prefetch** → **fetch** → **commit (head)**, in that order from youngest to oldest.

### FDIP prefetcher
| Reads | Does | Produces |
|---|---|---|
| FTQ entries between the prefetch and fetch pointers (`start_pc`) | ITLB lookup (**Decide:** what to do on an ITLB miss), I$ tag probe on a spare port | On a probe miss: a prefetch request to L2 (into the L1I or a prefetch buffer); entry marked `prefetched` |

### F1–F3: fetch
| Stage | Reads | Does | Produces |
|---|---|---|---|
| F1 | FTQ entry at the fetch pointer: `start_pc`, `pred_cfi_offset` | ITLB lookup (VA → PA, permissions); I$ set read (VIPT: index from VA) | PA, tag and data arrays for the set |
| F2 | F1 outputs | Tag compare with the PA, way select; on a miss allocate an MSHR and replay the block later; record page/access faults | The instruction words of the block, or a miss/exception |
| F3 | Instruction words, FTQ entry | **Predecode**: find control-flow instructions; check the BPU's block prediction (e.g. a JAL the BTB missed, a predicted-taken slot that isn't a branch); compute JAL/branch targets. On disagreement, `fe_redirect` and drop younger FTQ entries | Instructions into the instruction buffer |

### Instruction buffer (IBUF) entry
| Field | Notes |
|---|---|
| `inst` (32 bits) | |
| `ftq_idx`, `pc_offset` | PC = FTQ `start_pc` + offset; the full PC doesn't need to be carried |
| `is_pred_cfi`, `pred_taken` | Is this the instruction the block's prediction refers to |
| `exc{valid, cause, tval}` | Fetch page fault, access fault, misaligned fetch |

---

## 4. Decode (D)

| Reads | Does | Produces |
|---|---|---|
| IBUF entry | Pure function `decode(inst)` (in a package); illegal-instruction check against the current privilege and `mstatus` (e.g. `TVM`, `TSR`) | A micro-op |

Micro-op fields produced here (the `ctrl`/`srcs`/`dst` groups from plan §4.2):

| Group | Fields |
|---|---|
| `ctrl` | `fu_type` (ALU, BR, MUL, DIV, LD, ST, AMO, CSR), `alu_op`, `br_type`, `mem_size`, `mem_signed`, `is_call`, `is_ret`, `is_serialising`, `csr_addr`, `fence` bits |
| `srcs` | `rs1`, `rs2` (architectural), `rs1_used`, `rs2_used`, `imm` |
| `dst` | `rd`, `rd_valid` (false for x0) |
| carried | `ftq_idx`, `pc_offset`, `is_pred_cfi`, `pred_taken`, `exc` |

**Decide:** whether checkpoint tags (`br_tag`) are allocated here or in rename (allocation can be in decode, as BOOM does, with the snapshot taken in rename).

---

## 5. Rename and dispatch (R)

| Reads | Does | Produces / writes |
|---|---|---|
| Micro-op; RAT; busy table; free list; checkpoint pool; free counts for ROB, IQ, LQ, SQ | 1. `prs1 = RAT[rs1]`, `prs2 = RAT[rs2]` | `prs1`, `prs2` |
| | 2. Ready bits from the busy table, **plus** this cycle's `wakeup` tags (the race) | `prs1_ready`, `prs2_ready` |
| | 3. If `rd_valid`: `pdst` = free-list pop; `stale_pdst = RAT[rd]`; `RAT[rd] = pdst`; `busy[pdst] = 1`; set `pdst` in `allocated_since` of every active checkpoint | `pdst`, `stale_pdst` |
| | 4. If branch or JALR: take a free checkpoint `b`, snapshot the RAT (**before** step 3, or after; pick one), the ROB/LQ/SQ tails, `ftq_idx`; set `br_tag = b`. No free checkpoint: stall, or mark `no_ckpt` (recover at commit) | `br_tag`, checkpoint `b` |
| | 5. `br_mask` = mask of currently unresolved checkpoints | `br_mask` |
| | 6. Allocate a ROB entry; an LQ or SQ entry for memory ops; an IQ entry | `rob_idx`, `lq_idx`/`sq_idx` |
| | Stall if any of: free list empty, ROB/IQ/LQ/SQ full, a serialising op waiting for an empty ROB | |

With width > 1, also: compare each lane's sources against older lanes' `rd` in the same group, and use their `pdst`.

### ROB entry (written at R, completed at WB, read at C)
| Field | Used for |
|---|---|
| `valid`, `complete` | Commit |
| `ftq_idx`, `pc_offset` | Trap PC (`*epc`), training, commit trace |
| `rd`, `rd_valid`, `pdst`, `stale_pdst` | Architectural RAT update and freeing `stale_pdst` at commit |
| `is_store`, `is_load`, `is_br`, `is_serialising`, `is_csr`, `no_ckpt` | Commit actions |
| `lq_idx`, `sq_idx` | Releasing LQ entries and marking stores committed |
| `exc{valid, cause, tval}` | Trap at commit |
| `mispredict`, `actual_target` (for `no_ckpt` branches) | Commit-time recovery |
| Simulation only: `inst`, `result`, memory address/data | Commit trace port and co-simulation |

### Issue queue entry
| Field | Notes |
|---|---|
| `valid`, age (or position) | Oldest-first select |
| `fu_type`, `alu_op`, `br_type`, `imm`, `mem_size`, `mem_signed` | Execution |
| `prs1`, `prs1_ready`, `prs2`, `prs2_ready` | Wakeup |
| `pdst`, `rob_idx`, `br_mask`, `br_tag` | Results and squash |
| `ftq_idx`, `pc_offset` | Branches, JAL/JALR links, `auipc` |
| `lq_idx` / `sq_idx` | Memory ops |

### LQ / SQ entries
| LQ field | Notes | SQ field | Notes |
|---|---|---|---|
| `rob_idx`, `br_mask` | | `rob_idx`, `br_mask` | |
| `sq_tail_at_alloc` | Which stores are older than this load | `lq_tail_at_alloc` | Which loads are younger (violation search) |
| `vaddr`/`paddr`, `addr_valid`, `size`, `signed` | | `paddr`, `addr_valid`, `size` | |
| `executed`, `data_valid`, `forwarded_from` | Ordering checks | `data`, `data_valid` | Separate from address: data may arrive later |
| `is_io` | Execute at the ROB head only | `committed`, `is_io` | Drains to the L1D only after commit |
| `exc` | | `exc` | |

---

## 6. Issue (IS)

| Reads | Does | Produces |
|---|---|---|
| IQ entries; `wakeup` tags | **Wakeup:** compare each `wakeup.pdst` with `prs1`/`prs2`, set ready bits | Updated ready bits |
| Ready entries; FU availability; writeback-slot reservations | **Select:** per issue port, the oldest ready entry. Reserve its writeback slot. Fixed latency L: schedule `wakeup(pdst)` L − 1 cycles later; latency 1: broadcast now | The selected micro-op (IQ fields) to RR; the IQ entry freed (or kept until a load's hit/miss is known, if you add speculative load wakeup) |

---

## 7. Register read (RR)

| Reads | Does | Produces |
|---|---|---|
| Selected micro-op | Read PRF at `prs1`, `prs2`; read FTQ `start_pc` (+ `pc_offset`) if the op needs its PC; read FTQ `pred_target`/`pred_taken` for the branch unit | Operand values (possibly stale: the bypass in EX overrides them) |

**Decide:** whether the PC and prediction are read from the FTQ here (fewer bits per IQ entry, an FTQ read port per branch-capable issue port) or carried in the IQ entry.

---

## 8. Execute (EX)

Every unit first applies the **bypass mux**: for each operand, compare `prs` with the `pdst` of each bypass source (EX output, WB stage); on a match use that value, otherwise the PRF value from RR.

| Unit | Reads | Produces |
|---|---|---|
| ALU | Operands, `imm`, `alu_op`, PC (for `auipc`) | `writeback{pdst, value}` |
| Branch unit | Operands, `br_type`, PC, `imm`, prediction (`pred_taken`, `pred_target`), `br_tag`, `br_mask` | Link value `pc + 4` on `writeback` (JAL/JALR); `br_update` (resolve or kill, actual target) |
| Multiplier (pipelined, L cycles) | Operands, `alu_op` | `writeback` after L cycles (wakeup already scheduled at select) |
| Divider (iterative) | Operands, `alu_op` | `wakeup` when the result is known; `writeback`. Busy until done; killed by mask |
| CSR unit | Executes only at the ROB head (serialising) | Old CSR value on `writeback`; CSR write and side effects; `commit_flush` if needed |

**Mispredict recovery** (when `br_update.mispredict`):
1. Every structure kills micro-ops with `br_mask & kill_mask`.
2. Rename: restore the RAT from checkpoint `br_tag`; `free_list |= allocated_since[br_tag]`; free the checkpoints of younger branches.
3. ROB tail = `rob_idx + 1`; LQ/SQ tails from the checkpoint.
4. FTQ: drop entries after `ftq_idx`; restore global history and RAS from the FTQ entry, updated with the actual outcome.
5. BPU restarts at `actual_target`.

---

## 9. Load/store pipeline (M0–M2)

| Stage | Reads | Does | Produces |
|---|---|---|---|
| M0 (AGU) | `rs1` value (after bypass), `imm`, `lq_idx`/`sq_idx` | `vaddr = rs1 + imm`; misaligned check | `vaddr` |
| M1 | `vaddr`, `satp`, privilege, `mstatus.SUM/MXR/MPRV`, PMP | DTLB lookup (miss → PTW, op waits in LQ/SQ); PMP/PMA check; L1D set read (VIPT). **Load:** search older SQ entries for a matching address (forwarding). **Store:** write `paddr` to the SQ; search younger executed LQ entries for the same address (**violation**: flush from the oldest such load) | `paddr`, set data, forwarding result |
| M2 | M1 outputs | Tag compare, way select; merge forwarded bytes; align and sign-extend. Hit: `writeback` + `wakeup`. Miss: allocate an MSHR; the load waits in the LQ and is replayed when the line arrives. I/O: wait for the ROB head | Load result or replay; exceptions to the ROB |

Store data arrives separately (a store-data micro-op, or the store's `rs2` read when ready) and is written into the SQ entry.

**After commit:** committed SQ entries drain in order to the L1D (or the I/O port). Loads must also search committed-but-not-drained entries.

**Decide:** whether violations flush at commit (simple: mark the load in the ROB, `commit_flush` at that load) or recover immediately; store-to-load forwarding policy on a partial overlap.

---

## 10. Writeback (WB)

| Reads | Does |
|---|---|
| `writeback` buses | Write `PRF[pdst] = value`; set `ROB[rob_idx].complete` (and `exc`); provide the WB-stage bypass |

Busy bits are cleared by `wakeup`, not here.

---

## 11. Commit (C)

| Reads | Does |
|---|---|
| ROB head entry, interrupt pending bits (`mip & mie`, delegation, privilege) | **Interrupt or exception:** write `*epc`, `*cause`, `*tval`, `mstatus`, privilege; `commit_flush` to `*tvec` |
| | **Normal commit:** `arch_RAT[rd] = pdst`; push `stale_pdst` onto the free list; mark the SQ entry `committed` / free the LQ entry; increment `instret`; count the instruction against its FTQ entry (free the entry and **train the predictors** from its metadata when the block is done); emit the commit trace |
| | **Serialising ops** (CSR, `FENCE.I`, `SFENCE.VMA`, `WFI`, `mret`/`sret`, AMOs, I/O loads): execute at the head, then `commit_flush` if they change state younger instructions depend on |
| | **`no_ckpt` mispredicted branch, memory-order violation:** `commit_flush` to the correct PC |

**`commit_flush` recovery:** RAT = `arch_RAT`; free list = every physical register not in `arch_RAT` (or a free list maintained at commit); clear the busy table; empty the ROB, IQ, uncommitted LQ/SQ entries, FTQ, IBUF and all pipelines; free all checkpoints; restore BPU history from the committed state; restart fetch at `target_pc`. Committed SQ entries keep draining.

The architectural RAT (`arch_RAT`) exists only for this: it's what makes commit-time recovery (traps, fallback mispredicts) possible without walking the ROB.

---

## 12. Cross-checks for the spec

- Every structure that holds renamed micro-ops (IQ, the RR/EX/M pipelines, LQ, SQ, ROB, the divider, loads waiting on an MSHR) applies `kill_mask`, `resolve_mask` and `commit_flush`. The IBUF and decode only need `commit_flush`, `br_update.mispredict` and `fe_redirect`: their instructions are all younger than any resolving branch and have no branch masks yet, so they're simply emptied.
- Every resource allocated at rename (physical register, checkpoint, ROB/IQ/LQ/SQ entry, FTQ entry at B2) has exactly one free path on commit, one on kill, and one on `commit_flush`.
- Every value read by a younger instruction comes from exactly one of: PRF, bypass, store-to-load forwarding, cache.
- Anything restored from a checkpoint must not include state changed by commit since the snapshot (§11 free list, busy bits).
