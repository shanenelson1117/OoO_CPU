# OoO_CPU v2: Implementation Plan

A rewrite of the core as an out-of-order RISC-V processor with register renaming, a decoupled FDIP frontend with a full branch predictor, out-of-order memory accesses, a two-level cache hierarchy backed by a DRAM model, and M/S/U privilege modes with Sv32 virtual memory, able to run OS software up to a Linux boot.

**The one constraint: no device is written in RTL.** The RTL is the core plus its caches. Every device (DRAM, timer, console, boot ROM) is a C++ model in the Verilator testbench, behind two narrow boundaries: a memory port and an I/O port, plus interrupt input pins (§2.3).

This document covers the target, the decisions your pipeline spec has to settle, conventions for interfaces and code, tooling, verification, and a phased plan with exit criteria.

The **spec** (how each structure works) is separate and yours to write. This plan sets the order in which you build things, what each step depends on, and how you know a step is done.

---

## 1. Decisions to make first

These affect almost every module, so settle them before writing any RTL.

| Decision | Recommendation | Why it matters |
|---|---|---|
| **ISA target** | `RV32IMA_Zicsr_Zifencei` + M/S/U modes + Sv32. No C, no F/D. | This is enough for Linux without an FPU (`CONFIG_FPU=n`, soft-float userspace). C (compressed) changes fetch alignment and predecode heavily, so either do it early or never. Buildroot can build a userspace without C. |
| **XLEN** | Make it a parameter; choose **RV32** or **RV64** deliberately. | Linux supports RV32 with Sv32, but almost all upstream testing and distributions target RV64 with Sv39, and xv6-riscv is RV64-only. RV32 keeps the datapath smaller; RV64 means fewer untested paths in the software you run. |
| **Harts** | Single hart. Reserve coherence channels in the memory protocol (§4.4). | Single-hart Linux needs no inter-core coherence. Multicore is an optional final phase. |
| **Width** | Scalar (1 wide) rename, dispatch and commit first, with widths as parameters. | Bring-up is far easier. Make the width a parameter in the types and ports now, even if only width 1 is implemented. |
| **Physical register file vs data-capture** | Physical register file (non-data-capture IQ, tag-only wakeup). | Decided in discussion. It gives back-to-back wakeup, a narrow broadcast, and RAT + free-list checkpoints. |
| **Platform** | Copy **Spike's** platform exactly (§2.2). | Spike boots OpenSBI and Linux on this platform with only a CLINT, HTIF and DRAM. Matching it means co-simulation needs no address translation and every software image can be checked on Spike first. |

---

## 2. Scope and platform

### 2.1 Core features
- **Full RV32IM.** The current core implements only MUL, MULH, DIV and REMU; add MULHSU, MULHU, DIVU, REM. Division by zero and signed overflow have defined results (no trap).
- **A extension.** LR.W/SC.W and AMO*.W with `aq`/`rl`.
- **Zicsr, Zifencei, FENCE.**
- **Privilege modes M, S, U:**
  - M-mode CSRs: `mstatus`, `misa`, `mhartid`, `mtvec`, `mepc`, `mcause`, `mtval`, `mscratch`, `mie`/`mip`, `medeleg`/`mideleg`, `mcounteren`.
  - S-mode CSRs: `sstatus`, `sie`/`sip`, `stvec`, `sscratch`, `sepc`, `scause`, `stval`, `satp`, `scounteren`.
  - `MRET`, `SRET`, `ECALL`, `EBREAK`, `WFI`.
  - `mstatus` fields: `MIE/SIE`, `MPIE/SPIE`, `MPP/SPP`, `MPRV`, `SUM`, `MXR`, `TVM`, `TW`, `TSR`. `MPRV`/`SUM`/`MXR` change how loads and stores are translated, so the LSU must see them.
  - Trap delegation to S-mode through `medeleg`/`mideleg`.
- **Sv32 virtual memory:** ITLB and DTLB, a hardware page-table walker (PTW), page faults (instruction, load, store/AMO) with the faulting address in `stval`, `SFENCE.VMA`. A/D bits: raise a page fault when A=0, or D=0 on a write, and let software set them (Svade behaviour). Simpler than updating them in hardware, and Linux handles it.
- **PMP:** a few entries (4–16), checked after translation. OpenSBI uses PMP to protect itself.
- **Precise exceptions:** illegal instruction, misaligned fetch/load/store (trap; OpenSBI emulates misaligned loads and stores, so no hardware support needed), access faults, page faults, breakpoint, environment calls.
- **Interrupts:** machine/supervisor timer and software interrupts (external interrupt inputs present but driven by the testbench, see §2.3). Taken at commit.
- **Counters (Zicntr):** `cycle`, `instret`, `time` (and the `h` halves). `time` reads the testbench's `mtime` through an input port. `mcycle`/`minstret`; HPM counters driven by the performance-event bus (§4.7).

### 2.2 Testbench-modelled devices (C++ only)
The memory map is Spike's (`spike --dump-dts`):

| Device | Address | C++ model |
|---|---|---|
| Boot ROM | `0x0000_1000` | A few instructions written by the testbench: set `a0` = hart ID, `a1` = DTB address, jump to `0x8000_0000`. The compiled DTB follows it. Served through the I/O port. |
| CLINT | `0x0200_0000` | `msip` (+0x0), `mtimecmp` (+0x4000), `mtime` (+0xBFF8). `mtime` increments every N cycles (N matches `timebase-frequency` in the DTB). Drives the `msip`/`mtip` pins and the `mtime` input port. |
| HTIF `tohost`/`fromhost` | From the ELF symbols | Test pass/fail (riscv-tests), console output (OpenSBI's HTIF console, which Linux reaches through the SBI console `hvc`), and system-call forwarding for riscv-pk, by linking **`libfesvr`** (installed with Spike). |
| DRAM | `0x8000_0000`+ | Sparse memory (pages allocated on demand), configurable latency and bandwidth, behind the L2's memory port. |
| *Optional:* `ns16550a` UART | `0x1000_0000` | A handful of registers in C++ (THR/RBR, LSR, IER, LCR). Only needed for software that won't use HTIF (Zephyr, Linux's 8250 console). |
| *Omitted:* PLIC | – | Leave it out of the device tree; nothing raises external interrupts. A small C++ PLIC model is possible later if a C++ device needs interrupts. |

**`tohost`/`fromhost` must be uncached.** They live in DRAM, so with a write-back L1D a `tohost` store can sit in the cache where the testbench never sees it, and a `fromhost` write by the testbench won't be seen by a core holding the line. Make the PMA table configurable at reset and mark the HTIF page as I/O, using the ELF symbol addresses. All other DRAM is loaded by the testbench before reset, while the caches are still empty.

### 2.3 The core's boundary with the testbench
These are the only interfaces between RTL and C++, so define them in the spec early:

| Port | Direction | Purpose |
|---|---|---|
| L2 memory port | Core → C++ | Cache-line reads/writes to the DRAM model (same protocol as §4.4, A and D channels, with IDs for out-of-order responses) |
| I/O port | Core → C++ | Uncached word accesses for every non-DRAM address and the HTIF page: request with address/data/size, response with data or an access-fault flag |
| `msip`, `mtip`, `meip`, `seip` | C++ → core | Interrupt pins, synchronised to the clock. `meip`/`seip` stay 0 until a C++ device raises interrupts. `SSIP`/`STIP` are not pins: M-mode software (OpenSBI) sets them in `mip`. |
| `mtime` | C++ → core | Value for the `time` CSR |
| Commit trace, pipeline events, performance events | Core → C++ | Co-simulation, Konata, statistics (§4.7) |

Interrupt pins and the I/O port are the core's only view of devices. Adding a device later is a C++ change plus a DTB edit.

### 2.4 Memory-system correctness (single hart)

| Item | Notes |
|---|---|
| **RVWMO memory model** | A single hart only needs to observe its own program order (same-address ordering, fences ordering I/O). Load→load ordering across harts only matters with multicore (Phase 14). |
| **FENCE** | `pred`/`succ` bits: simplest correct version stalls dispatch of younger memory operations until older ones complete, and drains the store buffer for `w` successors. `FENCE.TSO` can be treated as a full fence. Chosen design: loads replay if their line is lost before commit, so every fence just commits when the store buffer is empty ([decisions.md](decisions.md) §6). |
| **AMOs** | Simplest correct version: execute at the ROB head, non-speculatively, in the L1D (read-modify-write while holding the line). `aq`/`rl` then come for free, because nothing younger has issued to memory and everything older has completed. Target design (split packets, a line lock taken when oldest in the LQ and SQ): [decisions.md](decisions.md) §7. |
| **LR/SC forward progress** | An LR/SC loop that meets the spec's constraints must eventually succeed. After an LR, hold the line (refuse evictions) for a bounded number of cycles, and clear the reservation on traps and SC. |
| **I/D coherence** | `FENCE.I` must make dirty D-cache data visible to fetch: write back the L1D (or have the I-cache refill probe the L1D), invalidate the L1I, and flush the pipeline, FTQ and predecoded state. |
| **Memory disambiguation** | Out-of-order loads require store-to-load forwarding from the store queue **and** from committed stores that haven't drained yet, plus memory-order violation detection: when a store address resolves, search for younger loads to the same address that already executed, and squash from the oldest one. |
| **I/O accesses** | Uncached, non-speculative, in order: I/O loads execute at the ROB head, are never forwarded to, never cached. A squashed I/O load would already have reached the device (e.g. consumed a console input byte). |
| **TLB maintenance** | `SFENCE.VMA` flushes the TLBs (optionally by ASID or address), serialises the pipeline, and must cancel in-flight walks and FDIP prefetch translations. |

---

## 3. Spec checklist: what the spec must settle, and dependencies

Each section lists the decisions to settle and which sections depend on them. Write the specs for sections that others depend on first.

### 3.1 Global types (everything depends on this)
- Sizes: ROB, IQ(s), PRF, LQ, SQ, FTQ, checkpoint count, MSHRs, TLBs. Every width is derived from these with `$clog2`.
- Tag types: `rob_idx_t` (+ wrap bit if you compare ages), `preg_t`, `br_tag_t`, `br_mask_t`, `ftq_idx_t`, `lq_idx_t`, `sq_idx_t`.
- The micro-op (`uop_t`) format: what fields exist at each stage (see §4.2).
- The broadcast buses: `br_update_t` (resolve mask, kill mask, mispredict target), wakeup, writeback, flush/redirect.

### 3.2 Frontend (depends on 3.1, 3.7 for the I-cache port, 3.8 for the ITLB)
- **BPU pipeline**:
  - which predictor answers at which stage (for example: a 1-cycle micro-BTB/next-line at stage 0; BTB + TAGE + RAS at stage 2 overriding stage 0)
  - how overrides redirect the BPU
- **FTQ entry**: fetch-block start PC, predicted next PC, exit slot, global history and path history, RAS top/pointer, predictor metadata needed for training, and status (fetched, committed).
- **Fetch block** definition: size, alignment, which branch ends it, cache-line crossing, page crossing.
- **FDIP**:
  - how far ahead the prefetch pointer runs in the FTQ
  - how it probes I-cache tags (separate port, or stolen cycles)
  - prefetch policy on an ITLB miss (drop, or allow a walk)
  - where prefetched lines go (the L1I directly, or a prefetch buffer)
- **Predecode**: checks the BPU's prediction for an instruction block (for example a JAL the BTB missed), and the resteer path from predecode.
- **Recovery**: how a backend redirect (`br_update_t` mispredict, exception, `FENCE.I`, `SFENCE.VMA`, `satp` write) resets the FTQ, the BPU's speculative history and the RAS.
- **Training**: what is updated at commit (BTB, TAGE, ITTAGE), from the FTQ metadata, and when FTQ entries are freed.

### 3.3 Decode / rename / dispatch (depends on 3.1)
- Decode as a pure function (instruction → micro-op) in a package.
- RAT, busy table, free list. When the old mapping is recorded, and freed at commit.
- Checkpoints: what a checkpoint contains (RAT, `allocated_since` (scheme 1: OR into all active masks), ROB tail, LQ/SQ tails, FTQ index), when rename stalls, and the no-checkpoint fallback to commit-time recovery.
- Which instructions are **serialising**: they wait to dispatch until the ROB is empty, or execute only at the ROB head: CSR operations, `FENCE.I`, `SFENCE.VMA`, `WFI`, `MRET`/`SRET`, AMOs, I/O loads.
- Dispatch-cycle wakeup bypass (the race from the discussion).

### 3.4 Issue / execute (depends on 3.1, 3.3)
- IQ organisation: unified or per-class (ALU, branch, mul/div, memory). Age-based select.
- Wakeup timing per FU class (latency table), delay lines, variable-latency broadcast.
- Writeback port reservation at select (rule: an instruction never stalls after select).
- The bypass network: sources and tag compare.
- Branch unit, `br_update_t` broadcast, oldest-mispredict selection if there are several branch units.
- Kill and resolve handling in every stage: `valid` is gated combinationally by `kill_mask`.

### 3.5 Load/store unit (depends on 3.1, 3.4, 3.7, 3.8)
- LQ/SQ allocation at dispatch, address generation, translation (DTLB, then PMP and PMA checks), cache access. Until Phase 9, the translation stage is a pass-through that only does the PMA check.
- Store-to-load forwarding: SQ search and the committed store buffer. What happens on a partial overlap (stall or replay)?
- Memory-order violation detection and recovery (commit-time flush of the load, or a dedicated replay).
- Memory dependence prediction (store sets); can come later.
- AMO, LR/SC, FENCE, I/O and misaligned handling (§2.4).
- How cache and TLB misses are handled (load waits in the LQ for an MSHR fill or walk and is woken) and how that interacts with wakeup (no speculative load wakeup at first).
- Exceptions: misaligned, access faults, page faults are recorded in the ROB with `tval`.

### 3.6 Commit / exceptions / CSRs (depends on 3.1, 3.3, 3.5)
- Commit conditions, store-buffer release, freeing old physical registers.
- Trap entry: cause priority, delegation to M or S, `*epc`/`*tval`/`*cause`, `mstatus` update, privilege change, redirect to `mtvec`/`stvec` (direct and vectored).
- Interrupt sampling at commit, the enable/delegation rules, and priority against exceptions.
- CSR execution at the ROB head; side effects (writes to `satp`, `mstatus`, `mie`, `*tvec`, PMP registers flush the pipeline).
- The commit trace / RVFI port (§6).

### 3.7 Memory hierarchy (depends on 3.1; coherence hooks affect 3.5)
- **One protocol at every level** (§4.4): request/response channels with IDs, plus probe and release channels reserved for coherence.
- **L1I**: size, ways, line size, blocking or not, refill path, FDIP prefetch port, invalidation on `FENCE.I`.
- **L1D**: VIPT constraint (with 4 KiB pages, L1 size ≤ 4 KiB × ways, e.g. 32 KiB 8-way), non-blocking with N MSHRs, write-back + write-allocate, store-buffer drain port, AMO/LR-SC support, PTW access port.
- **L2**: unified, inclusive or not (inclusive makes it a natural directory later), MSHRs, replacement policy.
- **Boundary ports**: memory port and I/O port to the testbench (§2.3).

### 3.8 MMU (depends on 3.1, 3.7)
- ITLB and DTLB (fully associative, small), optional shared L2 TLB.
- PTW: one walker, requests go through the L1D or straight to the L2. It's shared by the ITLB, DTLB and FDIP; arbitration between them.
- Permission checks (U/S, `SUM`, `MXR`, `MPRV`), A/D policy (Svade), PMP and PMA checks after translation.
- `SFENCE.VMA` and `satp` writes: flush, and what happens to in-flight walks.
- ASIDs (optional; ignoring them = flush everything on `satp` writes).

**Dependency order for the spec:**
3.1 → (3.3, 3.4) → 3.6 → 3.7 → 3.5 → 3.8 → 3.2 (FDIP details last, since it depends on the I-cache, ITLB and FTQ).

---

## 4. Interfaces and code organisation (making later features cheap)

### 4.1 Packages, not includes
- `core_cfg_pkg`: every size and feature flag as a `localparam` (or a config struct), and derived widths.
- `isa_pkg`: opcodes, funct codes, CSR addresses, cause codes as `enum`s; decode helper functions.
- `uarch_pkg`: tag types, `uop_t`, `br_update_t`, wakeup/writeback types, and helper functions such as `is_killed(mask, upd)` and `update_mask(mask, upd)`.
- `mem_pkg`: the cache/memory channel types.
- No `` `include `` of type definitions. List packages first in the file list (or use a file-list tool such as Bender or FuseSoC, which orders dependencies for you).
- Feature flags are `parameter`s used with `generate`, not `` `ifdef ``s, except for simulation-only code.

### 4.2 One micro-op type, grouped by concern
Define the micro-op once, as nested structs, instead of a separate packet per module (the current code has `pipe_in_t`, `rs_data_t`, `rs_out_t`, `lsq_packet_t`, `jalrq_packet_t`, …):

```systemverilog
typedef struct packed {
  ctrl_t      ctrl;   // op class, fu, alu_op, flags (serialising, is_br, is_load, ...)
  srcs_t      srcs;   // arch regs, physical regs, ready bits, immediate
  dst_t       dst;    // arch rd, physical rd, old physical rd
  spec_t      spec;   // br_mask, br_tag, rob_idx, ftq_idx, lq/sq idx
  exc_t       exc;    // valid, cause, tval
} uop_t;
```

A structure stores only the sub-structs it needs (the IQ doesn't need `exc`). Adding a field to one group doesn't change every port list in the design.

### 4.3 One handshake, with written rules
Every point-to-point channel is `valid` + `ready` + a struct payload, with these rules:
1. The payload is stable while `valid && !ready`; `valid` never drops without a transfer (except when killed).
2. **`valid` must never depend combinationally on `ready`.** Breaking this rule is what creates combinational loops.
3. Each module documents which outputs are registered. Put a skid buffer (or a pipeline register) at module boundaries by default; remove it only on purpose.
4. Broadcasts (wakeup, writeback, `br_update_t`, flush) have no `ready`; every receiver must accept them every cycle.

### 4.4 Memory protocol
Use one protocol between L1↔L2, the L2 memory port and the I/O port, in the style of TileLink. Request (A), probe (B), release/writeback (C), grant/response (D), acknowledge (E), each with a source ID for out-of-order responses. Implement only A and D at first, but reserve B, C and E in the type definitions. Coherence can then be added later without changing the L1/L2 interfaces. On the C++ side, one small adapter turns A/D traffic into calls on the device models.

### 4.5 Reusable building blocks with type parameters
Verilator supports `parameter type`. Write these once and verify them once:
- `fifo #(type T, int DEPTH)` and a skid buffer.
- `killable_queue #(type T)`: circular buffer that applies `br_update_t` to every entry (kill by mask, clear resolved bits). Use it for the LQ, SQ, FTQ, fetch buffer and IQ base.
- `arbiter #(int N)`: priority and round-robin; an age-ordered selector.
- `pipe_reg #(type T)`: pipeline register with kill applied.
- `cam #(type K, type V)`: tag-match search (wakeup, store-to-load forwarding, TLB).

The kill/resolve logic is the most bug-prone code in the core. With these blocks it exists in one place instead of fifteen.

### 4.6 Coding rules
- Flops written as `_q` from a `_d` computed in `always_comb`, one `always_ff` per state element.
- `unique case` / `priority if` for decode and arbitration.
- Type suffixes: `_t` structs, `_e` enums; port suffixes `_i`/`_o`. The lowRISC SystemVerilog style guide is a good complete reference.
- No magic numbers: `itype == 2'b01` becomes `uop.ctrl.is_store`.
- Assertions live next to the module (or in a `bind` file): queue never overflows, one-hot grants, killed instructions never write back, every allocated tag freed exactly once.

### 4.7 Observability as an interface
- **Commit trace port** (RVFI-like struct): PC, instruction, privilege mode, rd/value, memory address/data, CSR writes, trap. It is the single source for the Spike co-simulation and for pipeline tools.
- **Pipeline event port**: per micro-op events (fetch, rename, issue, writeback, commit, squash) for a Konata pipeline view (§5).
- **Performance-event bus**: one bit per event (mispredict, I$ miss, D$ miss, TLB miss, ROB full, ...) feeding the HPM counters and simulation statistics.

---

## 5. Tooling

| Tool | Purpose | Status |
|---|---|---|
| Verilator 5.x | Simulation, lint (`--lint-only -Wall`), assertions (`--assert`), multithreaded simulation (`--threads`) | Installed (5.042) |
| Spike | Golden model; co-simulation reference; `--dump-dts` for the platform | Installed |
| `libfesvr` | HTIF host side for the testbench: `tohost` handling, riscv-pk system calls | Installed with Spike (`/opt/homebrew/lib/libfesvr.a`) |
| `dtc` | Compile the DTS for the boot ROM | Installed |
| QEMU (`qemu-system-riscv32`) | Optional faster sanity check for firmware and kernel images | Installed |
| RISC-V GCC (`riscv64-unknown-elf-gcc`) | Tests and benchmarks | Installed; has `rv32im`/`rv32imac` multilibs but not `rv32ima`. Use `-march=rv32ima_zicsr_zifencei -mabi=ilp32` for tests that don't need libc, or build a matching toolchain |
| riscv-tests | `rv32ui/um/ua/mi/si`, `-p-` (physical) and `-v-` (virtual memory, U-mode under a tiny kernel) variants | Submodule; `make riscv-tests` checks it out and builds the `-p-` variants of `TEST_SUITES` into `build/` |
| riscv-arch-test (RISCOF) | Architectural compliance against Spike, including privileged tests | To add |
| riscv-dv | Random instruction streams, including privileged and paging scenarios; its Python generator runs without a commercial simulator | To add |
| riscv-pk | Proxy kernel: runs ordinary user programs in U-mode, system calls forwarded over HTIF | To add |
| OpenSBI | M-mode firmware (generic platform, HTIF console from the DTB) and its test payload | To add |
| Buildroot | Linux kernel, BusyBox initramfs, rv32 Linux toolchain | To add |
| FreeRTOS | Small M-mode RTOS workload (CLINT only) | Optional |
| cocotb (+ Verilator) | Unit tests for blocks (queues, free list, caches, TLB) | To add |
| Verible | SystemVerilog lint and formatting | To add |
| SymbiYosys + sv2v | Formal proofs for small blocks (free list, killable queue, arbiters) | Optional |
| Konata | Pipeline visualisation from a log in Kanata format; very useful for OoO debugging | To add |
| GTKWave / Surfer | Waveforms (use FST, not VCD: much smaller) | |
| CoreMark, Embench-IoT | Performance tracking | To add |
| GitHub Actions | Lint + regression on every push | To add |

---

## 6. Verification strategy

1. **Co-simulation in lockstep with Spike** (the main checker). Link Spike as a library. On every commit from the commit trace port, step Spike one instruction and compare PC, instruction, privilege mode, register write, memory access and CSR writes. Stop at the first difference and print both states. Make the DUT authoritative for things Spike can't predict:
   - values read through the I/O port (`mtime`, HTIF, console input)
   - interrupt timing (inject the interrupt into Spike when the DUT takes it)
   - SC success or failure, if your reservation policy differs
2. **Directed suites:** riscv-tests and riscv-arch-test on every change. riscv-dv random streams nightly.
3. **Stress configurations:** the same tests with tiny structures (2-entry IQ, 2 checkpoints, 1 MSHR, a 4-entry ROB, 2-entry TLBs) and a random-latency memory model. Small sizes force the full, stall and replay paths that normal sizes almost never hit.
4. **Unit tests and assertions** for every reusable block (§4.5) before it is used in the core.
5. **Performance checks:** IPC for CoreMark/Embench and mispredict rate per phase, so a performance regression is noticed as a bug.
6. **Software images on Spike first.** Every OS workload (§7, Phase 11) must run on Spike with the same DTB and memory map before it runs on the RTL. Then a failure on the RTL is a core bug, not a software or platform problem.
7. **Long runs:** Linux takes hundreds of millions of instructions to reach a shell, which at Verilator speeds means hours. Use a minimal kernel config, `--threads`, and make co-simulation stop at the first difference. Later, add checkpoint restore: run Spike to a point, dump its architectural state (registers, CSRs, memory image), and load it into the RTL to skip early boot.

---

## 7. Phased plan

Each phase ends with something that runs and passes a defined set of tests. Don't start a phase until the previous phase's exit criteria pass in CI.

The phases are broken into smaller pieces of work in [assignments/](assignments/README.md).

### Phase 0: Infrastructure (on the old core) — done
- `main` restored to the pre-CSR core (`fb2e633`); the CSR work is on the `csr-wip` branch.
- Bugs fixed in the baseline: shifter hang on a shift amount of 0, JALR immediate not sign-extended, data memory not mapped at `0x8000_0000` / not loaded, division by zero.
- Testbench with self-contained riscv-tests pass/fail detection; `run_tests.py` with `baseline.txt`; out-of-tree build of the `-p-` tests; `make test`, `make run`, `make lint`; GitHub Actions regression.
- Baseline: 44 of 50 `rv32ui-p`/`rv32um-p` pass (expected failures: MULHSU, MULHU, DIVU, REM, `ma_data`, `fence_i`).
- **Moved to Phase 1:** Spike lockstep co-simulation and the Konata pipeline log. The baseline core has no CSRs or `ecall`, so it diverges from Spike in every test's startup code, and the Konata log needs per-instruction events from code that is being replaced. Both are built against the new core's commit trace and pipeline-event ports instead.
- **Exit:** one command runs the whole suite and reports pass/fail per test. ✔

### Phase 1: Spec and foundations
- Write spec §3.1, §3.3, §3.4 and §3.6 (spec for the minimal core), and the boundary in §2.3.
- Packages (§4.1), `uop_t`, `br_update_t`.
- Reusable blocks (§4.5) with cocotb unit tests and assertions.
- Commit trace port struct; testbench and Spike lockstep co-simulation wired against it (link Spike's libraries, installed with Spike); pipeline-event port and Konata log output; C++ DRAM, CLINT and HTIF models.
- **Exit:** all blocks pass their unit tests; the testbench builds against a stub core.

### Phase 2: Minimal out-of-order core
- Simple fetch (sequential, predict not-taken, one instruction per cycle) from an ideal 1-cycle memory, through a one-instruction-per-block FTQ so the back end reads PCs from the FTQ from the start.
- Decode → rename (RAT, free list, busy table) → IQ → ALU/branch units → PRF/bypass → ROB → commit.
- Branches recover at commit (full flush). Loads and stores execute in order at the ROB head against the ideal memory.
- **Exit:** `rv32ui-p-*` pass in co-simulation; back-to-back dependent ALU ops run 1 per cycle (check in Konata).

### Phase 3: Execute-time branch recovery
- Checkpoints, branch masks, `br_update_t`, `allocated_since` (scheme 1), no-checkpoint fallback.
- Simple BTB + bimodal predictor in fetch so mispredicts actually occur.
- **Exit:** all Phase 2 tests pass, also with 1 and 2 checkpoints. Assertions: no stale branch-mask bits, free list never leaks (count check at idle).

### Phase 4: Full M extension
- Pipelined multiplier (fixed latency, delay-line wakeup), iterative divider (variable latency, FU broadcasts its tag).
- **Exit:** `rv32um-p-*`; the edge cases of division by zero and overflow.

### Phase 5: M-mode privilege, precise exceptions, interrupts
- CSR file, CSRs executed at the ROB head; trap entry/`MRET`; `mtval`; counters and `time`; serialising instructions.
- Timer and software interrupts from the C++ CLINT; interrupts at commit; `WFI`.
- **Exit:** `rv32mi-p-*`; directed timer-interrupt tests in co-simulation; FreeRTOS demo runs (optional).

### Phase 6: Out-of-order loads and stores (still ideal memory, random latency)
- LQ/SQ, store-to-load forwarding, committed store buffer, memory-order violation detection, `FENCE`, the I/O port.
- Random-latency memory model to test that ordering is correct.
- **Exit:** all suites pass with random latency; directed tests for forwarding, partial overlap and violations; riscv-dv memory streams.

### Phase 7: Cache hierarchy
- Memory protocol (§4.4) connected to the C++ DRAM model.
- Blocking L1I and L1D first, then L2; then non-blocking L1D with MSHRs.
- PMA table with the HTIF page marked uncached. `FENCE.I` with D$ write-back and I$ invalidate.
- **Exit:** all suites pass; self-modifying-code test with `FENCE.I`; CoreMark runs and IPC is measured.

### Phase 8: A extension
- AMOs at the ROB head in the L1D; LR/SC reservation and forward progress.
- **Exit:** `rv32ua-p-*`; LR/SC stress test (reservation lost to eviction and traps).

### Phase 9: S/U modes, Sv32, PMP
- S-mode CSRs, delegation, `SRET`, the `mstatus` fields; S-mode interrupts.
- ITLB/DTLB, PTW through the L1D, page faults with `stval`, Svade A/D policy, `SFENCE.VMA`, `satp` writes, PMP.
- **Exit:** `rv32si-p-*` and every `-v-` variant of riscv-tests (U-mode tests under the `env/v` paging kernel); riscv-arch-test privileged tests; riscv-dv paging streams.

### Phase 10: Decoupled frontend + FDIP + full BPU
1. FTQ and decoupled BPU, with the Phase 3 predictor moved into it.
2. Predecode verification and resteer; training at commit from FTQ metadata.
3. RAS with checkpointing; TAGE (start with gshare, then TAGE); ITTAGE for indirect jumps.
4. FDIP prefetching into the L1I, with the ITLB prefetch-translation policy.
- **Exit:** all suites pass; mispredict rate and I$ miss rate on CoreMark/Embench improve on Phase 9; correct behaviour on `FENCE.I`, `SFENCE.VMA`, `satp` writes and every redirect type.

### Phase 11: OS workloads (all devices in C++)
Run each on Spike first with the same DTB, then on the RTL with co-simulation:
1. **OpenSBI + its test payload:** M-mode firmware boots and enters S-mode, prints over HTIF through SBI calls.
2. **riscv-pk:** ordinary C programs (benchmarks, small tools) in U-mode under virtual memory, system calls forwarded to the host by `libfesvr`.
3. **Linux:** OpenSBI `fw_payload` + kernel + BusyBox initramfs (Buildroot), SBI console (`hvc`) over HTIF, CLINT timer, no PLIC or UART in the DTB.
- **Exit:** BusyBox shell prompt on the RTL. A short init script that runs a few commands and powers off makes this a pass/fail regression.

### Phase 12 (ongoing): Performance
- Store-set memory dependence prediction, L1D/L2 prefetchers, an L2 TLB, TAGE-SC-L, a loop predictor, wider rename/commit, speculative load wakeup with replay.

### Phase 13 (optional): More C++ devices
- `ns16550a` UART model (Linux 8250 console, Zephyr), a small PLIC model so C++ devices can raise external interrupts, and Sstc (`stimecmp`) in the core to avoid SBI timer calls.

### Phase 14 (optional): Multicore and coherence
- MESI with an inclusive L2 directory, probes to L1Ds; LQ snooping invalidations for load→load ordering; LR/SC and AMOs under coherence; per-hart CLINT registers in the C++ model.
- **Exit:** litmus tests for the RVWMO memory model; multi-hart Linux boot.

---

## 8. Pitfalls to plan for
- **Killed instructions slipping through for a cycle:** gate `valid` combinationally with the kill mask at writeback, bypass and wakeup.
- **Restoring from snapshots:** anything that changes at commit (busy/stale bits, free list, committed store state) must not be restored from a raw snapshot.
- **Serialising instructions:** CSR writes, `satp`, `SFENCE.VMA` and `FENCE.I` must be followed by a flush, or younger instructions run with stale state.
- **I/O executed speculatively:** a squashed I/O load has already reached the device. Execute I/O only at the ROB head.
- **HTIF through the caches:** `tohost`/`fromhost` must be uncached, or the testbench and core stop seeing each other's writes (§2.2).
- **FDIP and translation:** prefetches use the ITLB too, so `SFENCE.VMA` and `satp` changes must also flush or drop in-flight prefetches.
- **VIPT aliasing:** L1 size per way must not exceed the page size.
- **Platform drift:** if the DTB, memory map or `timebase-frequency` differ between Spike and the RTL testbench, co-simulation reports differences that aren't core bugs. Generate both from one DTS.

---

## Appendix A: Still out of scope
- Any device in RTL.
- Devices that need DMA (virtio block or network): they would need a DMA path into the memory system and coherence with the caches.
- Graphical or interactive I/O beyond a console.
