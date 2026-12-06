# A28: PMA, FENCE.I and the first IPC numbers

**Phase:** 7 · **Depends on:** A27 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §8: the `fence.i` sequence (head and `sb_empty` → write back the L1D → invalidate the L1I → flush).

## Build
- The PMA table, configurable at reset, with the HTIF page uncached.
- `FENCE.I`: write back the L1D (or snoop it on I-cache refill), invalidate the L1I, flush the pipeline and FTQ.
- CoreMark and Embench builds, with IPC and miss rates reported.

## Done when
- `rv32ui-p-fence_i` passes, plus a self-modifying-code test.
- CoreMark runs and its IPC is recorded in the README as the Phase 7 baseline.
