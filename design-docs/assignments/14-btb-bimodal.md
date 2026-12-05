# A14: BTB and bimodal predictor

**Phase:** 3 · **Depends on:** A13 · **Size:** S

## Goal
A simple predictor in the stub front end so that mispredicts actually happen in both directions. Recovery still happens at commit. This is the comfort-zone assignment of Phase 3; keep it simple, since A34 replaces it.

## Design questions
1. What is stored in the FTQ entry for training at commit?
2. JALR: predicted from the BTB target. Where is the predicted target checked (the branch unit)?

## Build
- A small direct-mapped BTB and a 2-bit bimodal table, read in fetch.
- Training at commit from the FTQ entry.
- A performance counter for mispredicts, printed by the testbench at the end.

## Done when
- All tests pass in all A13 configurations.
- The mispredict rate is printed, and a simple loop benchmark shows it well under 50%.
