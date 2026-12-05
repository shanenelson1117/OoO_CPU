# A17: No-checkpoint fallback and checkpoint stress

**Phase:** 3 · **Depends on:** A16 · **Size:** S

## Goal
Make running out of checkpoints cheap, and prove recovery works when checkpoints are scarce.

## Build
- Rename a branch without a checkpoint when none is free; such a branch is recovered at commit.
- Add checkpoint counts 1 and 2 to the stress configurations.
- A performance counter for branches renamed without a checkpoint.

## Done when
- All tests pass with 1, 2 and the default number of checkpoints, across 10 seeds.
- Free-list conservation holds at idle in every configuration.
