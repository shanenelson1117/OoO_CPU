# A30: S and U modes, delegation

**Phase:** 9 · **Depends on:** A29 · **Size:** M

## Build
- S-mode CSRs, `medeleg`/`mideleg`, `sret`, the `mstatus` fields (`SPP`, `SPIE`, `SIE`, `TSR`, `TW`, `TVM`), S-mode interrupts.
- Privilege in the commit trace; co-simulation compares it.

## Done when
- The `rv32si-p-*` tests that don't need paging pass.
