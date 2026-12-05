# A29: A extension

**Phase:** 8 · **Depends on:** A28 · **Size:** M

## Build
- AMOs at the ROB head, performed in the L1D.
- LR/SC with a reservation, cleared on traps and SC, and held for a bounded time to guarantee forward progress.

## Done when
- All `rv32ua-p-*` pass in co-simulation.
- An LR/SC stress test passes, including a reservation lost to an eviction and to a trap.
