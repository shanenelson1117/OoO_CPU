# A25: Memory protocol and blocking L1 caches

**Phase:** 7 · **Depends on:** A24 · **Size:** L

> **Already decided** ([decisions.md](../decisions.md)) §8: shape the L1D ↔ L2 protocol like TileLink-C now (channel B tied off, grant exactly what was asked, GrantAck race rule, source IDs). This replaces design question 1's "B, C and E reserved": define them now.

## Goal
Replace the ideal ports with the real memory protocol and simple blocking L1I and L1D caches.

## Read first
- [implementation_plan.md](../implementation_plan.md) §3.7, §4.4
- The TileLink specification, TL-UL and TL-UH channels A and D, for the request/response shape

## Design questions
1. The channel types for A and D, with B, C and E reserved.
2. The C++ adapter between the protocol and the DRAM model.
3. Cache geometry for the VIPT constraint (size per way ≤ 4 KiB).

## Done when
- All suites pass with both caches and random DRAM latency.
- Unit tests of each cache against a Python model.
