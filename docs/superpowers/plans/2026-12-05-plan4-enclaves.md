# Reclamation — Plan 4: Enclaves — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Neutral enclaves — guarded villages holding fragments of the old world — appear in mirrored pairs on every map; players clear the guards, hold the village to capture it, then research its trait (Rail Clan, Signal Keepers, Dam Wardens, Bone Riders, Foundry Children). Losing every enclave of a type suspends that trait until one is retaken.

**Architecture:** Enclaves are invulnerable neutral buildings (owner -1) with a capture state machine (`Capture` system) and guard units (owner -1) that fight with the existing Combat code under a new hostility rule. Traits are research entries researched at the enclave; a per-player "paid" record plus "owns an enclave of that type" decides whether the trait's effects are granted (`World.grant_research` / `revoke_research`, already version-cached). Unit traits gate training at the enclave; Rail Clan adds a `rail` command.

**Tech Stack:** Godot 4.7.2, GDScript, in-repo test runner.

**Spec:** `docs/superpowers/specs/2026-12-02-post-collapse-rts-design.md` §5 Enclaves. **Carry-over:** `docs/superpowers/plans/plan3-carryover.md`.

## Global Constraints

- All constraints of plans 2–3 still bind (`docs/superpowers/plans/2026-12-02-plan2-buildings-combat.md` and `2026-12-05-plan3-research-upgrades.md` → Global Constraints): 20 Hz integer sim, no floats/engine APIs/`static var` in `sim/`, ascending ids, commands only via `World.step`, untrusted-command handling, deliberate golden re-pins, pristine test output, clean exit.
- Branch `feat/plan4-enclaves`. Research effects are granted/revoked only through `World.grant_research` / `World.revoke_research`.

## Content values (pin exactly)

```gdscript
const ENCLAVE_TYPES := ["rail_clan", "signal_keepers", "dam_wardens", "bone_riders", "foundry_children"]
# Each enclave type is a building def with "enclave": true:
#   size 3, hp 3000, armor 0, cost {}, build_ticks 1, sight 6,
#   dropoff ["food","scrap","fuel","tech"] (only when owned), researches ["trait_<type>"],
#   bone_riders also "trains": ["bone_rider"], foundry_children "trains": ["war_rig"],
#   "trains_require": "trait_<type>" for those two.
# BUILDING_TAGS gains every enclave type -> ["enclave"].
const CAPTURE_TICKS := 400          # 20 s of uncontested presence
const CAPTURE_RADIUS := 3           # Chebyshev tiles from the footprint
const GUARD_RADIUS := 7             # guards engage player units within 7 tiles of the enclave centre
const GUARD_LEASH := 9              # guards never chase beyond 9 tiles from the centre; then walk home
const GUARD_MAX := 5
const GUARD_RESPAWN_TICKS := 1200   # one guard per 60 s while neutral and below GUARD_MAX
const RAIL_COOLDOWN := 1200
const RAIL_MAX_UNITS := 10
const RAIL_RANGE := 3               # units within 3 tiles (Chebyshev, footprint) of a station can board
UNITS += {
  "warden":     {"hp": 60, "speed": 54, "attack": 7, "range": 1500, "cooldown": 40, "armor": 1, "sight": 7,
                 "cost": {}, "train_ticks": 1, "pop": 0, "builder": false, "military": true},
  "sentinel":   {"hp": 40, "speed": 54, "attack": 6, "range": 5000, "cooldown": 40, "armor": 0, "sight": 8,
                 "cost": {}, "train_ticks": 1, "pop": 0, "builder": false, "military": true},
  "bone_rider": {"hp": 90, "speed": 90, "attack": 7, "range": 1500, "cooldown": 36, "armor": 1, "sight": 7,
                 "cost": {"food": 80, "fuel": 40}, "train_ticks": 560, "pop": 1, "builder": false, "military": true},
  "war_rig":    {"hp": 260, "speed": 36, "attack": 6, "siege": 24, "range": 1500, "cooldown": 60, "armor": 4, "sight": 6,
                 "cost": {"scrap": 150, "fuel": 100, "tech": 25}, "train_ticks": 900, "pop": 1, "builder": false, "military": true},
}
UNIT_TAGS += {"warden": ["guard", "military", "infantry"], "sentinel": ["guard", "military", "ranged"],
              "bone_rider": ["military", "cavalry"], "war_rig": ["military", "siege"]}
# scavenger gains base stat "farm_harvest_pct": 0
RESEARCH += {
  "trait_rail_clan":        {"name": "Rail Link",        "cost": {"scrap": 200, "fuel": 100, "tech": 50}, "ticks": 900,  "requires": [], "trait": "rail_clan",        "effects": []},
  "trait_signal_keepers":   {"name": "Signal Network",   "cost": {"scrap": 150, "tech": 50},              "ticks": 600,  "requires": [], "trait": "signal_keepers",   "effects": [{"scope": "building", "match": "enclave", "stat": "sight", "add": 10}]},
  "trait_dam_wardens":      {"name": "Irrigation Works", "cost": {"scrap": 150, "fuel": 50, "tech": 50},  "ticks": 700,  "requires": [], "trait": "dam_wardens",      "effects": [{"scope": "unit", "match": "worker", "stat": "farm_harvest_pct", "add": -40}]},
  "trait_bone_riders":      {"name": "Beast Taming",     "cost": {"food": 150, "fuel": 100, "tech": 50},  "ticks": 800,  "requires": [], "trait": "bone_riders",      "effects": []},
  "trait_foundry_children": {"name": "War Foundry",      "cost": {"scrap": 200, "fuel": 150, "tech": 75}, "ticks": 1000, "requires": [], "trait": "foundry_children", "effects": []},
}
```

## Rules

- **Hostility:** `Combat.valid_target(u, t)` becomes: `t` exists, is a unit or building, isn't a resource, isn't an invulnerable enclave, and `u.owner != t.owner` with at least one of them ≥ 0 (players fight guards and each other; guards never fight guards). The `attack` command accepts any such target (including guards).
- **Guards** (owner -1, `home_id` = their enclave, `home_tile` = their spawn tile; both hashed): idle guards acquire the nearest player unit whose position is within `GUARD_RADIUS` tiles of the enclave centre (staggered like auto-acquire); they drop a target and walk back to their home tile when it leaves `GUARD_LEASH`; damaged guards retaliate under the same leash. Guards never gather/build and have pop 0.
- **Map placement:** `MapGenerator` outputs `"enclaves": [{"type", "tile"}]` — 3 mirrored pairs (6 enclaves). Player-0-half anchors (top-left tiles): home pair `(36, 26)`, contested pair A `(38, 85)`, contested pair B `(54, 69)`; each mirrored to `(125 - x, 125 - y)` (3×3 footprint point mirror). If an anchor's 3×3 area isn't passable after terrain generation, force OPEN within radius 5 of the footprint centre (mirrored too). Resources are never placed within 9 tiles of an enclave centre. Types: shuffle `ENCLAVE_TYPES` with the map's `SimRng`; pairs get types [0], [1], [2] (home, A, B). Connectivity check also requires every enclave's ring reachable from start 0.
- **Match setup:** each enclave spawns neutral (owner -1, complete) with 3 wardens + 2 sentinels on its ring tiles (ascending ring order), `home_id` set.
- **Capture** (per enclave, `Capture.update` after Combat): guards alive (owner -1 units with this `home_id`) → no progress. Present players = players with units within `CAPTURE_RADIUS`. If the enclave is owned by O and O has a unit present, it's defended (no progress for others; progress decays 2/tick). Exactly one non-owner player P present: if `capture_player` is -1 or P → `capture_player = P`, progress +1; else progress −2 (switch to P at 0). Nobody present → progress −1 (min 0; `capture_player` resets to -1 at 0). Several players present → paused. At `CAPTURE_TICKS`: owner = P, progress 0, queue cleared **without refund**, rally reset, then traits recomputed. Captured enclaves don't respawn guards; neutral ones respawn per `GUARD_RESPAWN_TICKS` (alternating warden/sentinel, starting with warden) up to `GUARD_MAX`.
- **Enclaves and victory:** enclaves never count as buildings for defeat/victory. They're invulnerable (never damaged, never targeted).
- **Traits:** researching `trait_<type>` at an owned enclave of that type uses the plan-3 research rules plus: rejected if the player has already paid for that trait (even if suspended). On completion record `trait_paid[p][trait] = true` (hashed). After every ownership change and research completion, for every player and trait: active iff paid and the player owns ≥1 enclave of that type → `grant_research` if newly active, `revoke_research` if newly inactive. Units already trained stay when a trait is suspended; training/rail need it active.
- **Unit traits:** an enclave's `trains` require `trains_require` active (`_cmd_train` checks it; a queued item whose trait becomes suspended is removed with refund on the next Production tick).
- **Dam Wardens:** when harvesting a farm, harvest ticks = `Stats(gather_ticks) * (100 + Stats(farm_harvest_pct)) / 100` (floor 1); `farm_harvest_pct` floored at −90.
- **Foundry War Rig:** damage vs a building target = `max(1, attack + Stats(siege) - armor)`; vs units the siege term is ignored.
- **Rail Clan:** command `{"type": "rail", "player", "units", "station"}` (`Commands.rail(player, unit_ids, station_id)`): valid iff the player's `trait_rail_clan` is active, `world.tick >= rail_ready_at[p]`, `station` is an own complete Hub or own enclave. Boarding units = the command's own units that are within `RAIL_RANGE` of some *other* own station (Hub or enclave), first `RAIL_MAX_UNITS` by id. Each boarding unit is placed on a free ring tile of the destination (ascending ring order; units that don't fit stay) with its orders cleared (idle). If ≥1 unit moved: `rail_ready_at[p] = tick + RAIL_COOLDOWN` (hashed).
- **Hash:** add enclave capture state (`capture_player`, `capture_progress`), `home_id`, `trait_paid`, `rail_ready_at`.

## Review Focus

1. **Capture contested or interrupted** (two players present, owner returns, guards respawn mid-capture) → progress pauses/decays exactly per Rules; no flip while guards live. (Task 3)
2. **Enclave changes hands with research/units queued** → queue cleared with no refund; the new owner never receives research someone else paid for. (Task 3 / Task 4)
3. **Trait suspension and re-grant** — lose the last enclave of a type → effects revoked next tick; retake any enclave of that type → re-granted without paying again; a second enclave of the same type keeps it active. (Task 4)
4. **Guards never wander into bases** — they don't chase beyond `GUARD_LEASH` and return home. (Task 1)
5. **Rail transfer edge cases** — trait inactive, cooldown, destination ring full, units not near a station, enemy/neutral station → rejected or partial exactly per Rules. (Task 6)

---

### Task 1: Hostility rule and neutral guards

**Files:** Modify `sim/systems/combat.gd` (`valid_target`, guard acquisition/leash/return), `sim/world.gd` (`_cmd_attack`, `Entity.home_id` hashed), `sim/defs.gd` (warden/sentinel + tags), `sim/entity.gd`. Create `tests/test_guards.gd`.

- [ ] **Step 1: failing tests**
```gdscript
func _w() -> World:
    var w := World.new(GameMap.new(60), 2); return w
func _guard(w: World, type: String, tile: Vector2i, home: Entity) -> Entity:
    var g := w.spawn_unit(-1, type, tile); g.home_id = home.id; return g
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_player_can_attack_guard_and_guard_fights_back():
    var w := _w(); var home := w.spawn_building(-1, "wall", Vector2i(30, 30))   # stand-in home until Task 2
    var g := _guard(w, "warden", Vector2i(31, 32), home); var m := w.spawn_unit(0, "militia", Vector2i(32, 32))
    w.step([Commands.attack(0, [m.id], g.id)]); assert_eq(g.hp, 60 - 5); _run(w, 3); assert_true(m.hp < 45)
func test_guards_ignore_units_outside_radius_and_never_fight_guards():
    var w := _w(); var home := w.spawn_building(-1, "wall", Vector2i(30, 30))
    var g := _guard(w, "warden", Vector2i(31, 32), home); var g2 := _guard(w, "warden", Vector2i(32, 32), home)
    var far := w.spawn_unit(0, "scavenger", Vector2i(30, 41)); _run(w, 20)
    assert_eq(g.order, "idle"); assert_eq(far.hp, 25); assert_eq(g2.hp, 60)
func test_guard_leash_returns_home():
    var w := _w(); var home := w.spawn_building(-1, "wall", Vector2i(30, 30)); var g := _guard(w, "warden", Vector2i(31, 32), home)
    var bait := w.spawn_unit(0, "scavenger", Vector2i(34, 32)); _run(w, 10); assert_eq(g.order, "attack")
    bait.pos = Fx.tile_center(Vector2i(50, 32)); bait.tile = Vector2i(50, 32); _run(w, 200)
    assert_true(Fx.dist(g.pos, Fx.tile_center(Vector2i(31, 32))) <= 1500); assert_eq(g.order, "idle")
func test_guards_not_attackable_by_guards_and_resources_never_targets():
    var w := _w(); var r := w.spawn_resource("scrap_heap", Vector2i(5, 5)); var m := w.spawn_unit(0, "militia", Vector2i(6, 5))
    w.step([Commands.attack(0, [m.id], r.id)]); assert_eq(m.order, "idle")
```
(Task 2 replaces the wall stand-in with real enclaves; these tests then use an enclave.)
- [ ] **Step 2:** RED. **Step 3:** implement. **Step 4:** full suite green (goldens unchanged — no guards in matches yet). **Commit** `feat(sim): hostility rule and neutral guards`

---

### Task 2: Enclave defs, map placement, match setup

**Files:** Modify `sim/defs.gd`, `sim/map/map_generator.gd`, `sim/match_setup.gd`, `sim/world.gd` (victory exclusion, invulnerability, owned-only drop-off), tests `tests/test_enclaves.gd` (+ update map tests' expectations only where placement legitimately changes them).

- [ ] **Step 1: failing tests**
```gdscript
func test_six_enclaves_three_mirrored_pairs():
    for seed in [1, 2, 3, 21]:
        var g := MapGenerator.generate(seed); assert_eq(g.enclaves.size(), 6)
        var by_tile := {}; for e in g.enclaves: by_tile[e.tile] = e.type
        for e in g.enclaves: assert_eq(by_tile.get(Vector2i(125 - e.tile.x, 125 - e.tile.y), ""), e.type)
        var types := {}; for e in g.enclaves: types[e.type] = true
        assert_eq(types.size(), 3)
func test_enclave_sites_passable_reachable_and_resource_free():
    var g := MapGenerator.generate(4)
    for e in g.enclaves:
        for dy in 3: for dx in 3: assert_true(g.map.is_passable(e.tile + Vector2i(dx, dy)))
        for r in g.resources: assert_true(Fx.dist(Fx.tile_center(r.tile), Fx.tile_center(e.tile + Vector2i(1, 1))) > 9000)
func test_match_setup_spawns_neutral_enclaves_with_five_guards():
    var w := MatchSetup.create(7)
    var encl := w.entities.values().filter(func(e): return Defs.building_def(e.type).get("enclave", false))
    assert_eq(encl.size(), 6)
    for en in encl:
        assert_eq(en.owner, -1)
        assert_eq(w.entities.values().filter(func(u): return u.kind == "unit" and u.home_id == en.id).size(), 5)
func test_enclaves_invulnerable_and_excluded_from_victory():
    var w := World.new(GameMap.new(40), 2); w.spawn_building(0, "hub", Vector2i(1, 1))
    var en := w.spawn_building(1, "rail_clan", Vector2i(20, 20)); var m := w.spawn_unit(0, "militia", Vector2i(19, 21))
    w.step([Commands.attack(0, [m.id], en.id)]); assert_eq(en.hp, 3000); assert_eq(w.winner, 0)
func test_neutral_enclave_is_not_a_dropoff():
    var w := World.new(GameMap.new(40), 1); var en := w.spawn_building(-1, "dam_wardens", Vector2i(5, 5))
    assert_false(w.is_dropoff_for(en, "food")); en.owner = 0; assert_true(w.is_dropoff_for(en, "food"))
```
- [ ] **Step 2:** RED. **Step 3:** implement (also move Task 1 guard tests onto a real enclave home). **Step 4:** re-pin goldens (record old→new); full suite green. **Commit** `feat(sim): enclaves on the map with guards`

---

### Task 3: Capture, recapture, guard respawn

**Files:** Create `sim/systems/capture.gd`, `tests/test_capture.gd`. Modify `sim/world.gd` (step order: `Capture.update` after Combat, before Visibility; entity capture fields hashed).

- [ ] **Step 1: failing tests** — use `World.new(GameMap.new(40), 2)`, a neutral enclave at (20,20) spawned directly (no guards unless the test adds them), helper `_run`.
```gdscript
func test_uncontested_capture_takes_400_ticks()      # one militia adjacent: owner flips exactly on tick 400
func test_no_progress_while_guards_alive()           # guard with home_id alive → progress stays 0 after 500 ticks
func test_two_players_present_pause()                # progress frozen while both present
func test_leaving_decays_progress()                  # 200 ticks present, leave 100 → progress 100
func test_other_player_reverses_then_switches()      # P0 at 100, P1 alone → 50 ticks to 0 then P1 accumulates
func test_owner_presence_defends()                   # owned by P0 with a P0 unit present: P1 can't progress
func test_recapture_clears_queue_without_refund()    # P0 owns, queues trait research; P1 captures → queue empty, P0 stock not refunded
func test_guard_respawn_only_while_neutral()         # neutral with 0 guards gains 1 after 1200 ticks (warden), max 5; owned gains none
```
Write each with the exact numbers in its comment.
- [ ] **Step 2:** RED. **Step 3:** implement. **Step 4:** full suite green (re-pin goldens if moved). **Commit** `feat(sim): enclave capture and guard respawn`

---

### Task 4: Trait framework, Signal Keepers, Dam Wardens

**Files:** Create `sim/systems/traits.gd`, `tests/test_traits.gd`. Modify `sim/defs.gd` (trait research entries, `farm_harvest_pct`), `sim/world.gd` (`trait_paid` hashed, research rejection for paid traits), `sim/systems/production.gd` (completion records paid → Traits.recompute), `sim/systems/capture.gd` (recompute after ownership change), `sim/systems/gathering.gd` (farm harvest formula).

- [ ] **Step 1: failing tests**
```gdscript
func test_trait_research_only_at_owned_enclave_of_that_type()
func test_signal_network_extends_enclave_sight()         # owned signal_keepers enclave sight 6 → 16 after research
func test_irrigation_works_speeds_farm_harvest()          # farm harvest 40 → 24 ticks (and with salvage_tools: 30 → 18)
func test_losing_last_enclave_suspends_then_regrants()    # P1 captures → P0 effect gone; P0 retakes → effect back, no payment
func test_second_enclave_of_type_keeps_trait_active()      # P0 owns both of a pair; loses one → still active
func test_paid_trait_cannot_be_researched_again()          # even while suspended → rejected, nothing charged
```
- [ ] **Step 2:** RED. **Step 3:** implement. **Step 4:** green. **Commit** `feat(sim): enclave traits with suspension; signal and dam traits`

---

### Task 5: Bone Riders and the Foundry War Rig

**Files:** Modify `sim/defs.gd` (units/tags), `sim/world.gd` (`_cmd_train` checks `trains_require`), `sim/systems/production.gd` (drop suspended-trait queued units with refund), `sim/systems/combat.gd` (siege term). Create `tests/test_trait_units.gd`.

- [ ] **Step 1: failing tests**
```gdscript
func test_bone_rider_trains_only_with_active_trait()   # before: rejected, nothing charged; after: trains in 560 ticks
func test_suspension_drops_queued_trait_units_with_refund()
func test_war_rig_siege_vs_buildings_only()            # vs barracks (armor 1): 6+24-1 = 29; vs militia (armor 1): 5
func test_bone_rider_speed()                            # moves 90 milli-tiles per tick
```
- [ ] **Step 2:** RED. **Step 3:** implement. **Step 4:** green. **Commit** `feat(sim): bone riders and war rigs`

---

### Task 6: Rail Clan transfer

**Files:** Modify `sim/commands.gd`, `sim/world.gd` (`_cmd_rail`, `rail_ready_at` hashed). Create `tests/test_rail.gd`.

- [ ] **Step 1: failing tests**
```gdscript
func test_rail_moves_units_between_own_stations()      # 3 units by own hub → ring of own enclave; orders cleared; cooldown set to tick+1200
func test_rail_requires_active_trait_and_cooldown()     # inactive → nothing; second rail before 1200 ticks → nothing
func test_rail_only_boards_units_near_another_station() # far unit stays
func test_rail_caps_and_partial_when_ring_full()        # 12 units → first 10 by id; ring with only 4 free tiles → 4 move
func test_rail_rejects_enemy_or_neutral_station()
```
- [ ] **Step 2:** RED. **Step 3:** implement. **Step 4:** green. **Commit** `feat(sim): rail clan transfers`

---

### Task 7: Enclave visuals and UI

**Files:** `view/entity_view.gd` / `view/placeholder_meshes.gd` (enclave per-type silhouettes in neutral stone/gold that recolour to the owner's team colour; guard units grey-gold), `view/capture_bar.gd` (world-space progress bar over enclaves being captured, in the capturing player's colour), `view/ui/selection_panel.gd` (enclave panel: name, trait name + effect text, capture status / guard count), `view/ui/command_card.gd` (owned enclave: trait research button; unit-trait enclaves: train button disabled with reason "Requires <Trait>" until active), `view/input/order_logic.gd` + `selection_controller.gd` (right-click an own station with units selected and Rail Link active → `rail` command when any selected unit is near another station; otherwise existing behaviour), `view/ui_style.gd` names, README.
- Tests (pure logic): right-click rail rules; card for owned/neutral/enemy enclaves; panel status text.
- Screenshot-only flag `--demo-enclave`: one neutral enclave with guards near player 0, one being captured (bar ~50%), one owned with trait researched. Look at the shots and iterate.
- **Commit** `feat(view): enclaves, capture bars, trait UI, rail orders`

---

### Task 8: Replay, demo, README

- `Replay.sample_schedule`: no enclave interaction needed beyond what MatchSetup adds (guards exist) — re-pin goldens if Tasks 2–7 moved them and add a test that the replay world has 6 enclaves and 30 guards at tick 0 and that no guard is farther than `GUARD_LEASH` tiles from its enclave at tick 3000.
- README: Enclaves section (what they are, capture rule, each trait with cost/effect, suspension, rail usage), and the controls added in Task 7.
- **Commit** `docs: enclaves; replay covers guards`

## Plan-4 done means
- All tests pass with a clean exit; goldens re-pinned deliberately.
- In game: scout enclaves, defeat guards, hold to capture, research each trait, train Bone Riders / War Rigs, rail troops between stations, and lose/regain traits when enclaves change hands.
