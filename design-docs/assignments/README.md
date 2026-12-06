# Assignments

The v2 rewrite broken into pieces you can pick up one at a time. Each one is sized to finish in one sitting or a few, and ends with something that passes a check. They follow the phases of [implementation_plan.md](../implementation_plan.md) and the stages in [pipeline_layout.md](../pipeline_layout.md).

## Where you are

- **Done:** the packages and the decoder (`rtl/pkg/`, committed in `3fab6e9`), `make lint-v2` (clean, and run in CI), and the memory-packet helpers (`addr_packet`, `data_packet`).
- **Next:** finish A03 (the decode test), then write the A01 spec from the packages, then A02.
- **Decided ahead of time:** the design review settled a lot of later-phase design (LSU, AMOs, fences, coherence readiness, Sv32). It's recorded in [decisions.md](../decisions.md). The assignments it affects say so at the top; read that section before their design questions.

## How to use them

- Do them in order within a phase. Across phases, follow the **Depends on** line: a few can run in parallel (for example the testbench work in Phase 1 alongside the building blocks).
- **Spec assignments come before the RTL they describe.** Write the spec in `design-docs/spec/`, then build against it. When the RTL teaches you the spec was wrong, fix the spec in the same commit.
- An assignment is done when its **Done when** list passes, in CI where it says so. Tick it off in the table below in the same commit.
- **Stretch** items are optional. Skip them freely; some are picked up again in Phase 12.
- Sizes are rough: **S** is an evening, **M** a weekend, **L** a week or more of evenings.

Each file uses the same sections where they apply: Goal, Read first, Design questions (settle them in the spec before writing RTL), Build, Done when, Pitfalls, Stretch. Assignments 01–18 are written in full. From 19 onwards they're shorter outlines: expand each one into the full form when you reach it, since what you learn before then will change the details.

## Suggested layout for the new code

Keep the baseline (`source/`, `test/`) building and passing until the v2 core passes the same tests (A13), then retire it.

| Path | Contents |
|---|---|
| `rtl/pkg/` | `core_cfg_pkg`, `isa_pkg`, `uarch_pkg`, `mem_pkg`, `decode_pkg` (exist; the bus types are stubs) |
| `rtl/common/` | Reusable blocks: FIFO, skid buffer, `pipe_reg`, arbiters, `killable_queue`, CAM |
| `rtl/core/` | Front end, rename, issue, execute, LSU, commit |
| `rtl/mem/` | Caches, TLBs, page-table walker |
| `tb/` | Verilator testbench v2: memory and device models, Spike co-simulation, Konata log |
| `tb/unit/` | cocotb unit tests |
| `design-docs/spec/` | Your spec |

## Index

| # | Assignment | Phase | Depends on | Size | Done |
|---|---|---|---|---|---|
| 01 | [Spec: global types and the core boundary](01-spec-global-types.md) | 1 | – | M | ◐ types done, spec doc to write |
| 02 | [Spec: the minimal core (rename, issue, commit)](02-spec-minimal-core.md) | 1 | 01 | M | ☐ |
| 03 | [Packages and the decoder](03-packages-and-decode.md) | 1 | 01 | M | ◐ decode test left |
| 04 | [Basic blocks and cocotb](04-basic-blocks.md) | 1 | 03 | M | ☐ |
| 05 | [Killable queue and CAM](05-killable-queue-and-cam.md) | 1 | 04 | M | ☐ |
| 06 | [Testbench v2 and a reference core](06-testbench-v2.md) | 1 | 03 | L | ☐ |
| 07 | [Spike lockstep co-simulation](07-spike-cosim.md) | 1 | 06 | M | ☐ |
| 08 | [Konata pipeline log](08-konata.md) | 1 | 06 | S | ☐ |
| 09 | [Front-end stub with a one-instruction FTQ](09-frontend-stub.md) | 2 | 03, 05 | M | ☐ |
| 10 | [Rename, ROB and commit, with in-order issue](10-rename-rob-commit.md) | 2 | 02, 07, 09 | L | ☐ |
| 11 | [Out-of-order select, wakeup at writeback](11-ooo-select.md) | 2 | 10, 08 | M | ☐ |
| 12 | [Wakeup at select and the bypass network](12-wakeup-and-bypass.md) | 2 | 11 | M | ☐ |
| 13 | [Stress configurations and CI](13-stress-and-ci.md) | 2 | 12 | M | ☐ |
| 14 | [BTB and bimodal predictor](14-btb-bimodal.md) | 3 | 13 | S | ☐ |
| 15 | [Spec: checkpoints and branch masks](15-spec-checkpoints.md) | 3 | 13 | M | ☐ |
| 16 | [Execute-time branch recovery](16-branch-recovery.md) | 3 | 14, 15 | L | ☐ |
| 17 | [No-checkpoint fallback and checkpoint stress](17-checkpoint-stress.md) | 3 | 16 | S | ☐ |
| 18 | [Full M extension](18-m-extension.md) | 4 | 16 | M | ☐ |
| 19 | [Spec: commit, exceptions and CSRs (M-mode)](19-spec-exceptions.md) | 5 | 18 | M | ☐ |
| 20 | [CSRs, traps and MRET](20-csrs-and-traps.md) | 5 | 19 | L | ☐ |
| 21 | [Interrupts, counters and WFI](21-interrupts.md) | 5 | 20 | M | ☐ |
| 22 | [Spec: the load/store unit](22-spec-lsu.md) | 6 | 20 | M | ☐ |
| 23 | [Load and store queues with forwarding](23-lsq-forwarding.md) | 6 | 22 | L | ☐ |
| 24 | [Memory-order violations, FENCE and I/O](24-violations-fence-io.md) | 6 | 23 | M | ☐ |
| 25 | [Memory protocol and blocking L1 caches](25-protocol-and-l1.md) | 7 | 24 | L | ☐ |
| 26 | [L2 cache](26-l2.md) | 7 | 25 | M | ☐ |
| 27 | [Non-blocking L1D with MSHRs](27-nonblocking-l1d.md) | 7 | 26 | L | ☐ |
| 28 | [PMA, FENCE.I and the first IPC numbers](28-pma-fencei-coremark.md) | 7 | 27 | M | ☐ |
| 29 | [A extension](29-a-extension.md) | 8 | 28 | M | ☐ |
| 30 | [S and U modes, delegation](30-su-modes.md) | 9 | 29 | M | ☐ |
| 31 | [Sv32: TLBs, page-table walker, SFENCE.VMA](31-sv32.md) | 9 | 30 | L | ☐ |
| 32 | [PMP and the full privileged test suites](32-pmp.md) | 9 | 31 | M | ☐ |
| 33 | [Spec: the decoupled front end](33-spec-frontend.md) | 10 | 32 | M | ☐ |
| 34 | [Decoupled BPU and the real FTQ](34-bpu-ftq.md) | 10 | 33 | L | ☐ |
| 35 | [Predecode, commit-time training and the RAS](35-predecode-training-ras.md) | 10 | 34 | M | ☐ |
| 36 | [TAGE and ITTAGE](36-tage-ittage.md) | 10 | 35 | L | ☐ |
| 37 | [FDIP prefetching](37-fdip.md) | 10 | 36 | M | ☐ |
| 38 | [OpenSBI](38-opensbi.md) | 11 | 37 | M | ☐ |
| 39 | [riscv-pk and user programs](39-riscv-pk.md) | 11 | 38 | S | ☐ |
| 40 | [Booting Linux](40-linux.md) | 11 | 39 | L | ☐ |
| 41 | [Performance menu](41-performance.md) | 12 | any | – | ☐ |

The front end you already know comes late on purpose (33–37): the back end decides the interfaces, and only the back end can tell you whether a prediction was right. Assignment 09 fixes the FTQ interface early so that swapping in the real front end in 34 doesn't touch the back end.
