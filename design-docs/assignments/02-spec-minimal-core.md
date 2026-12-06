# A02: Spec: the minimal core (rename, issue, commit)

**Phase:** 1 · **Depends on:** A01 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §2–§4: rename once per instruction, x0 not renamed, how the architectural RAT works, comparing within a rename group (question 1), the same-cycle wakeup race (question 4), register read after issue, the issue-queue entry split from `uop_t`. Use them as your answers, and spend the effort on the hand simulation.

## Goal
Specify the Phase 2 core: decode, rename, dispatch, a non-data-capture issue queue, execute with a PRF and bypass, and in-order commit with full flush at commit. No checkpoints, no CSRs, loads and stores at the ROB head. Output: `design-docs/spec/minimal-core.md`.

This is the assignment where you learn renaming, so do the hand simulation at the end properly.

## Read first
- [implementation_plan.md](../implementation_plan.md) §3.3, §3.4, §3.6
- [pipeline_layout.md](../pipeline_layout.md) §4–§8, §10, §11
- The BOOM documentation chapters on rename, issue units and the register file (docs.boom-core.org) for a worked design to compare against. Read them after drafting your own answers, not before.

## Design questions
**Rename**
1. In one cycle, rename reads the sources and writes the destination. What does `add x1, x1, x1` read? What changes when rename is wider than one?
2. Where is the old mapping (`stale_pdst`) recorded, and when is it freed?
3. Free list: a FIFO of register numbers or a bit vector with a find-first? How is it rebuilt on a commit-time flush?
4. Busy table: set at rename, cleared by what event? What is the race between a producer's wakeup and a consumer being written into the IQ in the same cycle, and how do you close it?

**Issue and execute**
5. One unified IQ or one per FU class? How does select pick the oldest ready entry?
6. Latency table for the Phase 2 units (ALU, branch). When does a producer broadcast its tag?
7. Writeback-port reservation: how do you guarantee that a selected instruction never has to stall?
8. Bypass: which stages can forward, and how does execute pick between them and the PRF read?

**Commit and recovery**
9. ROB entry fields for this phase. What makes an entry complete?
10. Stores and loads execute only at the ROB head in this phase. How does the head tell the memory port to go, and how does the result come back?
11. A branch mispredict is found at execute but recovered at commit: what is stored in the ROB, and exactly which structures reset at the flush? Give the new values of the RAT, free list, busy table, IQ, ROB and front end.
12. Which architectural RAT update happens at commit, and why does the flush copy it into the speculative RAT?

## Build
The document, plus one **hand simulation**: a table, one row per cycle, of the RAT, free list, busy table, IQ and ROB for this sequence on your design:

```
lw   x5, 0(x10)
add  x6, x5, x5
addi x7, x0, 1
beq  x7, x0, skip     # predicted taken, actually not taken
add  x8, x6, x7
skip:
```

## Done when
- Every question has an answer in the spec.
- The hand simulation is consistent: every physical register is in exactly one of the free list, the RAT, or a ROB entry's `stale_pdst` at every cycle.

## Pitfalls
- "Ready" in the IQ means "the value will be there when this instruction reaches execute", not "the value is in the PRF".
- A flush that resets the free list to "everything not in the architectural RAT" is correct only if nothing else holds a physical register at that moment. Check that it's true at the time you flush.

## Stretch
- Hand-simulate the same sequence with rename width 2.
