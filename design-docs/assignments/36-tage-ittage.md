# A36: TAGE and ITTAGE

**Phase:** 10 · **Depends on:** A35 · **Size:** L

## Build
- gshare first, then TAGE for conditional branches; ITTAGE for indirect jumps.
- A C++ model of each predictor, fed the commit trace, to compare its predictions with the RTL's.

## Done when
- The RTL predictor matches its C++ model on CoreMark.
- Mispredict rate on CoreMark and Embench is lower than with gshare.
