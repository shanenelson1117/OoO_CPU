# A20: CSRs, traps and MRET

**Phase:** 5 · **Depends on:** A19 · **Size:** L

## Build
- The M-mode CSR file and CSR instructions at the ROB head.
- Exceptions: illegal instruction, misaligned fetch, load and store (trap; no hardware support for misaligned accesses), breakpoint, `ecall`.
- Trap entry, `mret`, flushing after CSR writes.
- `tohost` pass/fail in the testbench; remove the signature detection. Remove the CSR special case from co-simulation (A07).

## Done when
- All `rv32ui`, `rv32um` and `rv32mi` `-p-` tests pass in co-simulation, including `ma_data` (it now traps as expected).
- Directed test: an exception on a wrong-path instruction is never taken.
