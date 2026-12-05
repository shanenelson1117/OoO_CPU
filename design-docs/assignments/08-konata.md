# A08: Konata pipeline log

**Phase:** 1 · **Depends on:** A06 · **Size:** S

## Goal
Write a pipeline log the Konata viewer can open, from the pipeline-event port. You'll use it to check timing in A11 and A12 and to debug every later phase.

## Read first
- Konata's documentation of its log format (the "Kanata" format in the Konata repository: commands to create an instruction, label it, start and end stages, and retire or flush it)
- [implementation_plan.md](../implementation_plan.md) §4.7

## Design questions
1. Each micro-op needs a unique ID from fetch to retire. Who assigns it, and how wide is it (it only needs to be unique among in-flight micro-ops plus the logger's view)?
2. Which events does each stage report (fetch, decode, rename, dispatch, issue, register read, execute, writeback, commit, squash)?
3. The ID and the events must not affect synthesis: wrap them so they disappear outside simulation.

## Build
- The event port on the reference core (it only has a few stages, which is fine).
- `--konata FILE` in the testbench.

## Done when
- A run of `rv32ui-p-add` on the reference core opens in Konata and shows each instruction's stages.
