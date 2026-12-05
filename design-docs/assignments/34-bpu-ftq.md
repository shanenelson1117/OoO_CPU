# A34: Decoupled BPU and the real FTQ

**Phase:** 10 · **Depends on:** A33 · **Size:** L

## Build
- The BPU running ahead of fetch, writing multi-instruction blocks into the FTQ.
- The A14 BTB and bimodal predictor moved into the BPU.

## Done when
- All suites pass; the back end's RTL is unchanged.
- Mispredict rate on CoreMark is no worse than Phase 9.
