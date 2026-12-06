# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Out-of-order RV32IM core in SystemVerilog (Tomasulo with a ROB, speculative execution, a (10,2) correlating branch predictor, a return address stack), simulated with Verilator and a C++ testbench.

`main` holds the **baseline**: the pre-CSR core (from `fb2e633`) plus bug fixes. It's the regression reference for a planned rewrite; see `design-docs/implementation_plan.md` for the roadmap. The unfinished CSR / M-mode work is on the `csr-wip` branch, kept as a reference only.

The baseline implements only MUL, MULH, DIV and REMU from the M extension, and has no CSRs, `ecall`, exceptions or traps (CSR instructions and `mret` are no-ops).

## Rule for the v2 RTL (`rtl/`): stubs and advice only

The user writes the v2 core's logic. This rule holds even when a request seems to ask for more:

- **Never write logic in `rtl/`:** no `always` blocks, `assign`s, functions or tasks with bodies, module internals, state machines or datapaths, and no struct fields or enum members chosen for the user.
- **Allowed in `rtl/`:** empty stubs only (a named typedef holding a placeholder field, or a module shell with no body), with a one-line comment saying what it is for.
- **Everything else is advice:** explain, review, point out bugs and suggest fixes in the reply. Short snippets in the reply are fine; don't put them in `rtl/` files.
- If a request would need logic in `rtl/`, say so and give the advice instead.

## Commands

- `make`: build `obj_dir/Vcore` (Verilator, with the noisy baseline warnings suppressed).
- `make test`: build the `-p-` variants of `rv32ui`/`rv32um` riscv-tests into `build/riscv-tests/` and run them; fails on any regression against `test/baseline.txt`. Inits the `test/riscv-tests` submodule if needed.
- `make update-baseline`: re-record `test/baseline.txt` after a change makes more tests pass.
- One test: `./obj_dir/Vcore build/riscv-tests/rv32ui-p-add --trace trace.txt --verbose` (or `make run ELF=...`). Exit status 0 PASS, 1 FAIL, 2 TIMEOUT, 3 error.
- `make lint`: full `-Wall` lint, informational only (the baseline isn't lint-clean).
- `RISCV_PREFIX` defaults to `riscv64-unknown-elf-`. CI (`.github/workflows/regression.yml`) runs `make test` on Ubuntu.

## How testing works

- The testbench loads each ELF segment into **both** instruction and data memory through a backdoor port (`mem_wr_*` on `core`), before reset. Both memories are 256 KiB at `0x8000_0000`; they are separate copies, so self-modifying code (`fence_i`) can't work.
- Pass/fail is decided in the testbench, not via `tohost`: it finds the last `RVTEST_PASS` / `RVTEST_FAIL` instruction sequences in the loaded image and stops when their first instruction commits. The first `RVTEST_PASS` in the image belongs to the startup code's XLEN check, which is why the last one is used.
- Expected failures in `baseline.txt`: `divu`, `rem`, `mulhsu`, `mulhu` (not implemented), `ma_data` (needs misaligned traps), `fence_i`.

## Architecture

`source/core.sv` is the top level and does all wiring. Shared packet types and opcode constants are in `source/structs.svh`, `` `include ``d by every module (parameters live in `$unit`, so this relies on single-compilation-unit tools such as Verilator).

1. **Fetch** (`fetch`, `pc`, `instructmem`, `branch_prediction_buffer` + `gbhsr` + `two_bit_predictor`, `ras`) → `pipeline_reg`. `new_pc` computes the next PC from the fetched instruction and from mispredicts resolved at commit.
2. **Issue** (`issue.sv`): decode, a one-entry hold buffer for stalls, operand read from the regfile, the ROB or the CDB in the same cycle, and routing to the reservation stations (`rs`), the load/store queue (`lsq`) or the JALR queue (`jalrq`).
3. **Execute**: `fu_scheduler` picks ready RS entries for two adders (`add`, which also resolve branches), `multiply`, `divide` (iterative), `shift` (iterative) and `memory`/`datamem`.
4. **Writeback**: `cdb_scheduler` puts one result per cycle on the single CDB, fixed priority mem > shift > div > mult > adder1 > adder0. FUs hold results until granted (a valid/yumi handshake). Address-generation results also travel on the CDB, marked `load_step1`.
5. **Commit** (`rob`, `commit`): in order. Stores write memory only at the ROB head. Branch and JALR mispredicts are detected at commit; `mispredicted` is ORed into the `reset` of most structures to flush them.

ROB tag 0 is reserved to mean "operand ready" (the ROB's pointers wrap from 15 back to 1), so the ROB holds fewer instructions than its 16 entries.
