# A24: Memory-order violations, FENCE and I/O

**Phase:** 6 · **Depends on:** A23 · **Size:** M

## Build
- Violation detection and recovery.
- FENCE.
- The I/O port to the testbench, with I/O loads and stores at the ROB head only.
- riscv-dv random streams with memory-heavy settings, run against Spike.

## Done when
- A directed test that forces a violation passes, and the violation counter shows it happened.
- Every suite passes with random latency and 10 seeds; riscv-dv memory streams pass.
