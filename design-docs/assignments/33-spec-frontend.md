# A33: Spec: the decoupled front end

**Phase:** 10 · **Depends on:** A32 · **Size:** M

## Goal
Specify the real front end: the BPU pipeline, fetch blocks, the FTQ, predecode, recovery, training and FDIP. The interface to the back end was fixed in A09; this spec must not change it.

## Read first
- [implementation_plan.md](../implementation_plan.md) §3.2
- [pipeline_layout.md](../pipeline_layout.md) §3
- The BOOM front-end documentation, and the XiangShan front-end documentation (FTQ and BPU chapters), for two worked designs

## Design questions
1. Fetch block: size, alignment, which branch ends it, crossing a cache line or a page.
2. BPU stages: which predictor answers at each stage, and how a later stage overrides an earlier one.
3. FTQ entry contents for training, and FTQ sizing (blocks, not instructions).
4. Recovery of speculative history and the RAS on every kind of redirect.
5. FDIP: how far ahead it prefetches, how it probes I-cache tags, and the policy on an ITLB miss.

## Done when
- Every question is answered, and the A09 interface is unchanged (or each change is justified).
