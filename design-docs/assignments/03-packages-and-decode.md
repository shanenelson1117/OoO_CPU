# A03: Packages and the decoder

**Phase:** 1 · **Depends on:** A01 · **Size:** M

## Goal
Turn the A01 types into SystemVerilog packages, write decode as a pure function, and set up the v2 build.

## Read first
- [implementation_plan.md](../implementation_plan.md) §4.1, §4.2, §4.6
- The RISC-V Unprivileged spec, chapter "RV32I Base Integer Instruction Set" and the instruction listing table
- lowRISC's SystemVerilog style guide (naming and package sections)

## Design questions
1. What does decode output for an illegal instruction, and for instructions the core doesn't implement yet (CSRs, `fence.i`, AMOs)? They should reach commit as an exception or a documented no-op, never as garbage.
2. Which flags belong in `ctrl` so that no later stage looks at raw instruction bits?
3. How are packages ordered in the Verilator file list? (A file list, or Bender/FuseSoC.)

## Build
- `rtl/pkg/core_cfg_pkg.sv`, `isa_pkg.sv` (opcode, funct, cause enums), `uarch_pkg.sv` (tags, `uop_t`, buses, helpers such as `is_killed` and `update_mask`).
- `isa_pkg::decode(inst) -> uop_t` as a function, with no state.
- A Makefile target for the v2 lint (`verilator --lint-only -Wall` on `rtl/`) that must be clean. Unlike the baseline, v2 starts lint-clean and stays that way.
- A decode unit test. Simplest version: a C++ or cocotb test that decodes every word of the `.text` sections of the built `rv32ui`/`rv32um` ELFs and checks the fields against a small reference decoder written in Python or C++, plus hand-written illegal encodings.

## Done when
- `make lint-v2` (or your name for it) is clean with `-Wall`.
- The decode test passes on every instruction in the rv32ui and rv32um ELFs.

## Pitfalls
- Immediates: get the B and J formats' bit scrambling right once, in a function, with tests. The baseline had a sign-extension bug in JALR.
- Use `unique case` so a missing or overlapping case shows up in lint and simulation.

## Stretch
- Generate the opcode tables from `riscv-opcodes` instead of typing them.
