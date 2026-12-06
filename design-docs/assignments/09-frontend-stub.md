# A09: Front-end stub with a one-instruction FTQ

**Phase:** 2 · **Depends on:** A03, A05 · **Size:** M

> **Already decided** ([decisions.md](../decisions.md)) §2: fetch packets with a valid mask, a fetch buffer before decode (raw instructions, not micro-ops), backpressure through the fetch buffer and FTQ. Add `FETCH_WIDTH`/`DECODE_WIDTH` to `core_cfg_pkg`, even at 1.

## Goal
A deliberately simple front end with the final interface: a fetch target queue whose blocks hold one instruction, sequential fetch predicting not-taken, an instruction buffer and the decode stage. The back end reads PCs from the FTQ from day one, so the real front end (A34) drops in without back-end changes.

This is your strong area, so keep it small. The point is the interface.

## Read first
- [pipeline_layout.md](../pipeline_layout.md) §3 (FTQ entry, pointers, IBUF entry), §4
- The FTQ discussion: sizing is about blocks, not instructions (the FTQ only has to cover blocks with an uncommitted instruction)

## Design questions
1. FTQ pointers: allocate (BPU), fetch, and commit. When is an entry freed?
2. PC read ports: who reads the FTQ (register read for branches, JAL and AUIPC; commit for traps)? How many ports?
3. Redirect: on `commit_flush` (and later `br_update` mispredicts), which entries are discarded and where does fetch restart?
4. IBUF entry: `inst`, `ftq_idx`, offset, prediction bits, fetch exception. Which of these are meaningful in the stub?

## Build
- `rtl/core/frontend/`: the stub FTQ (built on `killable_queue`), the fetch stage on the ideal fetch port, the IBUF, decode.
- A cocotb or Verilator test that drives a fake back end: it consumes micro-ops, reads PCs back by `ftq_idx`, and issues redirects.

## Done when
- The test checks that the PC read back for every micro-op equals its fetch address, across random redirects.
- A full FTQ stalls fetch without losing or duplicating instructions.

## Pitfalls
- A redirect in the same cycle as a fetch response: the response belongs to the old path and must be dropped.
