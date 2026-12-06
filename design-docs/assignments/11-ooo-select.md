# A11: Out-of-order select, wakeup at writeback

**Phase:** 2 · **Depends on:** A10, A08 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §4: variable-latency producers broadcast only when their result wins the writeback bus.

## Goal
Let any ready IQ entry issue, oldest first. A producer wakes its consumers when it writes back, so a dependent instruction issues the cycle after; there's no bypass timing to get wrong yet.

## Read first
- [pipeline_layout.md](../pipeline_layout.md) §6
- Your A02 answers on select and the dispatch-cycle wakeup race

## Design questions
1. Wakeup at writeback compares the written `pdst` against every IQ source. What does an entry do when it's dispatched in the same cycle its source is written back?
2. Select: oldest first among ready entries. Is your age representation from A04 fast enough for your IQ size?
3. Where does a branch's result go when it isn't the oldest instruction? (Still recovered at commit.)

## Build
- Ready bits in the IQ, set by the writeback broadcast.
- Oldest-first select across all ready entries.

## Done when
- All A10 tests still pass in co-simulation.
- A microbenchmark (a load followed by independent ALU instructions, then one that depends on the load) shows in Konata that the independent instructions issue and complete before the load commits.

## Pitfalls
- An entry that is both woken and selected in the same cycle: is that allowed by your timing? Decide; don't let it happen by accident.
