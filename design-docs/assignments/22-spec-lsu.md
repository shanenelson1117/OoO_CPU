# A22: Spec: the load/store unit

**Phase:** 6 · **Depends on:** A20 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §6, almost the whole LSU: two-packet stores/AMOs, the address/data bus, LQ entries until commit, one address field per entry, overlapping-byte compares, the exception/replay bus and its sources, "loads perform at commit", fences as a store-buffer drain, I/O after `sb_empty`. Questions 1–5 are answered there; write them into your spec and hand-simulate the violation.

## Goal
Specify out-of-order loads and stores against an ideal memory with random latency. Output: an update to your spec.

## Read first
- [implementation_plan.md](../implementation_plan.md) §2.4, §3.5
- [pipeline_layout.md](../pipeline_layout.md) §9

## Design questions
1. LQ and SQ allocation at dispatch, and their entries' fields.
2. Store-to-load forwarding: from the SQ and from committed stores that haven't drained. Partial overlap: stall or replay?
3. Memory-order violation: when a store's address resolves, which younger loads are searched, and how is the oldest one recovered (flush at commit, or replay)?
4. FENCE: what stalls, and until when?
5. I/O accesses: how does a load know it's I/O (PMA check), and how does it wait for the ROB head?
6. How do LQ/SQ entries apply kills and commit-time flushes?

## Done when
- Every question is answered, with a hand-simulated example of a violation.
