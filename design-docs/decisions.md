# Design decisions

Decisions made in design review before the RTL that uses them exists. Each one names the assignment that builds it. The assignments point back here instead of repeating the rationale. When the RTL proves a decision wrong, change it here in the same commit.

Most of these are targets for later phases. The [implementation plan](implementation_plan.md) §2.4 lists the *simplest correct* version of several of them (AMOs at the ROB head, fences that stall dispatch). Build that first where an assignment says so, then move to the design here.

## 1. Packages and decode (A03, done)

| Decision | Detail |
|---|---|
| Package chain | `core_cfg_pkg` (numbers and `clog2_safe` only) → `isa_pkg` (ISA facts) → `uarch_pkg` (types and helpers) → `decode_pkg` (the decoder). Import inside modules, never at file scope. |
| Sizes | Sizes are `localparam`s in `core_cfg_pkg`; every width is derived with `clog2_safe` (never 0, because `logic [$clog2(1)-1:0]` is silently 2 bits). A mask width is the count, not its log. A counter that must hold *n* needs `$clog2(n+1)` bits. |
| PRF size | `PREGS − 32` is the in-flight destination limit, because the 32 architectural mappings are pinned. Keep `PREGS ≈ 32 + 0.75 × ROB`. |
| Function codes | One enum per opcode group in `isa_pkg` (SystemVerilog enums can't repeat a value). Decode compares raw `logic` fields against them. |
| Trap causes | `excp_type_e` (exceptions) and `irq_cause_e` (interrupts) in `isa_pkg`, 4 bits. The priority comment there follows the privileged spec's table. |
| Decode signature | `decode(inst, b_type)`: the front end's predecode supplies `b_type` (call/return hints). Branches set `B_COND` themselves. |
| Illegal and reserved | Unknown encodings, nonzero rs1/rd on ecall/ebreak/mret/sret/wfi, nonzero rd on sfence.vma, and LR with rs2 ≠ 0 all go to `illegal_inst` (`FU_NONE`, `EXC_ILLEGAL_INST`, `tval = 0`). Fences ignore rs1, rd, fm, pred and succ, as the spec requires. |
| `rd` | Set to 0 by decode for instructions that don't write a register (stores, branches, fences, sfence.vma), because those bits are immediate or reserved. |
| Immediates | Sign-extended from `inst[31]` (bltu/bgeu included). U-type is stored pre-shifted. Shift immediates hold only the 5-bit shift amount. CSR immediate forms: `imm = {zimm, csr_addr}`, with `rs1_used = 0`. |
| No flags for derivable facts | `wait_head`, `drain_sb` and `flush_after_commit` are not micro-op fields. Dispatch computes them from `fu_type`/`fu_op` (and the CSR address for flushes) and writes them into the issue-queue or ROB entry that uses them. |
| ecall | Decodes with `e_valid = 0` and `fu_op.sys = SYS_ECALL`. The ROB head sets the cause from the current privilege level. ebreak traps directly (`EXC_BREAKPOINT`). |
| Lint | `make lint-v2` (fails on any warning) runs in CI as its own job. |

## 2. Front end to dispatch (A09, A10, A33+)

- **Fetch** produces fetch packets: `FETCH_WIDTH` aligned instructions with a valid mask, each tagged with `ftq_index` and `ftq_offset`. An FTQ entry longer than one packet is fetched in chunks while it stays at the head of fetch.
- **Fetch buffer before decode, no micro-op queue after it.** Decode is a pure function, so storing raw instructions (about 40 bits) is cheaper than storing micro-ops (158 bits).
- **Backpressure:** dispatch full → rename/decode hold → fetch buffer fills → fetch stops → FTQ fills → BPU stops.
- **Dispatch is all-or-nothing per group** at first (partial dispatch is a later optimisation).
- **`uop_t` lives only in the in-order pipeline registers.** Dispatch splits it into per-structure entries: `iq_entry_t` (about 90–100 bits, with no architectural registers, exception or `tval`), `rob_entry_t`, and LQ/SQ entries. A field that no structure takes is removed from `uop_t` (`spec.taken` is one).

## 3. Rename and the register file (A02, A10)

- **Rename once per instruction**, including split memory operations. One `pdst`, one `stale_pdst`, one ROB entry, one LQ/SQ entry.
- **x0 is not renamed:** no `pdst`, and as a source it is always ready with value 0. Exception: AMOs always get a `pdst`, because their data packet reads the loaded value.
- **Architectural RAT:** updated only at commit. Writes only ever go to registers *outside* it; the committing instruction's `pdst` moves in and its `stale_pdst` is freed. It is read on a full flush (copied into the speculative RAT; the free list is rebuilt).
- **Renaming several instructions per cycle:** each slot compares its sources and its `rd` (for `stale_pdst`) against the destinations of older slots in the group, in parallel with the RAT read. The youngest writer wins the RAT write. At most one branch per group, ending it (so its checkpoint is the state at the end of the group).
- **Same-cycle wakeup race:** a tag broadcast in the cycle a consumer is renamed or dispatched must also set its ready bit (bypass the busy table).

## 4. Issue, register read and wakeup (A11, A12)

- **Register read after issue:** issue-queue entries hold tags only. The operand selects, the FTQ pc read and the immediate are applied in the register-read stage.
- **One combined writeback/wakeup bus** (`writeback_t`: `pdst`, value, `rob_idx`). In the cycle a result wins the bus: the PRF is written, the ROB entry completes, and every IQ source with that tag (and the rename/dispatch bypass) is marked ready. The consumer can be selected the next cycle and reads the PRF in RR. No bypass network, no speculative wakeup, no load-hit cancel.
  - Dependent ops issue 3 cycles apart (producer EX → bus → select → RR → EX), loads included.
  - One result per cycle for the whole core. Declare it as an array `writeback_t wb [WB_PORTS]` with `WB_PORTS = 1`, so adding ports later changes no module boundary.
  - Every FU must be able to wait for the grant: an output register plus valid/ready, and select must not issue to a unit whose output is still waiting (or reserve the bus slot at select for fixed-latency units).
- **Optional one-cycle saving:** feed the bus tag match combinationally into select, so a consumer can be selected in the cycle its producer wins the bus. It reads the PRF in the next cycle, after the end-of-cycle write, so the PRF only needs write-before-read (no bypass network). Dependent ops then issue 2 cycles apart. The cost is a longer path (tag compare → ready → select) in one cycle. Start registered; switch if Konata shows dependence chains dominating.
- **Later (A12, optional):** wakeup at select with a bypass network and load-hit speculation (a miss cancels dependents in the IQ, not a flush). AMO address packets, LR and I/O loads would still wake only on writeback.
- **Recovery levels in the LSU:** local re-issue (MSHR full, bank conflict) < scheduler cancel (latency speculation) < replay flush (ordering). Precise traps are separate.

## 5. Commit, exceptions and serialisation (A19, A20)

- **`replay` is separate from `flush_after_commit`:**
  ```
  head.replay      → flush, refetch from head.pc, do NOT commit (no architectural RAT update, no free)
  head.flush_after → commit, then flush and refetch from head.pc + 4
  ```
  `replay` is valid on any memory micro-op (loads now; an AMO that loses its lock with multiple harts).
- **`wait_head`** (a check at issue: `rob_idx == rob_head`): CSR operations, mret/sret, wfi, fence.i, sfence.vma, SC.
- **`drain_sb`** (at the head: do nothing until `sb_empty`): fence (commit waits), fence.i, sfence.vma, SC.
- **`sb_empty`:** every committed store has been written into the L1D. Tie it to 1 while stores execute at the head (Phases 2–5).
- **`tval`:** pc for fetch faults and ebreak (from the FTQ), the branch target for misaligned targets, the virtual address for load/store faults (from the LQ/SQ entry), 0 for illegal instructions and ecall. It doesn't need to be carried in the micro-op (32 of `excp_t`'s 37 bits).
- **Exception priority:** fetch faults, then illegal/ecall/ebreak, then load/store faults (misaligned either above or below translation faults: pick one).

## 6. Load/store unit (A22–A24)

### Packets
- Stores, SC and AMOs **decode to their data packet**; `addr_packet(u)` makes the extra address packet at dispatch, and **the address packet is dispatched first**. Loads and LR have only an address packet (`ctrl.addr_calc = 1` from decode).
- `data_packet(u)` turns the data packet into an ordinary two-source ALU micro-op:
  - stores, SC, amoswap: `0 + rs2`, waiting on rs2 only;
  - other AMOs: `pdst OP rs2`, with `prs1 = pdst` (not ready), so the issue queue wakes it on the load writeback. `OP_SEL_DST` never reaches the issue queue.
- **Addresses are computed on the ALUs.** An `FU_MEM` packet's result goes to the shared LSQ address/data bus, never to the CDB or the PRF: `addr_calc = 1` is an address, `0` is data. The ALU runs every address packet as an ADD.

### Queues
- **LQ entries live until commit** (circular, allocated in order, so position from `lq_head` is age). Needed for the violation search and the snoop CAM. Each entry has a **state field** (below), not separate status bits.
- **One address field per LQ/SQ entry** (`lsq_addr_t`): virtual until translated, then physical; a faulting entry keeps the virtual address for `tval`. The page offset is identical in both, so offsets can be compared before translation finishes (a pre-filter).
- **Compare by overlapping bytes**, never exact address equality. Every full comparison (violation search, snoop CAM, forwarding) is physical against physical.
- **Forwarding** from older stores: if the data is ready, forward; otherwise wait (`WAIT_STQ`). Partial overlap: wait until drained.
- **Store buffer = the committed part of the SQ:** a committed store stays in its SQ entry until it drains, so forwarding covers it and `sb_empty` = (SQ commit pointer == `sq_head`).

### Buses into and out of the LSQ
- **In:** the LSQ address/data bus from the ALUs (`lsq_idx`, `addr_calc`, value). It is separate from the writeback bus: store data and addresses never use writeback.
- **Out:** a load's result uses the core's single writeback/wakeup bus (§4). The load requests it from `HAS_DATA` (or straight from M2); in the grant cycle the PRF is written, dependents are marked ready and the ROB entry completes. Store, SC and AMO data packets don't use it; an AMO's loaded value and an SC's 0/1 result do.
- **Also out:** the exception/replay ports and `snoop_busy`/`sb_empty` to the ROB (below).

### Load pipeline

| Stage | What happens |
|---|---|
| **Dispatch** | `pdst`; ROB entry (`is_load`, not complete); LQ entry at the tail (`ADDR_WAIT`, records `sq_idx` = SQ tail); IQ entry |
| **Select → RR → ALU** | `rs1 + imm` → VA written into the LQ (`READY`); in the same cycle the fast path offers the load to the cache port |
| **Port arbitration** | inputs: the fast path, the LQ picker (oldest `READY` entry, given priority), and the store-buffer drain, fills and probes |
| **M1** | TLB lookup (skipped on a reissue, which already has the PA), cache set read, misaligned check, SQ page-offset pre-filter |
| **M2** | PA known; PMA/PMP/permission checks; tag compare; full SQ search (youngest older store that overlaps); forwarding. **Writes the PA and the new state** into the LQ; sends any exception packet |
| **WB request** | align, sign-extend, request the writeback bus; if it loses, the data stays in the LQ (`HAS_DATA`) |
| **Grant** | PRF write, dependents wake, ROB complete, `DONE` |
| **Commit** | ROB head; pop the LQ head |

### LQ states

| State | Entered from | Leaves when |
|---|---|---|
| `ADDR_WAIT` | dispatch | the VA arrives from the ALU → `READY` |
| `READY` | VA arrival, any wake, MSHR full or bank conflict | picked (or fast path) → M1/M2 |
| `WAIT_STQ` | M2: overlapping older store, data not ready, or partial overlap | that store's data arrives or it drains → `READY` |
| `WAIT_FILL` | M2: miss (records the MSHR id) | fill done for that MSHR id → `READY` |
| `WAIT_TLB` | M1/M2: TLB miss | PTW done → `READY` |
| `WAIT_HEAD` | M2: I/O | ROB head is this load and `sb_empty` → `READY` |
| `HAS_DATA` | M2: hit or forward | writeback grant → `DONE` |
| `DONE` | grant, or a fault (exception sent) | commit pops it |

- **"Has its value" = `HAS_DATA` or `DONE`.** It is reached only in the M2 whose result the load keeps; every earlier wait searches the SQ again on reissue. One condition, used three times:
  - **store violation search:** a store's PA overlaps a younger load that has its value → `replay` on the oldest such load;
  - **snoop/eviction CAM:** a lost line matches a load that has its value → `replay`;
  - **AMO oldest check:** every older load has its value.
- If loads later capture data straight from the fill (no reissue), `WAIT_FILL` must count as "has its value" too, because it keeps its original search.
- **Reissue:** a picker chooses the oldest `READY` entry from `lq_head` (rotate + priority encoder); no CAM on the state. Waiting entries are woken by broadcasts: MSHR id compare for `WAIT_FILL` (or a per-MSHR waiter vector), store data/drain for `WAIT_STQ` (by index, or wake all and retry), PTW done for `WAIT_TLB` (wake all), head + `sb_empty` for `WAIT_HEAD` (`lq_head` only). Never wait for the head to retry except for I/O: that serializes misses.
- **Flush:** the LQ tail moves back; wakes, picks and fills for killed entries find `valid = 0` and are ignored.

### Events (line loss)
- **Loads effectively perform at commit.** A load that has its value and hasn't committed is invalid if this core loses read permission for its line in between: a remote write may now be visible. This gives load-load ordering for any address (stronger than RVWMO, enough for TSO), and it's what lets fences ignore loads (`lw x` executed early past a fence is replayed by the invalidation the remote store needs). Forwarded loads are included (conservative, simpler).
- **What is an event:** probe to N, eviction, later CBO flush/invalidate. Not a probe to B or your own upgrade (still readable). On one core with no DMA, evictions can't cause a real violation, but the path is built and exercised by evictions and the probe injector.
- **FIFO** (2–4 entries, line PA, push width = line losses per cycle). **Push in the cycle read permission is lost** (tag update / `ProbeAck`), never later. Full → hold the fill or the `ProbeAck`; never drop.
- **Pop:** one CAM search per cycle (partial PA allowed; false matches only replay) over LQ entries that have their value **and the M1/M2 stage registers** (loads that read the line but haven't written the LQ yet); matches drive the snoop port of the replay bus.

### Exception/replay bus (LSQ → ROB)
- Fields: `e_valid`, `e_type`, `rob_idx`, `replay`. Valid bits and a mux, **no tristates**.
- **One port per load/store pipeline (its M2)** plus one for the snoop CAM. The exception wins over the violation within a port (a faulting store needs no violation search: the trap flushes every younger instruction). So pipeline ports never contend.
- What drives it:
  1. a store/AMO PA overlaps a **younger** load that has its value → `replay` on the **oldest** offender;
  2. a snoop/eviction event matches a load that has its value → `replay`;
  3. misaligned → misaligned (cause 4/6);
  4. translation fails or permission is missing → **page fault** (12/13/15). A TLB miss is a walk, not a fault;
  5. PMA/PMP fails, or an AMO/LR/SC goes to I/O → **access fault** (5/7).
- Load causes for loads and LR; store/AMO causes for stores, SC and AMOs.
- I/O on an ordinary load or store is not an exception: it means "execute at the head, after `sb_empty`".
- A late bus error (denied response after the PA was written) reports `tval = 0`.

### Interaction with the ROB

| LSQ → ROB | Meaning | Effect |
|---|---|---|
| exception packet (`rob_idx`, `e_type`) | a fault | sets `e_valid` and `complete` |
| replay packet (`rob_idx`) | violation or snoop | sets `replay` |
| writeback grant | load data written | sets `complete` |
| `snoop_busy` (from flops: FIFO valid, a CAM stage valid, snoop port pending) | an event is in flight | loads can't commit |
| `sb_empty` | the store buffer has drained | fences, I/O and SC at the head may proceed |

| ROB → LSQ | Effect |
|---|---|
| a load commits | pop the LQ head |
| a store commits | advance the SQ commit pointer (it joins the store buffer) |
| head is a load (with `sb_empty`) | wakes `WAIT_HEAD` |
| flush | move the LQ/SQ tails back |

- **ROB completion:** a load when its data wins writeback; a store, SC or AMO when **both** packets have reached the SQ **and** its violation packet (if any) has been delivered; any entry when an exception packet arrives. The ROB only reads `complete`, `e_valid`, `replay`, plus `is_load` for the gate.
- **Commit gate:** `may_commit = complete & ~(is_load & snoop_busy) & ~(is_fence & ~sb_empty)`. With commit width > 1 the group stops at the first gated load. A later refinement exports `lq_head_ok` (head line matches no queued event) instead of `snoop_busy`; still one bit.
- **At the head:** `e_valid` → trap (load cause, `tval` = VA kept in the entry); `replay` → flush this load and everything younger, refetch from its pc, don't commit; otherwise update the architectural RAT, free the old preg, pop.

### Rules
1. All address checks (misaligned, permission, PMA/PMP) happen in the translation cycle; the PA is written only if they pass, so a fault keeps the VA for `tval`.
2. A store isn't complete until both packets have arrived and its violation packet has been delivered. A store must never commit without an address.
3. **Same-cycle races**, each fixed once:
   - a store's PA arrives while a load is in M2: bypass the address into the load's search, or include M2 loads in the store's match;
   - an event during M1/M2: the CAM compares the stage registers too.
4. **Event cutoff:** a load committing in the push cycle or earlier is correctly ordered before the remote write; `snoop_busy` from flops implements exactly this.
5. Retry from the LQ, never by waiting for the head (except I/O).

### Fences and I/O
- **Fences:** commit when `sb_empty`, with an in-order store buffer. That covers every pred/succ combination, `fence.tso`, the I/O bits and AMO `aq`/`rl`. Decode ignores the pred/succ bits.
- **I/O loads** wait at the head for `sb_empty` (devices assume strong ordering).
- Store-buffer properties: **drain in order**; the AMO's write goes to the head of the store buffer, holding the lock until it drains.

## 7. The A extension (A29)

### AMO procedure (target design)
1. **Dispatch:** one ROB entry, one LQ entry, one SQ entry; the address packet (waits on rs1) and the data packet (waits on pdst and rs2, or only rs2 for swap). A `pdst` is allocated even when `rd = x0`.
2. **Address packet issues:** address = rs1; check alignment, PMA (I/O → access fault) and translation (write permission, D bit). On a fault, send the exception packet and stop. Otherwise write the address to the LQ and SQ entries, and search younger loads that have their value (overlapping bytes) → replay the oldest.
3. **Wait until oldest:** every older load has its value (`HAS_DATA` or `DONE`), `sq_idx == sq_head`, and nothing older in the store buffer. This condition is what makes the lock deadlock-free.
4. Request the line **in M state**. **Lock it in the same cycle as the fill or hit.** Write the loaded value to `pdst` and broadcast its tag (waking the data packet and `rd`'s consumers).
5. **Data packet** issues with priority and writes the new value into the SQ entry (no PRF write, no wakeup). The ROB entry completes.
6. **Commit:** the write goes into the locked line (at the head of the store buffer), then free the entries, release the lock, and serve any parked snoop.
7. **Flush at any point:** release the lock, or cancel a fill-and-lock still pending in an MSHR.

### Rules
- **Lock:** in the L1, at most one per core. Delay snoops to the locked line and pin it against your own eviction; snoops to other lines continue. A long timeout releases the lock and replays the AMO. Call it a *lock*, not a *reservation*.
- **LR:** an ordinary load; it sets the reservation at **commit**.
- **SC:** waits for the head and `sb_empty`, makes sure the line is in M state, checks the reservation and writes **in one step**, then sets `rd` to 0 or 1.
- **Reservation:** cleared by any SC, a trap, `mret`/`sret`, or losing the line. After an LR there's a short eviction hold-off window (enough for a constrained 16-instruction LR/SC loop) for forward progress.
- **Single hart:** none of the lock or snoop machinery is needed for correctness, but it is built and fed by tied-off inputs (§8).

## 8. Coherence-ready memory system (A25–A27)

- **The L1D ↔ L2 interface is shaped like TileLink-C from the start:** A (`GetS`/`GetM`/`Upgrade`), B (`Inv`/`ToS` probes), C (`ProbeAck`, `PutM`, `PutS`), D (Grant with permission), E (GrantAck).
- **Single-core L2:** channel B is tied off. Grant exactly the permission requested, so the S→M upgrade path is exercised.
- **Race rule:** the L2 never probes a line while a grant for it is outstanding (until the GrantAck).
- **Source IDs** on every request (I$, D$ MSHRs, PTW).
- **Build now, fed by tied-off inputs:** per-line I/S/M state plus a dirty bit, the probe handler, the snoop/eviction → LQ path (evictions exercise it today), the AMO lock and parked-snoop slot, LR/SC reservation clearing.
- **Probe injector:** the C++ testbench sends random `Inv`/`ToS` probes on channel B to lines the program touches. Every single-core test must still pass with it on.
- **Not coherent, by the spec's design:** the L1I (`fence.i` writes back the L1D and invalidates the L1I; remote harts use IPIs), the TLBs (`sfence.vma` plus IPIs), I/O (uncached, at the head).
- Per hart: a `HART_ID` parameter for `mhartid`, and per-hart CLINT `msip`/`mtimecmp` in C++.
- `fence.i`: wait for the head and `sb_empty` → write back dirty L1D lines (or have the L1I refill snoop the L1D) → invalidate the L1I → flush and refetch from pc + 4.

## 9. Virtual memory (A31)

- Software writes PTEs; the **hardware PTW** fills the TLBs. There is no TLB-write instruction.
- The PTW reads **through the L1D**, so it sees this hart's drained PTE stores; `sfence.vma` drains the store buffer first.
- **Svade:** A=0, or D=0 on a store, raises a page fault and the OS sets the bit.
- **Never cache invalid PTEs.** Speculative walks are allowed.
- `satp` writes and `sfence.vma` flush (I-TLB, D-TLB, front end).
- **Addresses:** virtual is 32 bits, **physical is 34 bits** (`paddr_t`). Everything architectural (pc, `tval`, `mepc`) is virtual; L1 tags, LQ/SQ comparisons, snoops, PMA/PMP and the PTW are physical.
- **VIPT L1** with ≤ 4 KiB per way, so the cache index needs no translation.
- M-mode and `satp.MODE = Bare` are untranslated; `MPRV` translates M-mode loads and stores at `MPP`'s privilege level.
