# A15: Spec: checkpoints and branch masks

**Phase:** 3 · **Depends on:** A13 · **Size:** M

## Goal
Specify recovery at execute: a checkpoint per unresolved branch, branch masks on every micro-op, `br_update` with kill and resolve masks, and the fallback when no checkpoint is free. Output: an update to your spec.

## Read first
- [implementation_plan.md](../implementation_plan.md) §3.3 (checkpoints), §3.4 (kill handling), §8
- [pipeline_layout.md](../pipeline_layout.md) §2, §8 (mispredict recovery steps)
- Discussion notes: free only what squashed instructions allocated, `allocated_since` scheme 1, clear checkpoint entries at commit

## Design questions
1. What a checkpoint holds: RAT copy, `allocated_since`, ROB tail, LQ/SQ tails, FTQ index. Anything else?
2. When is a `br_tag` allocated (at rename of a branch or JALR) and freed (at resolve, correct or not)?
3. `allocated_since` scheme 1: every allocation is ORed into every active checkpoint's mask. On a mispredict, those registers go back to the free list. Why is this enough without merging masks when an older branch resolves?
4. What happens to the busy table entries of killed destinations?
5. Two branches mispredict in the same cycle (with more than one branch unit): which wins?
6. No free checkpoint: stall rename, or rename the branch without a checkpoint and recover it at commit? (Stalling is fine to start; the fallback is A17.)
7. Which architectural-at-commit state must never be restored from a snapshot?

## Build
The spec, and a hand simulation: three nested branches where the middle one mispredicts, then the outer one resolves correctly. Show the masks, the RAT and the free list each cycle.

## Done when
- The hand simulation conserves physical registers (same check as A10) at every cycle.
