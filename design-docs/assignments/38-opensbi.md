# A38: OpenSBI

**Phase:** 11 · **Depends on:** A37 · **Size:** M

## Build
- One DTS for both Spike and the testbench; the boot ROM written by the testbench.
- OpenSBI's generic platform with its test payload, on Spike first, then on the RTL with co-simulation.

## Done when
- OpenSBI boots on the RTL, enters S-mode and prints the test payload's message over HTIF.
