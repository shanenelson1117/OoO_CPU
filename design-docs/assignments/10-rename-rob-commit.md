# A10: Rename, ROB and commit, with in-order issue

**Phase:** 2 · **Depends on:** A02, A07, A09 · **Size:** L

> **Already decided** ([decisions.md](../decisions.md)) §2–§3 and §5: dispatch splits `uop_t` into `iq_entry_t`/`rob_entry_t`; dispatch computes `wait_head`/`drain_sb`/`flush_after_commit`; stores split into address and data packets (call `addr_packet` first, then `data_packet`) even while they execute at the head; tie `sb_empty` to 1.

## Goal
The whole renaming machinery, with scheduling made as simple as possible: the IQ issues only its oldest entry. This isolates the bookkeeping (RAT, free list, busy table, `stale_pdst`, architectural RAT, flush) from the timing problems that come in A11 and A12.

## Read first
- Your A02 spec and hand simulation
- [pipeline_layout.md](../pipeline_layout.md) §5, §10, §11

## Build
- Rename: RAT, free list, busy table. x0 handling.
- Dispatch into the ROB and the IQ.
- IQ that only issues its oldest entry, and only once its sources are not busy (no wakeup timing yet: wait until the PRF has the value).
- Register read from the PRF, ALU, branch unit (resolves direction and target, records a mispredict in the ROB), writeback to the PRF.
- Loads and stores at the ROB head on the ideal data port.
- Commit: update the architectural RAT, free `stale_pdst`, and on a mispredict flush everything and redirect the front end.
- The commit trace and pipeline-event ports.

## Done when
- All `rv32ui-p-*` except `fence_i` and `ma_data` pass with Spike co-simulation.
- Assertion, checked every cycle: every physical register is in exactly one of the free list, the speculative RAT, or a valid ROB entry's `stale_pdst`. (Exactly one, not at least one.)
- Assertion: an instruction never issues with a busy source.

## Pitfalls
- The first test to get passing is `rv32ui-p-simple`. Then `add`, then the branches.
- When co-simulation reports a wrong value, look at the producer's rename in Konata before the consumer.
- A flush in the same cycle as a commit: decide which wins, and make sure the committing instruction's `stale_pdst` is freed exactly once.

## Stretch
- Count cycles per test and keep the numbers: A11 and A12 should reduce them.
