# Carry-over from Plan 4 (enclaves)

## Before the AI plan / lockstep
- Same-tick research completion + capture flip ordering is correct today (Production before Capture) — pin it with a test.
- Capture test debt: owner defends while a challenger has progress; radius 3/4 boundary; neutral units never counted; respawn hold when the ring is full.
- Rail: enclave as the source station untested; view duplicates the sim's rail station/range rules (keep in sync).
- Map corridor fallback (never hit in 300 seeds) doesn't guarantee enclave reachability.
- Guard home tile that is passable but sealed off isn't detected (impassable/adjacent cases are).

## Balance notes
- War Rig armor 4 makes towers/militia weak against it (5−4=1, 6−4=2 per hit).
- Guards: aggro 7, leash 9, regen 1 hp / 20 ticks at home; towers ignore neutral guards.

## UI / QoL (plan 5 candidates)
- Capture-bar node lifecycle untested; HUD rail tooltip wording.
- Fogged explored enclaves (and enemy buildings) show live owner — needs last-seen snapshots (also in plan-2 carry-over).
- Signal Keepers "alerts" and Dam Wardens "flood" from the spec are deferred.
