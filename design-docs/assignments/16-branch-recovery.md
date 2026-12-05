# A16: Execute-time branch recovery

**Phase:** 3 · **Depends on:** A14, A15 · **Size:** L

## Goal
Implement A15: checkpoints, branch masks and `br_update`, applied in every structure that holds micro-ops.

## Read first
- Your A15 spec
- [pipeline_layout.md](../pipeline_layout.md) §12 (cross-checks)

## Build
- Checkpoint allocation at rename and restore on mispredict.
- `br_mask` on every micro-op; kill and resolve in the IQ, every pipeline register, the ROB, the IBUF and FTQ (front end flush on mispredict), and any unit that holds micro-ops.
- The branch unit sends `br_update`; the front end restarts at the correct target.

## Done when
- All tests pass in all configurations with co-simulation.
- Assertions: no micro-op carries a mask bit for a free `br_tag`; killed micro-ops never write back, wake up or bypass; physical-register conservation still holds.
- Konata shows wrong-path instructions squashed in the cycle after the branch executes, not at commit.

## Pitfalls
- Most bugs here are a structure that doesn't apply the kill (look for it in the A15 list of structures) or applies it one cycle late.
