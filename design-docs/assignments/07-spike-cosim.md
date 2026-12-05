# A07: Spike lockstep co-simulation

**Phase:** 1 · **Depends on:** A06 · **Size:** M

## Goal
On every commit, step Spike one instruction and compare. Stop at the first difference and print both states. This is the main checker for everything after it.

## Read first
- [implementation_plan.md](../implementation_plan.md) §6, item 1
- Existing integrations to borrow from: lowRISC Ibex's `dv/cosim` (a Spike wrapper class behind a small co-sim interface) and Chipyard's "cospike". Spike's library API isn't stable, so pin the Spike version you build against.

## Design questions
1. What is compared per commit: PC, instruction, rd and value, store address and data? Later: CSR writes, privilege, traps.
2. Until A20 the core has no CSRs, but the riscv-tests startup code uses them. Pick a policy and write it down. One option: for Zicsr instructions, overwrite Spike's rd with the DUT's value (the DUT is authoritative), and check that Spike's next PC matches.
3. Which values is the DUT authoritative for later (I/O reads, interrupt timing, SC results)? Leave hooks for them now.
4. Spike's memory and the C++ memory model: does Spike own a separate copy loaded from the same ELF?

## Build
- `tb/cosim.{h,cc}` behind a small interface (`step(commit_record) -> ok / mismatch report`).
- A `--cosim` flag (on by default in `make test-v2`).
- Link against the installed Spike libraries (`libriscv`, `libfesvr`, `libsoftfloat`, `libdisasm`).

## Done when
- The reference core passes all its tests with co-simulation on.
- Deliberately break one instruction in the reference core (for example SLT): co-simulation stops at its first execution and prints a useful report (both PCs, disassembly, both rd values).

## Pitfalls
- Spike's startup PC is its boot ROM at 0x1000, not the ELF entry. Set its PC to the entry or skip its boot ROM instructions before comparing.
