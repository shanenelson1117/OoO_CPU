# Testing

## Regression
`make test` builds the simulator and the physical-memory (`-p-`) variants of the `rv32ui` and `rv32um` [riscv-tests](https://github.com/riscv-software-src/riscv-tests) into `build/riscv-tests/` (the submodule itself is not modified), then runs every test with `run_tests.py`.

Results are compared with `baseline.txt`:
- A test that passed in the baseline and no longer passes is a **regression**, and `make test` fails.
- A test that newly passes is listed; record it with `make update-baseline`.

## Running one program
```
./obj_dir/Vcore <elf> [--trace FILE] [--max-cycles N] [--verbose]
make run ELF=build/riscv-tests/rv32ui-p-add        # writes trace.txt
```
Exit status: 0 PASS, 1 FAIL, 2 TIMEOUT, 3 error.

The testbench loads every ELF segment into both instruction and data memory (based at `0x8000_0000`). For riscv-tests it detects the result itself: it finds the last `RVTEST_PASS` and `RVTEST_FAIL` instruction sequences in the loaded image and stops when the core commits one of them. This doesn't need CSR or `ecall` support in the core; the startup code's CSR instructions and `mret` act as no-ops that fall through to the test.

The trace has one line per committed instruction: `core   0: 0x<pc> [x<rd> 0x<value>]`.

## Files
| File | Purpose |
|---|---|
| `testbench.cc` | Verilator testbench: ELF loading, pass/fail detection, commit trace |
| `run_tests.py` | Parallel regression runner and baseline comparison |
| `baseline.txt` | Expected result for each test |
| `riscv-tests.mk` | Wrapper that builds only the `-p-` test variants |
| `benchmarks/` | Older hand-assembled programs for the ModelSim testbench (`source/tl_test.sv`) |
