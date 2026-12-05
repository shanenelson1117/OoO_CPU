# A27: Non-blocking L1D with MSHRs

**Phase:** 7 · **Depends on:** A26 · **Size:** L

## Design questions
1. How a missing load waits (in the LQ) and is woken when its MSHR fills.
2. Secondary misses to a line already being fetched.
3. What happens to an MSHR whose only loads were killed?

## Done when
- All suites pass with 1 MSHR and with the default number.
- A pointer-chasing and a streaming microbenchmark show overlapping misses in Konata.
