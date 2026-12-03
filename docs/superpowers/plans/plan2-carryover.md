# Carry-over from Plan 2 (input for Plans 3–5)

Deferred findings from plan 2 reviews, triaged by the final whole-branch review. Plan 1 carry-over items that plan 2 resolved (group pathing cost, separation, sorted ids, hashing the blocked grid) are done.

## Before Plan 4 (AI)
- `--raid` spawns units directly from the view (outside `World.step`); not replay/online-safe. The AI must act only through commands or a sim-side hook.
- Auto-acquire cost ≈ 7.8 ms/tick with 300 idle military in one blob — compare squared distances, cap scanned cells.
- Stale `last_attacker`: clear it on any order change (late retaliation after going idle).
- Victory requires destroying walls/stray foundations that auto-acquire ignores — consider excluding walls from the "has buildings" check.
- `pop_used` counts every unit as 1 — weight by unit `pop` when bigger units arrive.

## Before online lockstep
- Path queue is a shared FIFO: one player's army can delay the other's paths → per-player budget.
- Hash `path_goal` and path-queue order in `state_hash`.
- Command ids are int-only (fine with `var_to_bytes`, not JSON); network layer must stamp sender and order commands canonically.

## Fog / information
- Enemy buildings in explored-but-not-visible fog show live state (new/destroyed/hp) — add last-seen snapshots.
- Placement ghost turns red over hidden enemy units (`can_place` counts all units) — minor intel leak.

## Performance notes (fine today)
- Separation in a 300-unit blob on one tile is O(n²) per bucket; formation spread avoids it in normal play.
- Fog recompute ≈ 6 ms every 4 ticks at 300 units; fog texture uploaded even when unchanged.
- Per-frame UI allocations (StyleBoxes, selection signature strings); health bar work scales with damaged units.

## Polish / tests
- A unit whose next waypoint becomes blocked stands still until its new path is computed.
- No committed controller-level UI tests (hotkeys, placement click, Esc order) — logic is covered via pure helpers.
- Thin edge-case tests noted per task (assist rejections, dist_to inside/edge, demo battle strength).
