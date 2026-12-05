# Carry-over from Plan 3 (input for Plan 4 enclaves / Plan 5 QoL)

## Plan 4 (enclaves) must decide
- Suspension: build on `World.revoke_research` / `grant_research` (cache is version-keyed). Decide whether a suspended trait still satisfies another research's `requires`.
- Queues on ownership change: a captured/lost building's queue must be cleared (refund or not) — otherwise the new owner completes research someone else paid for.
- Stats fixed at creation don't revert (farm `amount` from Irrigation). Dam Wardens "farms produce faster" needs a gather-rate stat (e.g. farm-harvest gather_ticks) rather than `food`.
- Effect text for combined add+pct effects reads awkwardly ("+5 +10% …").

## Plan 5 (QoL)
- A research queued behind a pop-blocked unit waits with "Waiting for population" and no mention of the research; decide: let research jump blocked units, or label it.
- Research hotkeys shift as items complete (by design) — consider stable keys.
- Tooltip "+100 food for farms" doesn't say "new farms only".
