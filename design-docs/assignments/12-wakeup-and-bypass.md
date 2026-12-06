# A12: Wakeup at select and the bypass network

**Phase:** 2 · **Depends on:** A11 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §4: no speculative wakeup for AMO address packets, LR or I/O loads; a load-hit miss cancels dependents in the issue queue, not by flushing.

## Goal
Back-to-back execution of dependent instructions: a producer broadcasts its tag when it's selected (delayed by its latency − 1), and the consumer gets the value from the bypass network instead of the PRF.

## Read first
- [pipeline_layout.md](../pipeline_layout.md) §6–§8
- The discussion notes: wakeup happens at select, a selected instruction never stalls, the bypass takes precedence over the PRF read

## Design questions
1. Draw the timing for producer and consumer, cycle by cycle, from select to execute. In which cycle does the consumer's tag match, and from which pipeline stage does its value come?
2. Which bypass sources exist (end of execute, writeback, later the load pipeline)? For each source, which consumer stage reads it?
3. Tag compare or precomputed mux selects? (Tag compare is simpler to get right.)
4. Writeback-port reservation for units of different latency: how does select know the port is free in the cycle the result arrives?

## Build
- Wakeup at select with a per-latency delay.
- Bypass muxes with tag compare at the operand inputs of execute.
- Writeback-port reservation.

## Done when
- All tests pass in co-simulation.
- A chain of 100 dependent `addi` instructions runs at one per cycle in steady state (check in Konata and by counting cycles).
- Assertion: when a consumer reaches execute, each source is either in the PRF or on exactly one bypass source.

## Pitfalls
- A wrong value that only appears when two dependent instructions are back to back is almost always a bypass priority bug: the youngest producer of a register must win.
