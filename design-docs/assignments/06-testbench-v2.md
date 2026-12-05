# A06: Testbench v2 and a reference core

**Phase:** 1 · **Depends on:** A03 · **Size:** L

## Goal
Write the C++ testbench the v2 core will run in, and validate it with a tiny in-order reference core behind the same ports. When the OoO core fails later, you want to know the testbench is right.

## Read first
- [implementation_plan.md](../implementation_plan.md) §2.2, §2.3, §4.7, §6
- The current `test/testbench.cc` (ELF loading, pass/fail detection) and `test/run_tests.py`
- Your A01 port definitions

## Design questions
1. The C++ memory model: sparse pages, loaded from the ELF before reset. How does it serve the ideal fetch and data ports, and how will it later inject random latency (A13, A23)?
2. Pass/fail: until the core has CSRs (A20), keep the current signature detection. After A20, switch to `tohost`. How does the testbench find `tohost` (ELF symbol table)?
3. The commit trace: what does the testbench do with each record (print, compare, count instructions)?
4. Command line: keep the current options (`--trace`, `--max-cycles`, `--verbose`) and exit codes, add `--fst` for waveforms.

## Build
- `tb/`: the testbench, the memory model, the ELF loader (with symbols), the commit-trace consumer.
- A **reference core**: single-cycle (or simple pipelined) RV32I + the M instructions, with the same top-level ports as the v2 core. Use the A03 decoder. It's small, and you'll rely on it in A07.
- `run_tests.py` and the Makefile pointed at the v2 simulator, with its own baseline file.

## Done when
- The reference core passes all `rv32ui-p-*` and `rv32um-p-*` (except `fence_i`, `ma_data`) under the new testbench.
- `--fst` writes a waveform you can open in GTKWave or Surfer.

## Pitfalls
- The reference core must treat CSR instructions the same way the v2 core will until A20 (for example: no-op, rd written with 0), or co-simulation will disagree in the startup code.

## Stretch
- Keep the reference core around permanently as a second model for differential testing of directed tests.
