# A21: Interrupts, counters and WFI

**Phase:** 5 · **Depends on:** A20 · **Size:** M

## Build
- The C++ CLINT model (`msip`, `mtimecmp`, `mtime`) and the `msip`/`mtip` pins and `mtime` input.
- Interrupts taken at commit, respecting `mie`, `mip` and `mstatus.MIE`.
- `WFI`, `cycle`, `instret`, `time` (and the high halves), `mcycle`, `minstret`.
- Co-simulation: inject the interrupt into Spike when the DUT takes it.

## Done when
- A directed timer-interrupt test passes in co-simulation.
- Stretch: a FreeRTOS demo runs.
