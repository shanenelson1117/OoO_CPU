# A19: Spec: commit, exceptions and CSRs (M-mode)

**Phase:** 5 · **Depends on:** A18 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §1 and §5: cause codes already exist (`isa_pkg::excp_type_e`, `irq_cause_e`, priority comment); `replay` is separate from `flush_after_commit`; ecall's cause is set at the head; where each `tval` comes from (so it can leave the micro-op); the `wait_head`/`drain_sb` lists.

## Goal
Specify precise exceptions, M-mode CSRs and trap entry and return. Output: an update to your spec.

## Read first
- The RISC-V Privileged spec: machine-level ISA (CSRs, `mstatus`, trap handling, `mret`)
- [implementation_plan.md](../implementation_plan.md) §2.1, §3.6

## Design questions
1. Exceptions are recorded in the ROB and taken at commit. Which fields (cause, `tval`)?
2. Cause priority when several apply to one instruction.
3. CSR instructions execute at the ROB head. How does an instruction wait there, and what does it flush afterwards?
4. Trap entry: what is written (`mepc`, `mcause`, `mtval`, `mstatus.MPIE/MIE/MPP`) and where does fetch restart? `mret`?
5. Which instructions are serialising, and what does that mean exactly in your pipeline?
6. Pass/fail moves to `tohost`: when does a store to `tohost` count (at commit)?

## Done when
- Every question is answered, and the commit-time recovery from A10 is extended to traps in the spec.
