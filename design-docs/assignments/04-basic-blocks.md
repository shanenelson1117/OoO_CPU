# A04: Basic blocks and cocotb

**Phase:** 1 · **Depends on:** A03 · **Size:** M

## Goal
Write the small reusable blocks once, test them properly, and set up cocotb so every later block can be unit-tested the same way.

## Read first
- [implementation_plan.md](../implementation_plan.md) §4.3, §4.5
- cocotb documentation: the Verilator runner and the quickstart

## Design questions
1. Write the valid/ready rules from §4.3 into the spec as numbered rules, and decide how each block documents which outputs are registered.
2. Skid buffer: two entries, registered `ready`. Why does that break the combinational ready path?
3. Age-based select: how is age represented (ROB index with wrap bit, or an age matrix)? What does it cost at 16 and at 64 entries?

## Build
In `rtl/common/`:
- `fifo #(type T, int DEPTH)`
- `skid_buffer #(type T)`
- `pipe_reg #(type T)` (kill input can be a plain flush for now; A05 adds masks)
- `arb_priority #(int N)`, `arb_rr #(int N)`, and an oldest-first selector

In `tb/unit/`: a cocotb test per block with a random producer, a random-backpressure consumer and a scoreboard. Add SystemVerilog assertions in each block (no overflow, one-hot grant, payload stable while stalled).

## Done when
- `make unit` runs every test; all pass with assertions enabled (`--assert`).
- Each test runs at least 10,000 random cycles.

## Pitfalls
- Test the cycle where `valid` and `ready` rise together, and back-to-back transfers at full rate. Most handshake bugs hide there.

## Stretch
- Prove the FIFO and the arbiters with SymbiYosys (via sv2v).
