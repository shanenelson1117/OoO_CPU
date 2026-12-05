# A35: Predecode, commit-time training and the RAS

**Phase:** 10 · **Depends on:** A34 · **Size:** M

## Build
- Predecode check in fetch: resteer when the BPU missed a JAL or a call/return.
- Training at commit from FTQ metadata.
- A return address stack with checkpointed recovery.

## Done when
- All suites pass; return mispredicts on a call-heavy benchmark drop close to zero.
