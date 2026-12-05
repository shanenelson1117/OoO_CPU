# A18: Full M extension

**Phase:** 4 · **Depends on:** A16 · **Size:** M

## Goal
All eight M instructions: a pipelined multiplier with fixed latency and a variable-latency iterative divider.

## Design questions
1. Multiplier: how many stages, and how does its wakeup delay line fit the writeback-port reservation from A12?
2. Divider: it can't reserve a writeback port at select. How does it get one when it finishes, and when does it broadcast its tag?
3. A killed instruction in the divider: does the divider abort immediately?
4. Division by zero and signed overflow have defined results. Where are they handled?

## Build
- MUL, MULH, MULHSU, MULHU in the multiplier; DIV, DIVU, REM, REMU in the divider.

## Done when
- All `rv32um-p-*` pass with co-simulation in every configuration.
- Directed tests for division by zero and `INT_MIN / -1` for all four divide instructions.
