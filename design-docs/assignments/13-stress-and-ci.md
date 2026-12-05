# A13: Stress configurations and CI

**Phase:** 2 · **Depends on:** A12 · **Size:** M

## Goal
Run the same tests with tiny structures and random memory latency, so the full, stall and empty paths are exercised. Put the v2 core in CI and retire the baseline.

## Read first
- [implementation_plan.md](../implementation_plan.md) §6, item 3

## Build
- Configurations selected at build time: default, tiny (ROB 4, IQ 2, PRF 32 + 4, FTQ 2), and one in between.
- Random latency and random stalls on the ideal fetch and data ports, with a seed on the command line.
- CI runs every configuration with co-simulation; failures print the seed.
- Once the v2 core passes everything the baseline does: move the baseline to a tag, delete `source/` and the old testbench, and point `make test` at v2.

## Done when
- Every configuration passes all tests with 10 random seeds.
- CI runs the v2 regression on every push.

## Pitfalls
- A test that only fails in the tiny configuration is a real bug, not a configuration problem.
