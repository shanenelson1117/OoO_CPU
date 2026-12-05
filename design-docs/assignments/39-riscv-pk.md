# A39: riscv-pk and user programs

**Phase:** 11 · **Depends on:** A38 · **Size:** S

## Build
- System-call forwarding through `libfesvr` in the testbench.
- riscv-pk running ordinary C programs in U-mode.

## Done when
- A few C programs (benchmarks, a small tool) run under riscv-pk on the RTL, matching Spike.
