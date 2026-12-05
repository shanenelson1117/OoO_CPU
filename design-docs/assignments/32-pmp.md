# A32: PMP and the full privileged test suites

**Phase:** 9 · **Depends on:** A31 · **Size:** M

## Build
- PMP with a few entries, checked after translation, on fetch, loads, stores and page-table walks.
- riscv-arch-test (RISCOF) with Spike as the reference.

## Done when
- The riscv-arch-test privileged tests for your configuration pass.
