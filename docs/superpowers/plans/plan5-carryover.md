# Carry-over from Plan 5 (quality of life)

- At high sim speed a building can be destroyed within one rendered frame; the view-side AlertLog then sees no hit and raises no loss alert.
- Minimap (and 3D view) show live state of explored enemy buildings — last-seen snapshots still pending (see plan-2 carry-over).
- Test debt: controller-level input tests (T-mode cancels, select_idle, minimap right-click path), unreachable attack-move goal, gather/rail clearing amove_goal, [u1,u2,research] queue order, trait research jump.
- Idle count is O(N) every frame (0.23 ms at ~400 entities) — throttle if unit counts grow.
