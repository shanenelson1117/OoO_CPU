# A01: Spec: global types and the core boundary

**Phase:** 1 · **Depends on:** – · **Size:** M

## Progress
You wrote the types before the document, so this assignment is now mostly writing them up and filling the gaps.
- **Done in code:** sizes and widths (`core_cfg_pkg`), `uop_t` and its sub-structs, the op enums and the operand selects (`uarch_pkg`). Question 1 (sizes) and question 4 (the micro-op) have answers in the packages. Questions 2, 3 and the x0 pitfall are settled in [decisions.md](../decisions.md) §1, §3 and §6 (PRF sizing, a wrap bit on the ROB index, x0 not renamed).
- **Still to do:** questions 5–7 (buses, boundary ports, observability), the per-structure entry types (`iq_entry_t`, `rob_entry_t`, LQ/SQ entries; see decisions §2), and `global.md` itself, including a producer/consumer table for each `uop_t` field. Drop any field with no consumer, `spec.taken` first.

## Goal
Write the part of the spec that every other part depends on: structure sizes, tag types, the micro-op, the broadcast buses, and the ports between the core and the C++ testbench. Output: `design-docs/spec/global.md`.

## Read first
- [implementation_plan.md](../implementation_plan.md) §1, §2.3, §3.1, §4.2
- [pipeline_layout.md](../pipeline_layout.md) §1, §2 and the entry tables in §3 and §5

## Design questions
1. **Sizes for the first build:** ROB, PRF, IQ, LQ, SQ, FTQ, checkpoints. Write each as a parameter and derive every width from it with `$clog2`. Pick small numbers you can read in a waveform; A13 shrinks them further.
2. **PRF size:** `PRF − 32` bounds how many instructions with a destination can be in flight. How does that compare with the ROB size, and what stalls first?
3. **ROB index:** do you need a wrap bit to compare the ages of two instructions? Where are age comparisons made (oldest-first select, oldest mispredict, oldest violating load)?
4. **The micro-op:** list every field of `uop_t`, which sub-struct it belongs to (`ctrl`, `srcs`, `dst`, `spec`, `exc`), the stage that produces it and the stages that read it. A field with no reader goes.
5. **Broadcast buses:** the exact fields of `wakeup_t`, `writeback_t`, `br_update_t`, `commit_flush_t` and `fe_redirect_t`. Which of them exist in Phase 2 (no checkpoints yet), and how do you keep the later fields from forcing port changes?
6. **The boundary for Phase 2:** an ideal fetch port and an ideal data port to the C++ memory model. Shape them so the cache memory port (A25) and the I/O port (A24) replace them without changing the core's internals.
7. **Observability ports:** the commit trace struct (RVFI-like: PC, instruction, rd and value, memory address and data, later CSR writes, trap, privilege) and the pipeline-event struct (micro-op ID, stage, event).

## Build
Nothing but the document. Draw the uop field table and the bus definitions as tables, not prose.

## Done when
- Every type has a width derived from a size parameter.
- Every `uop_t` field has a producer and at least one consumer.
- You've walked each stage in `pipeline_layout.md` and its inputs are all available from these types.

## Pitfalls
- Don't size for performance yet. Correctness bugs show up faster in small structures.
- Keep x0 in mind: decide now whether it is renamed (the usual answer is no: it maps to a fixed physical register that is always ready and never freed).

## Stretch
- Write the widths as a short config struct so a stress configuration (A13) is one parameter override.
