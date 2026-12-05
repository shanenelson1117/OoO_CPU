# A37: FDIP prefetching

**Phase:** 10 · **Depends on:** A36 · **Size:** M

## Build
- Prefetch from the FTQ into the L1I, with the ITLB policy from A33.
- Drop in-flight prefetches on `SFENCE.VMA`, `satp` writes and `FENCE.I`.

## Done when
- All suites pass; the I-cache miss rate on a large-code benchmark drops.
