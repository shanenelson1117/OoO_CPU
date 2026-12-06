# A29: A extension

**Phase:** 8 · **Depends on:** A28 · **Size:** L

> **Already decided** ([decisions.md](../decisions.md) §7): the full AMO procedure and the rules for the lock, LR, SC and the reservation. Decode and the packet helpers already produce the address and data packets.

## Goal
LR/SC and every AMO, with the AMO's memory latency overlapped with older non-memory work instead of waiting for the ROB head.

## Build
Two steps. Step 1 is the plan's simplest correct version; step 2 is the target design. Doing step 1 first gives you a working reference for the `rv32ua` tests before the lock goes in.

1. **At the head (simplest):** an AMO waits for the ROB head and `sb_empty`, then does the read-modify-write in the L1D while holding the line. The split packets still exist: the data packet computes from the loaded value. They just don't run early.
2. **Split (target):** the procedure in decisions §7:
   - the address packet goes to the cache once it's oldest in the LQ and the SQ (every older load has its value, `sq_idx == sq_head`, nothing older in the store buffer);
   - the line is locked in the same cycle as the M-state fill or hit, and the loaded value is written to `pdst`;
   - the data packet issues with priority and its value goes to the SQ;
   - at commit the write goes into the locked line, then the lock is released and any parked snoop is served;
   - a flush releases the lock.
- **LR:** a load that sets the reservation at commit.
- **SC:** at the head, after `sb_empty`, with the line in M state: check the reservation and write in one step.
- **The reservation** is cleared by any SC, a trap, `mret`/`sret` or losing the line. After an LR there's a bounded eviction hold-off window.
- The lock's parked-snoop slot and timeout, fed by the probe injector (A27).

## Done when
- All `rv32ua-p-*` pass in co-simulation, after step 1 and again after step 2.
- An LR/SC stress test passes, including a reservation lost to an eviction and to a trap.
- With the probe injector on: an AMO whose line is probed while locked still produces the right result, and other lines' probes aren't held up.
- Konata shows an AMO's load overlapping an older long-latency divide in step 2.

## Pitfalls
- `rd` gets the **old** memory value, not the result: `amoadd_w` test 2 checks exactly this.
- A fill-and-lock still pending in an MSHR when the AMO is flushed must not lock the line.
- Faults are store/AMO faults (6/7/15) even though the address packet finds them. An AMO or LR/SC to I/O is an access fault.
