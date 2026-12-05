# A23: Load and store queues with forwarding

**Phase:** 6 · **Depends on:** A22 · **Size:** L

## Build
- LQ and SQ, address generation, loads issued out of order, stores written to memory after commit from a store buffer.
- Store-to-load forwarding from the SQ and the store buffer.
- Random-latency data port responses.

## Done when
- All tests pass in all configurations with random latency.
- Directed tests: forwarding from an in-flight store, from a committed but undrained store, partial overlaps of every size.
