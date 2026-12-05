# A05: Killable queue and CAM

**Phase:** 1 · **Depends on:** A04 · **Size:** M

## Goal
Build the block that applies kills to stored micro-ops, so the logic lives in one place. Checkpoints only arrive in Phase 3, but the queue should understand `br_update_t` from the start.

## Read first
- [implementation_plan.md](../implementation_plan.md) §4.5, §8 (first bullet)
- [pipeline_layout.md](../pipeline_layout.md) §2 (kill and resolve rules)

## Design questions
1. The queue holds entries with a `br_mask`. On `br_update`: an entry whose mask intersects `kill_mask` is removed; `resolve_mask` bits are cleared from every mask. What happens to the tail pointer when killed entries are at the tail? (Killed entries are always younger than surviving ones. Why?)
2. A full flush (`commit_flush`) empties the queue. Does it take priority over a push in the same cycle?
3. Is the output `valid` gated combinationally by the kill in the same cycle? (It must be: see Pitfalls.)
4. CAM: one search port returning a match vector or the first match? Who needs which (wakeup, store-to-load forwarding, TLB)?

## Build
- `killable_queue #(type T, int DEPTH)`: push, pop, `br_update` and flush inputs; read access by index for the ROB-like users.
- `cam #(type K, type V, int N)`.
- cocotb tests against a Python model: random pushes and pops with random kill and resolve masks, checking the surviving contents every cycle.

## Done when
- The randomized test passes for 100,000 cycles with assertions on: no entry carries a mask bit for a tag that was resolved or killed.

## Pitfalls
- A killed entry must not be visible at the output even in the cycle the kill arrives.
- Clearing resolved bits and killing in the same cycle for different tags is normal. Test it.

## Stretch
- Make the queue support popping from the middle (needed if you build a compacting IQ on top of it).
