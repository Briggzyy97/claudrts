# Carry-over from Plan 1 (input for Plan 2)

Deferred findings from plan 1 reviews, triaged by the final whole-branch review.

## Do early in Plan 2
- Group orders run one full A* per unit in a single tick (100 units ≈ 68 ms > 50 ms tick). Share one path per group and reuse pathfinder buffers (generation stamp instead of fill), or budget path requests across ticks.
- Region relabel costs ~6 ms on the first path query after any blocked/terrain change; make it incremental before buildings/walls are placed often.
- Hash `map.blocked` (or building footprints) and `next_id` in `World.state_hash` once buildings exist.
- Maintain a sorted id list instead of sorting keys on every `sorted_ids()` call.
- Unit separation (units currently stack on one tile).
- Gathering: harvesting doesn't recheck adjacency each tick (matters once units push each other); retarget/drop-off don't try the next-nearest candidate when the nearest is unreachable.
- `test_group_move_all_arrive` checks only `order == "idle"`, not position.

## Before lockstep / networking
- Command validation accepts int ids only (fine with `var_to_bytes`, not JSON).
- `World.step` trusts each command's `player` field and applies commands in the given order; the network layer must stamp the sender and order commands canonically.

## Accepted as-is (polish)
- Test runner drops errors raised in a test's `_init`; `assert_eq` treats int 1 == float 1.0 (use `typeof` in sim float-leak tests).
- `seed` parameter names shadow the global `seed()`; `range_int` doesn't guard hi < lo.
- Off-map ground plane visible near corners; one MeshInstance3D per entity (plan 5 art/perf pass).
- No shift-click toggle-off in selection.

## Plan-text inconsistencies found
- Review Focus 2 ("go idle holding the load") vs Task 7 ("drop off once, then idle") — Task 7 behaviour kept.
- Plan's MatchSetup spawn offset was not point-symmetric — fixed to mirror player 1.
