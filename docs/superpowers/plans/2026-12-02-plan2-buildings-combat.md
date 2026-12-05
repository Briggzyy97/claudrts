# Reclamation — Plan 2: Buildings, Training, Combat, Fog, Victory — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the plan-1 sandbox into a playable RTS loop: Scavengers construct buildings, buildings train units under a population cap, units fight (melee, ranged, towers), fog of war hides the map, and destroying every enemy building wins.

**Architecture:** Everything stays in the deterministic integer sim (`sim/`), driven only by command Dictionaries through `World.step`. New behaviour lives in focused static systems under `sim/systems/` called in a fixed order each tick; a per-tick spatial grid and a budgeted path queue keep costs bounded for hundreds of units. The view adds rendering for new entities, fog, health bars and an RTS command UI; testable UI logic lives in pure static helpers.

**Tech Stack:** Godot 4.7.2, GDScript, in-repo test runner, Xvfb + lavapipe screenshots.

**Spec:** `docs/superpowers/specs/2026-12-02-post-collapse-rts-design.md` (art direction is now voxel — placeholders in this plan should be simple box/voxel-like shapes; real voxel models come in plan 5).
**Carry-over input:** `docs/superpowers/plans/plan1-carryover.md`.

### Roadmap position
Plan 2 of 5. Plan 3: enclaves. Plan 4: eras/research + AI. Plan 5: voxel art, minimap, menus, export.

## Global Constraints

- Godot **4.7.2**, GDScript. Repo root `/home/user/reclamation`. Branch `feat/plan2-combat`.
- Sim: **20 ticks/s**; **no floats** in `sim/`; no `Node/SceneTree/Engine/OS/Time/randf/randi` in `sim/`; **no `static var`** in `sim/` (caches live on `World`/`GameMap` instances); entities processed in ascending id order; all actions are command Dictionaries via `World.step(commands)`.
- Positions: milli-tiles (`Fx.SCALE = 1000`), tile centre `tile*1000+500`; 1 tile = 1 m in the view, tile `(x,y)` → `Vector3(x+0.5, 0, y+0.5)`.
- Commands from players are untrusted: malformed, foreign, dead or wrong-kind ids are ignored silently (no engine errors).
- Golden replay hash (`tests/test_replay.gd`) changes only deliberately; tasks that change sim behaviour re-pin it and say so.
- Run tests: `godot --headless --path . --import` (after adding class_names) then `godot --headless --path . -s tests/run_tests.gd` (filter: `-- --filter=<substr>`). The runner fails any test emitting engine errors/warnings.
- Placeholder visuals: chunky box shapes in team colour (player 0 `#3a7bd5`, player 1 `#d5533a`), shared meshes/materials.

## Content values (Defs — pin exactly)

```gdscript
const POP_MAX := 200
const QUEUE_MAX := 5
const PATH_BUDGET := 16          # path computations per tick
const VIS_INTERVAL := 4          # fog recomputed every 4 ticks
const START_STOCK := {"food": 200, "scrap": 200, "fuel": 100, "tech": 0}   # unchanged
# ranges/distances in milli-tiles; cooldown/train/build in ticks; sight in tiles
const UNITS := {
  "scavenger": {"hp": 25, "speed": 60, "carry": 10, "gather_ticks": 40, "attack": 3, "range": 1500, "cooldown": 40,
                "armor": 0, "sight": 6, "cost": {"food": 50}, "train_ticks": 300, "pop": 1, "builder": true, "military": false},
  "militia":   {"hp": 45, "speed": 54, "attack": 6, "range": 1500, "cooldown": 40, "armor": 1, "sight": 6,
                "cost": {"food": 60, "scrap": 20}, "train_ticks": 420, "pop": 1, "builder": false, "military": true},
  "crossbow":  {"hp": 30, "speed": 54, "attack": 5, "range": 5000, "cooldown": 40, "armor": 0, "sight": 7,
                "cost": {"scrap": 25, "fuel": 40}, "train_ticks": 500, "pop": 1, "builder": false, "military": true},
}
const BUILDINGS := {
  "hub":        {"hp": 2000, "size": 3, "armor": 1, "cost": {"scrap": 300, "fuel": 100}, "build_ticks": 1200, "pop": 5,
                 "dropoff": ["food", "scrap", "fuel", "tech"], "trains": ["scavenger"], "sight": 8},
  "shelter":    {"hp": 400,  "size": 2, "armor": 0, "cost": {"scrap": 30},  "build_ticks": 300, "pop": 5, "sight": 3},
  "farm":       {"hp": 300,  "size": 2, "armor": 0, "cost": {"scrap": 60},  "build_ticks": 300, "food": 250, "sight": 2},
  "scrapyard":  {"hp": 600,  "size": 2, "armor": 0, "cost": {"scrap": 100}, "build_ticks": 400, "dropoff": ["scrap", "tech"], "sight": 4},
  "fuel_depot": {"hp": 600,  "size": 2, "armor": 0, "cost": {"scrap": 100}, "build_ticks": 400, "dropoff": ["fuel"], "sight": 4},
  "barracks":   {"hp": 1200, "size": 3, "armor": 1, "cost": {"scrap": 175}, "build_ticks": 800, "trains": ["militia", "crossbow"], "sight": 5},
  "watchtower": {"hp": 700,  "size": 1, "armor": 1, "cost": {"scrap": 100, "fuel": 25}, "build_ticks": 500,
                 "attack": 5, "range": 7000, "cooldown": 40, "sight": 10},
  "wall":       {"hp": 900,  "size": 1, "armor": 2, "cost": {"scrap": 5},   "build_ticks": 40, "sight": 1},
}
```
Missing keys default: `pop` 0, `dropoff` [], `trains` [], `attack` 0.

## Rules (decided here; tests pin them)

- **Damage** = `max(1, attack - target_armor)`; instant hit (no projectiles). Cooldown counts down 1/tick; attack fires when in range and cooldown == 0, then cooldown = def cooldown.
- **Distance to target** (`Combat.dist_to(u, t)`): unit target → `Fx.dist(u.pos, t.pos)`; building target → distance from `u.pos` to the footprint rectangle `[tile*1000, (tile+size)*1000]` (0 inside). In range iff `dist_to <= range`.
- **Death:** `hp <= 0` → entity removed immediately (buildings unblock tiles; a dying unit's carry is lost).
- **Population:** cap = `min(POP_MAX, Σ pop of owner's complete buildings)`; used = number of owner's units. A queued item starts training only when used < cap; otherwise it waits (timer stays 0).
- **Payment:** build pays on placement; train pays on queueing; `cancel` removes the last queued item and refunds its full cost; destroyed foundations refund nothing.
- **Placement** (`World.can_place(player, type, top_left)`): every footprint tile in bounds, terrain OPEN/RUBBLE, not blocked, no unit (any owner) on it, and explored by `player`. Plus affordability for the command (checked separately).
- **Construction:** foundation spawns with `complete = false`, `progress = 0`, `hp = 1`. Each tick, each builder adjacent to it (ring rule as gathering) adds 1 progress; hp rises with progress: `hp += max_hp*p_new/build_ticks - max_hp*p_old/build_ticks` (damage taken stays subtracted). At `progress >= build_ticks` → `complete = true`; farms then get `amount = 250` and their builders auto-gather them; other builders go idle.
- **Training:** queue of type strings (max 5); `train_timer` counts up while the head trains; at `train_ticks` the unit spawns on `Pathfinder.approach_tile(map, b.tile, rally_or_default, size)` where default rally target = tile below the footprint's centre; if a rally tile is set, the new unit gets a move order to it. If no passable ring tile exists, the timer holds at `train_ticks` until one appears.
- **Gathering generalised:** a gather target is a resource node, or a **complete farm owned by the unit's owner** (farm `amount` depletes; at 0 the farm is removed). Drop-off = nearest owned **complete** building whose `dropoff` contains the carried resource.
- **Auto-acquire:** idle military units (and watchtowers, units only, within their attack range) look for the nearest enemy unit within sight (ties lower id); if none, the nearest enemy non-wall building within sight. Runs for an entity when `(id + tick) % 5 == 0`. A military unit damaged while idle targets its attacker (if a unit). Chase gives up (→ idle) if the target is farther than `sight * 1500` from the chaser. Scavengers never auto-acquire.
- **Separation:** after movement, overlapping units (centre distance < 600) are pushed apart by `min((600 - d) / 2, 30)` each along their difference vector (zero vector → deterministic offset by id parity), never into impassable tiles. Harvesting units pushed out of adjacency re-path to their approach tile.
- **Fog:** per player `visible` and `explored` byte grids, recomputed at the end of every step where `tick % VIS_INTERVAL == 0`, **plus once at the start of the very first step (before commands)** so tick-0 orders see the initial reveal; computed by stamping discs (radius = sight) around each owned unit and complete building (foundations: radius 2). `explored` is sticky.
- **Victory:** after each tick, a player with **no buildings** (any state) is defeated; when exactly one player has buildings, `World.winner` = that player (else -1). Commands keep being accepted after a win (view shows the overlay).
- **Tick order in `World.step`:** prev_pos snapshot → (first step only: `Visibility.update`) → commands (in given order) → `Movement.service_paths` → `Movement.update` → `Separation.update` → `world.grid.rebuild` → `Construction.update` → `Production.update` → `Gathering.update` → `Combat.update` → `Visibility.update` (interval) → victory check → `tick += 1`.

## Commands (all through `World.step`)

| type | fields | who |
|---|---|---|
| move | units, tile | any own units (group goals spread, Task 1) |
| stop | units | any own units |
| gather | units, target | own builder units; target = resource or own complete farm |
| build | units, type, tile | own builder units; validates `can_place` + affordability, pays, spawns foundation, assigns builders |
| assist | units, target | own builder units; target = own incomplete building |
| attack | units, target | own units; target = enemy unit or building (owner ≠ player, ≥ 0) |
| train | building, type | own complete building whose `trains` has type; queue < 5; affordable |
| cancel | building | own building with non-empty queue |
| rally | building, tile | own building that trains |

## Review Focus

1. **Placing a building on units, unexplored ground, off-map, over blocked tiles, or without enough resources** → rejected and **nothing charged**. (Task 4 `test_build_rejections_charge_nothing`)
2. **A target dies mid-chase or on the same tick another attacker kills it** → remaining attackers retarget (military) or idle, no engine errors, and later commands naming the dead id are ignored. (Task 6 `test_target_killed_by_other_attacker_same_tick`)
3. **Population cap reached with units queued** → production pauses and resumes the tick after a shelter completes; cancel refunds exactly. (Task 5 `test_pop_cap_pauses_then_resumes`)
4. **A foundation destroyed while builders work on it** → builders go idle, tiles unblock, no refund. (Task 6 `test_foundation_destroyed_builders_idle`)
5. **A 100-unit group order** → no single tick exceeds the path budget; all units eventually arrive, spread over distinct tiles. (Task 1 `test_big_group_move_budgeted_and_spread`)

---

### Task 1: Sim performance groundwork (carry-over)

**Files:**
- Modify: `sim/world.gd`, `sim/systems/movement.gd`, `sim/pathfinder.gd`, `sim/map/game_map.gd`, `sim/systems/gathering.gd`, `sim/entity.gd`, `sim/defs.gd`, `tests/test_replay.gd`
- Create: `sim/formation.gd`, `tests/test_perf_groundwork.gd`

**Interfaces:**
- Produces: `World` keeps a maintained ascending id array (`sorted_ids()` returns it without sorting; append on `_add`, erase on remove).
- Produces: `Defs.PATH_BUDGET := 16`. `Entity.path_pending: bool = false`, `Entity.path_goal: Vector2i = Vector2i(-1, -1)`. `World.path_queue: Array` (FIFO of unit ids).
- Produces: `Movement.plan_path(world, unit, goal)` now **enqueues** (sets `path = []`, `path_pending = true`, `path_goal = goal`, appends id once). `Movement.service_paths(world)` computes up to `PATH_BUDGET` queued paths per tick (FIFO; skips removed units or ones no longer pending). `static func arrived(u: Entity) -> bool` = `u.path.is_empty() and not u.path_pending`. **Every place that treated an empty path as arrival (movement idle transition, gathering states, `_path_reaches`/`start_to_resource`) must use `arrived` and defer reachability checks until the path is computed.**
- Produces: `class_name Formation` — `static func spread(map: GameMap, goal: Vector2i, n: int) -> Array[Vector2i]`: BFS outward from `Pathfinder.nearest_passable(map, goal)` over passable tiles of the same region, neighbour order (0,-1),(1,0),(0,1),(-1,0), returning the first `n` tiles. `_cmd_move` assigns `spread[i]` to the i-th unit (ascending id).
- Produces: pathfinder scratch buffers reused across calls (stored on the `GameMap` instance with a generation stamp instead of re-filling).
- Produces: `state_hash` additionally includes `next_id`, `hash(map.blocked)`, and `path_pending`.

- [ ] **Step 1: Write failing tests** (`tests/test_perf_groundwork.gd`)

```gdscript
func test_sorted_ids_maintained():
    var w := World.new(GameMap.new(20), 1)
    var a := w.spawn_unit(0, "scavenger", Vector2i(1, 1)); var b := w.spawn_unit(0, "scavenger", Vector2i(2, 1))
    var c := w.spawn_unit(0, "scavenger", Vector2i(3, 1)); w.remove_entity(b.id)
    assert_eq(w.sorted_ids(), [a.id, c.id])
func test_path_budget_per_tick():
    var w := World.new(GameMap.new(64), 1); var ids := []
    for i in 40: ids.append(w.spawn_unit(0, "scavenger", Vector2i(i % 20, i / 20)).id)
    w.step([Commands.move(0, ids, Vector2i(60, 60))])
    var computed := ids.filter(func(id): return not w.get_entity(id).path_pending).size()
    assert_eq(computed, 16)
func test_formation_spread_distinct_passable():
    var m := GameMap.new(20); m.set_terrain(Vector2i(10, 10), GameMap.WATER)
    var s := Formation.spread(m, Vector2i(10, 10), 9)
    assert_eq(s.size(), 9); assert_eq(s[0], Vector2i(10, 9))
    var seen := {}
    for t in s: assert_true(m.is_passable(t)); assert_false(seen.has(t)); seen[t] = true
func test_big_group_move_budgeted_and_spread():
    var w := World.new(GameMap.new(128), 1); var ids := []
    for i in 100: ids.append(w.spawn_unit(0, "scavenger", Vector2i(2 + i % 10, 2 + i / 10)).id)
    var worst := 0
    w.step([Commands.move(0, ids, Vector2i(110, 110))])
    for t in 2400:
        var t0 := Time.get_ticks_usec(); w.step([]); worst = maxi(worst, Time.get_ticks_usec() - t0)
    var tiles := {}
    for id in ids:
        var u: Entity = w.get_entity(id); assert_eq(u.order, "idle"); tiles[u.tile] = true
    assert_eq(tiles.size(), 100)
    assert_true(worst < 30000, "worst tick %d us" % worst)
func test_gathering_still_works_with_queued_paths():
    var w := MatchSetup.create(21); var sched := Replay.sample_schedule(w)
    for t in 2400: w.step(sched.get(t, []))
    assert_true(w.stock[0].scrap > 200)
```
(Separation doesn't exist yet; distinct tiles come from Formation.)

- [ ] **Step 2: Run** `-- --filter=test_perf_groundwork` → FAIL.
- [ ] **Step 3: Implement** per Interfaces; keep all existing tests green.
- [ ] **Step 4: Re-pin the golden hash** in `tests/test_replay.gd` (behaviour changed deliberately: queued paths + hash fields); note old and new value in the commit message.
- [ ] **Step 5: Run all tests** → PASS. **Commit** `perf(sim): maintained ids, budgeted path queue, formation spread, reusable path buffers`

---

### Task 2: Data model, drop-off types and farms

**Files:**
- Modify: `sim/defs.gd`, `sim/entity.gd`, `sim/world.gd`, `sim/systems/gathering.gd`, `sim/match_setup.gd`
- Create: `tests/test_economy_model.gd`

**Interfaces:**
- Produces: `Defs` exactly as **Content values** above, plus helpers `static func unit_def(type) -> Dictionary`, `static func building_def(type) -> Dictionary`, `static func stat(def: Dictionary, key: String, default)`.
- Produces: `Entity` new fields: `complete: bool = true`, `progress: int = 0`, `queue: Array[String] = []`, `train_timer: int = 0`, `rally: Vector2i = Vector2i(-1, -1)`, `cooldown: int = 0`, `max_hp: int = 0`. `order` adds `"build"` and `"attack"`.
- Produces: `World.spawn_building(owner, type, top_left, complete := true) -> Entity` (incomplete → hp 1, progress 0). `spawn_unit` sets `max_hp`.
- Produces: `World.is_dropoff_for(b: Entity, res: String) -> bool` (owned complete building with res in `dropoff`); `World.is_gatherable_by(t: Entity, u: Entity) -> bool` (resource node, or complete farm with `t.owner == u.owner`).
- Gathering: drop-off search uses `is_dropoff_for`; gather command and retarget accept farms per `is_gatherable_by` (retarget for food may pick own farms or crops, nearest, ties id); harvesting a farm depletes `amount`, removing it at 0.
- `state_hash` adds `complete, progress, queue, train_timer, rally, cooldown`.

- [ ] **Step 1: Write failing tests**

```gdscript
func _w() -> World: return World.new(GameMap.new(40), 2)
func test_scrap_drops_at_scrapyard_not_fuel_depot():
    var w := _w(); w.spawn_building(0, "fuel_depot", Vector2i(10, 5))
    var yard := w.spawn_building(0, "scrapyard", Vector2i(20, 5)); var s := w.spawn_resource("scrap_heap", Vector2i(14, 6))
    var u := w.spawn_unit(0, "scavenger", Vector2i(13, 6))
    w.step([Commands.gather(0, [u.id], s.id)])
    for i in 900: w.step([])
    assert_true(w.stock[0].scrap > 200)
    assert_true(w.is_dropoff_for(yard, "scrap")); assert_false(w.is_dropoff_for(w.get_entity(1), "scrap"))
func test_incomplete_building_is_not_dropoff():
    var w := _w(); var y := w.spawn_building(0, "scrapyard", Vector2i(5, 5), false)
    assert_false(w.is_dropoff_for(y, "scrap")); assert_eq(y.hp, 1); assert_false(y.complete)
func test_farm_gatherable_only_by_owner_when_complete():
    var w := _w(); var f := w.spawn_building(0, "farm", Vector2i(5, 5)); f.amount = 250
    var mine := w.spawn_unit(0, "scavenger", Vector2i(4, 4)); var theirs := w.spawn_unit(1, "scavenger", Vector2i(8, 8))
    assert_true(w.is_gatherable_by(f, mine)); assert_false(w.is_gatherable_by(f, theirs))
func test_farm_depletes_and_is_removed():
    var w := _w(); w.spawn_building(0, "hub", Vector2i(1, 1)); var f := w.spawn_building(0, "farm", Vector2i(6, 1)); f.amount = 3
    var u := w.spawn_unit(0, "scavenger", Vector2i(5, 1))
    w.step([Commands.gather(0, [u.id], f.id)])
    for i in 600: w.step([])
    assert_eq(w.get_entity(f.id), null); assert_eq(w.stock[0].food, 203)
func test_defs_defaults():
    assert_eq(Defs.stat(Defs.building_def("shelter"), "trains", []), [])
    assert_eq(Defs.stat(Defs.building_def("hub"), "pop", 0), 5)
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Re-pin golden hash (hash fields added).** **Step 5: Run all** → PASS. **Commit** `feat(sim): building/unit data model, typed drop-offs, farms`

---

### Task 3: Economy rules — affordability, population, placement

**Files:**
- Create: `sim/economy.gd`, `tests/test_economy_rules.gd`
- Modify: `sim/world.gd`

**Interfaces:**
- Produces `class_name Economy` (static): `can_afford(world, player, cost: Dictionary) -> bool`; `pay(world, player, cost) -> bool` (all-or-nothing); `refund(world, player, cost)`; `pop_cap(world, player) -> int`; `pop_used(world, player) -> int`.
- Produces `World.can_place(player: int, type: String, top_left: Vector2i) -> bool` per **Rules** (needs `explored` — until Task 9 exists, `World.explored` is initialised fully explored for every player; Task 9 replaces that).
- Produces `World.owned_building(player: int, id) -> Entity` (null unless int id of own building).

- [ ] **Step 1: Write failing tests**

```gdscript
func test_pay_all_or_nothing():
    var w := World.new(GameMap.new(20), 1)
    assert_false(Economy.pay(w, 0, {"scrap": 150, "fuel": 500})); assert_eq(w.stock[0].scrap, 200)
    assert_true(Economy.pay(w, 0, {"scrap": 150, "fuel": 50})); assert_eq(w.stock[0].scrap, 50); assert_eq(w.stock[0].fuel, 50)
func test_pop_cap_counts_complete_only_and_caps_200():
    var w := World.new(GameMap.new(128), 1)
    w.spawn_building(0, "hub", Vector2i(1, 1)); w.spawn_building(0, "shelter", Vector2i(10, 1), false)
    assert_eq(Economy.pop_cap(w, 0), 5)
    for i in 50: w.spawn_building(0, "shelter", Vector2i(2 * (i % 25), 20 + 2 * (i / 25)))
    assert_eq(Economy.pop_cap(w, 0), 200)
func test_can_place_rules():
    var w := World.new(GameMap.new(20), 2)
    w.map.set_terrain(Vector2i(5, 5), GameMap.WATER); w.spawn_unit(1, "militia", Vector2i(10, 10))
    assert_true(w.can_place(0, "shelter", Vector2i(1, 1)))
    assert_false(w.can_place(0, "shelter", Vector2i(4, 4)))      # water
    assert_false(w.can_place(0, "shelter", Vector2i(9, 9)))      # unit on footprint
    assert_false(w.can_place(0, "barracks", Vector2i(18, 18)))   # off-map
    w.spawn_building(0, "wall", Vector2i(2, 2))
    assert_false(w.can_place(0, "shelter", Vector2i(1, 1)))      # blocked
func test_owned_building_filters():
    var w := World.new(GameMap.new(20), 2); var b := w.spawn_building(1, "barracks", Vector2i(1, 1))
    assert_eq(w.owned_building(0, b.id), null); assert_eq(w.owned_building(1, b.id), b); assert_eq(w.owned_building(1, "x"), null)
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all** → PASS. **Commit** `feat(sim): affordability, population and placement rules`

---

### Task 4: Construction — build and assist

**Files:**
- Create: `sim/systems/construction.gd`, `tests/test_construction.gd`
- Modify: `sim/world.gd` (`_cmd_build`, `_cmd_assist`, `_apply_command` routing, step order), `sim/commands.gd`

**Interfaces:**
- Produces `Commands.build(player, unit_ids, type, tile) -> Dictionary`, `Commands.assist(player, unit_ids, building_id) -> Dictionary`.
- `_cmd_build`: filter to builder units; type must exist in `Defs.BUILDINGS`; `tile` Vector2i; `can_place` and `Economy.pay` must both succeed (check placement before paying) else ignore; spawn foundation (`complete=false`); builders get `order="build"`, `target_id`, path to `approach_tile` (footprint).
- `_cmd_assist`: target must be own incomplete building; same assignment.
- Produces `class_name Construction` — `static func update(world)`: per builder (ascending id) with `order == "build"`: target gone/complete → (farm builder → gather that farm) else idle; arrived and adjacent → add 1 progress per builder per tick with the hp rule; completion at `build_ticks`.

- [ ] **Step 1: Write failing tests**

```gdscript
func _setup() -> Array:
    var w := World.new(GameMap.new(40), 2); w.spawn_building(0, "hub", Vector2i(1, 1))
    var u := w.spawn_unit(0, "scavenger", Vector2i(6, 2)); return [w, u]
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_build_shelter_completes_and_adds_pop():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.build(0, [a[1].id], "shelter", Vector2i(8, 2))])
    assert_eq(w.stock[0].scrap, 170)
    _run(w, 400)
    var s: Entity = w.entities.values().filter(func(e): return e.type == "shelter")[0]
    assert_true(s.complete); assert_eq(s.hp, 400); assert_eq(Economy.pop_cap(w, 0), 10); assert_eq(a[1].order, "idle")
func test_two_builders_twice_as_fast():
    var a := _setup(); var w: World = a[0]; var u2 := w.spawn_unit(0, "scavenger", Vector2i(6, 3))
    w.step([Commands.build(0, [a[1].id, u2.id], "shelter", Vector2i(8, 2))]); _run(w, 40)
    var s: Entity = w.entities.values().filter(func(e): return e.type == "shelter")[0]
    var p := s.progress; _run(w, 10); assert_eq(s.progress - p, 20)
func test_hp_grows_with_progress():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.build(0, [a[1].id], "shelter", Vector2i(8, 2))])
    var s: Entity = w.entities.values().filter(func(e): return e.type == "shelter")[0]
    while s.progress < 150: w.step([])
    assert_eq(s.hp, 1 + 200)
func test_build_rejections_charge_nothing():
    var a := _setup(); var w: World = a[0]; var id: int = a[1].id
    w.spawn_unit(1, "militia", Vector2i(20, 20)); w.map.set_terrain(Vector2i(30, 30), GameMap.WATER)
    for cmd in [Commands.build(0, [id], "shelter", Vector2i(19, 19)), Commands.build(0, [id], "shelter", Vector2i(30, 30)),
                Commands.build(0, [id], "barracks", Vector2i(39, 39)), Commands.build(0, [id], "hub", Vector2i(10, 10)),
                Commands.build(0, [id], "castle", Vector2i(10, 10))]:
        w.step([cmd])
    assert_eq(w.stock[0], Defs.START_STOCK); assert_eq(w.entities.values().filter(func(e): return e.kind == "building").size(), 1)
func test_military_cannot_build():
    var a := _setup(); var w: World = a[0]; var m := w.spawn_unit(0, "militia", Vector2i(6, 4))
    w.step([Commands.build(0, [m.id], "shelter", Vector2i(8, 2))]); assert_eq(w.stock[0].scrap, 200)
func test_assist_and_farm_builder_auto_gathers():
    var a := _setup(); var w: World = a[0]; var u2 := w.spawn_unit(0, "scavenger", Vector2i(6, 4))
    w.step([Commands.build(0, [a[1].id], "farm", Vector2i(8, 2))])
    var f: Entity = w.entities.values().filter(func(e): return e.type == "farm")[0]
    w.step([Commands.assist(0, [u2.id], f.id)]); _run(w, 300)
    assert_true(f.complete); assert_eq(f.amount <= 250, true); assert_eq(a[1].order, "gather"); assert_eq(a[1].target_id, f.id)
```
(`test_foundation_destroyed_builders_idle` lives in Task 6, which adds damage.)

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all** → PASS. **Commit** `feat(sim): construction with builders, foundations and farms`

---

### Task 5: Training, queues, rally, population blocking

**Files:**
- Create: `sim/systems/production.gd`, `tests/test_production.gd`
- Modify: `sim/world.gd` (`_cmd_train`, `_cmd_cancel`, `_cmd_rally`; building-command routing using `"building"` field), `sim/commands.gd`

**Interfaces:**
- Produces `Commands.train(player, building_id, type)`, `Commands.cancel(player, building_id)`, `Commands.rally(player, building_id, tile)` → dicts `{"type", "player", "building", ...}`.
- `_apply_command` routes building commands without requiring `units`.
- Produces `class_name Production` — `static func update(world)` per Rules (Training + Population).

- [ ] **Step 1: Write failing tests**

```gdscript
func _setup() -> Array:
    var w := World.new(GameMap.new(40), 2); var hub := w.spawn_building(0, "hub", Vector2i(5, 5)); return [w, hub]
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func _units(w: World, type: String) -> Array: return w.entities.values().filter(func(e): return e.type == type)
func test_train_scavenger_takes_300_ticks():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.train(0, a[1].id, "scavenger")]); assert_eq(w.stock[0].food, 150)
    _run(w, 298); assert_eq(_units(w, "scavenger").size(), 0); _run(w, 2); assert_eq(_units(w, "scavenger").size(), 1)
func test_queue_max_and_cancel_refunds():
    var a := _setup(); var w: World = a[0]; w.stock[0].food = 1000
    for i in 7: w.step([Commands.train(0, a[1].id, "scavenger")])
    assert_eq(a[1].queue.size(), 5); assert_eq(w.stock[0].food, 750)
    w.step([Commands.cancel(0, a[1].id)]); assert_eq(a[1].queue.size(), 4); assert_eq(w.stock[0].food, 800)
func test_wrong_building_or_owner_rejected():
    var a := _setup(); var w: World = a[0]; var enemy := w.spawn_building(1, "hub", Vector2i(30, 30))
    w.step([Commands.train(0, a[1].id, "militia"), Commands.train(0, enemy.id, "scavenger")])
    assert_eq(a[1].queue.size(), 0); assert_eq(enemy.queue.size(), 0); assert_eq(w.stock[0].food, 200)
func test_pop_cap_pauses_then_resumes():
    var a := _setup(); var w: World = a[0]; w.stock[0].food = 1000
    for i in 5: w.spawn_unit(0, "scavenger", Vector2i(1, i))
    w.step([Commands.train(0, a[1].id, "scavenger")]); _run(w, 400)
    assert_eq(_units(w, "scavenger").size(), 5); assert_eq(a[1].train_timer, 0)
    var s := w.spawn_building(0, "shelter", Vector2i(20, 20), false); s.progress = 299
    var b := w.spawn_unit(0, "scavenger", Vector2i(19, 20)); w.step([Commands.assist(0, [b.id], s.id)])
    _run(w, 330); assert_eq(_units(w, "scavenger").size(), 7)
func test_rally_moves_new_unit():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.rally(0, a[1].id, Vector2i(20, 6)), Commands.train(0, a[1].id, "scavenger")]); _run(w, 600)
    assert_eq(_units(w, "scavenger")[0].tile, Vector2i(20, 6))
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all** → PASS. **Commit** `feat(sim): unit training, queues, rally points and population cap`

---

### Task 6: Combat core

**Files:**
- Create: `sim/systems/combat.gd`, `tests/test_combat.gd`
- Modify: `sim/world.gd` (`_cmd_attack`, `damage`, `kill`), `sim/commands.gd`

**Interfaces:**
- Produces `Commands.attack(player, unit_ids, target_id)`.
- Produces `World.damage(target: Entity, amount: int, attacker_id: int) -> void` (removes at hp ≤ 0; records `last_attacker` on the target for retaliation — add `Entity.last_attacker: int = -1`).
- Produces `class_name Combat` — `static func dist_to(u: Entity, t: Entity) -> int`; `static func update(world)`: per attacker (units with `order == "attack"`, and watchtowers) in ascending id: cooldown tick-down; target gone → military: try acquire (Task 7 adds acquisition; until then idle) else idle; in range → attack per Rules; out of range → (re)path to target tile (units) or `approach_tile` (buildings) at most every 10 ticks or when target tile changed. Watchtowers never move and take no commands; their targeting is implemented in Task 7 (leave a hook here).
- `_cmd_attack`: target must exist, `owner >= 0` and `owner != player`.

- [ ] **Step 1: Write failing tests**

```gdscript
func _w() -> World: return World.new(GameMap.new(40), 2)
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_dist_to_building_rect():
    var w := _w(); var b := w.spawn_building(1, "barracks", Vector2i(10, 10)); var u := w.spawn_unit(0, "militia", Vector2i(8, 11))
    assert_eq(Combat.dist_to(u, b), 1500)
func test_militia_kills_scavenger():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(5, 5)); var s := w.spawn_unit(1, "scavenger", Vector2i(6, 5))
    w.step([Commands.attack(0, [m.id], s.id)]); _run(w, 200)
    assert_eq(w.get_entity(s.id), null); assert_eq(m.order, "idle")
func test_damage_formula_and_cooldown():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(5, 5)); var t := w.spawn_unit(1, "militia", Vector2i(6, 5))
    w.step([Commands.attack(0, [m.id], t.id)])
    assert_eq(t.hp, 45 - 5); _run(w, 39); assert_eq(t.hp, 40); _run(w, 1); assert_eq(t.hp, 35)
func test_crossbow_attacks_from_range_without_moving():
    var w := _w(); var c := w.spawn_unit(0, "crossbow", Vector2i(5, 5)); var t := w.spawn_unit(1, "scavenger", Vector2i(9, 5))
    w.step([Commands.attack(0, [c.id], t.id)]); assert_eq(t.hp, 20); assert_eq(c.tile, Vector2i(5, 5))
func test_chases_out_of_range_target():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(2, 2)); var t := w.spawn_unit(1, "scavenger", Vector2i(12, 2))
    w.step([Commands.attack(0, [m.id], t.id)]); _run(w, 400); assert_eq(w.get_entity(t.id), null)
func test_target_killed_by_other_attacker_same_tick():
    var w := _w(); var a := w.spawn_unit(0, "militia", Vector2i(5, 5)); var b := w.spawn_unit(0, "militia", Vector2i(5, 6))
    var t := w.spawn_unit(1, "scavenger", Vector2i(6, 5)); t.hp = 5
    w.step([Commands.attack(0, [a.id, b.id], t.id)])
    assert_eq(w.get_entity(t.id), null); _run(w, 5); assert_eq(b.order, "idle")
    w.step([Commands.attack(0, [a.id], t.id)]); assert_eq(a.order, "idle")
func test_cannot_attack_own_or_neutral():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(5, 5)); var own := w.spawn_unit(0, "scavenger", Vector2i(6, 5))
    var r := w.spawn_resource("scrap_heap", Vector2i(7, 5))
    w.step([Commands.attack(0, [m.id], own.id), Commands.attack(0, [m.id], r.id)]); assert_eq(m.order, "idle")
func test_destroying_building_unblocks():
    var w := _w(); var wall := w.spawn_building(1, "wall", Vector2i(6, 5)); wall.hp = 4
    var m := w.spawn_unit(0, "militia", Vector2i(5, 5)); w.step([Commands.attack(0, [m.id], wall.id)])
    assert_eq(w.get_entity(wall.id), null); assert_true(w.map.is_passable(Vector2i(6, 5)))
func test_foundation_destroyed_builders_idle():
    var w := _w(); w.spawn_building(0, "hub", Vector2i(1, 1)); var u := w.spawn_unit(0, "scavenger", Vector2i(6, 2))
    w.step([Commands.build(0, [u.id], "shelter", Vector2i(8, 2))]); _run(w, 30)
    var s: Entity = w.entities.values().filter(func(e): return e.type == "shelter")[0]
    var m := w.spawn_unit(1, "militia", Vector2i(10, 3)); s.hp = 2
    w.step([Commands.attack(1, [m.id], s.id)]); w.step([])
    assert_eq(w.get_entity(s.id), null); assert_eq(u.order, "idle"); assert_true(w.map.is_passable(Vector2i(8, 2)))
    assert_eq(w.stock[0].scrap, 170)
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all** → PASS. **Commit** `feat(sim): combat — attack orders, damage, chasing, destruction`

---

### Task 7: Spatial grid, auto-acquire, retaliation, watchtowers

**Files:**
- Create: `sim/spatial_grid.gd`, `tests/test_acquire.gd`
- Modify: `sim/world.gd` (`grid` member, rebuilt per tick), `sim/systems/combat.gd`

**Interfaces:**
- Produces `class_name SpatialGrid extends RefCounted`: cell = 4 tiles; `func rebuild(world: World) -> void` (units and buildings bucketed by centre, ids ascending); `func query(center: Vector2i, radius_milli: int) -> Array` — ids whose centre lies within `radius_milli` (buildings: within radius + half footprint), ascending.
- Combat gains acquisition per **Rules → Auto-acquire** (staggered `(id + tick) % 5 == 0`), retaliation via `last_attacker`, chase give-up at `sight * 1500`, and watchtower targeting (nearest enemy unit within tower range; keeps target while in range).

- [ ] **Step 1: Write failing tests**

```gdscript
func _w() -> World: return World.new(GameMap.new(60), 2)
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_grid_query_ascending_and_radius():
    var w := _w(); var a := w.spawn_unit(0, "militia", Vector2i(10, 10)); var b := w.spawn_unit(0, "militia", Vector2i(13, 10))
    w.spawn_unit(0, "militia", Vector2i(30, 30)); w.grid.rebuild(w)
    assert_eq(w.grid.query(Fx.tile_center(Vector2i(10, 10)), 3000), [a.id, b.id])
func test_idle_militia_acquires_enemy_in_sight():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(10, 10)); var e := w.spawn_unit(1, "scavenger", Vector2i(15, 10))
    _run(w, 10); assert_eq(m.order, "attack"); assert_eq(m.target_id, e.id)
func test_scavengers_do_not_acquire():
    var w := _w(); var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10)); w.spawn_unit(1, "scavenger", Vector2i(12, 10))
    _run(w, 20); assert_eq(s.order, "idle")
func test_out_of_sight_not_acquired():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(10, 10)); w.spawn_unit(1, "scavenger", Vector2i(20, 10))
    _run(w, 20); assert_eq(m.order, "idle")
func test_retaliation_when_attacked():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(10, 10)); var c := w.spawn_unit(1, "crossbow", Vector2i(10, 14))
    w.step([Commands.attack(1, [c.id], m.id)]); _run(w, 2); assert_eq(m.target_id, c.id)
func test_watchtower_shoots_units_in_range_only():
    var w := _w(); w.spawn_building(0, "watchtower", Vector2i(10, 10))
    var near := w.spawn_unit(1, "scavenger", Vector2i(15, 10)); var far := w.spawn_unit(1, "scavenger", Vector2i(25, 10))
    _run(w, 10); assert_true(near.hp < 25); assert_eq(far.hp, 25)
func test_chase_gives_up_beyond_leash():
    var w := _w(); var m := w.spawn_unit(0, "militia", Vector2i(10, 10)); var e := w.spawn_unit(1, "scavenger", Vector2i(14, 10))
    _run(w, 6); e.pos = Fx.tile_center(Vector2i(40, 10)); e.tile = Vector2i(40, 10); _run(w, 15)
    assert_eq(m.order, "idle")
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all** → PASS. **Commit** `feat(sim): spatial grid, auto-acquire, retaliation, watchtowers`

---

### Task 8: Unit separation and harvest adjacency recheck

**Files:**
- Create: `sim/systems/separation.gd`, `tests/test_separation.gd`
- Modify: `sim/world.gd` (step order), `sim/systems/gathering.gd`

**Interfaces:**
- Produces `class_name Separation` — `static func update(world)` per **Rules → Separation** (uses the previous tick's grid or a local bucket pass; deterministic, ascending ids, pairs processed once with a < b).
- Gathering: a harvesting unit no longer adjacent to its target re-paths to its approach tile (state `to_resource`).

- [ ] **Step 1: Write failing tests**

```gdscript
func test_stacked_units_spread_apart():
    var w := World.new(GameMap.new(30), 1); var ids := []
    for i in 5: ids.append(w.spawn_unit(0, "militia", Vector2i(10, 10)).id)
    for t in 60: w.step([])
    for i in ids.size():
        for j in range(i + 1, ids.size()):
            assert_true(Fx.dist(w.get_entity(ids[i]).pos, w.get_entity(ids[j]).pos) >= 500)
func test_never_pushed_into_water():
    var w := World.new(GameMap.new(30), 1)
    for x in 30: w.map.set_terrain(Vector2i(x, 11), GameMap.WATER)
    for i in 6: w.spawn_unit(0, "militia", Vector2i(10, 10))
    for t in 60: w.step([])
    for e in w.entities.values(): assert_true(w.map.is_passable(Fx.to_tile(e.pos)))
func test_separation_deterministic():
    var make := func():
        var w := World.new(GameMap.new(30), 1)
        for i in 8: w.spawn_unit(0, "militia", Vector2i(10, 10))
        for t in 40: w.step([])
        return w.state_hash()
    assert_eq(make.call(), make.call())
func test_gatherers_still_deliver_with_separation():
    var w := MatchSetup.create(21); var sched := Replay.sample_schedule(w)
    for t in 2400: w.step(sched.get(t, []))
    assert_true(w.stock[0].scrap > 200); assert_true(w.stock[1].food > 200)
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Re-pin golden hash.** **Step 5: Run all** → PASS. **Commit** `feat(sim): unit separation; gatherers recover adjacency`

---

### Task 9: Fog of war (sim)

**Files:**
- Create: `sim/systems/visibility.gd`, `tests/test_visibility.gd`
- Modify: `sim/world.gd` (replace Task 3's fully-explored stub)

**Interfaces:**
- Produces `World.visible: Array[PackedByteArray]`, `World.explored: Array[PackedByteArray]`, `World.vis_version: int` (increments on each recompute), `World.is_visible(player, t: Vector2i) -> bool`, `World.is_explored(player, t) -> bool`; disc offset cache per radius stored on the World instance.
- Produces `class_name Visibility` — `static func update(world)` per **Rules → Fog** (end of step when `tick % VIS_INTERVAL == 0`, and once before commands on the first step).

- [ ] **Step 1: Write failing tests**

```gdscript
func test_unit_reveals_disc_of_sight():
    var w := World.new(GameMap.new(40), 2); w.spawn_unit(0, "scavenger", Vector2i(20, 20)); w.step([])
    assert_true(w.is_visible(0, Vector2i(26, 20))); assert_false(w.is_visible(0, Vector2i(27, 20)))
    assert_true(w.is_visible(0, Vector2i(24, 24))); assert_false(w.is_visible(0, Vector2i(25, 25)))
    assert_false(w.is_visible(1, Vector2i(20, 20)))
func test_explored_is_sticky():
    var w := World.new(GameMap.new(40), 1); var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5)); w.step([])
    w.step([Commands.move(0, [u.id], Vector2i(35, 35))])
    for i in 800: w.step([])
    assert_false(w.is_visible(0, Vector2i(5, 5))); assert_true(w.is_explored(0, Vector2i(5, 5)))
func test_recomputed_on_interval_only():
    var w := World.new(GameMap.new(40), 1); w.spawn_unit(0, "scavenger", Vector2i(5, 5))
    w.step([]); var v := w.vis_version   # first step: initial reveal + tick-0 interval
    w.step([]); w.step([]); w.step([]); assert_eq(w.vis_version, v); w.step([]); assert_eq(w.vis_version, v + 1)
func test_cannot_place_in_unexplored():
    var w := World.new(GameMap.new(60), 1); w.spawn_unit(0, "scavenger", Vector2i(5, 5)); w.step([])
    assert_true(w.can_place(0, "shelter", Vector2i(7, 5))); assert_false(w.can_place(0, "shelter", Vector2i(50, 50)))
```
(Disc: tile within radius r iff dx²+dy² ≤ r².) Existing tests that build far from units must still pass — adjust their setups only by adding a nearby unit or a step, never by weakening assertions; list any such edits in the report.

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all** → PASS. **Commit** `feat(sim): fog of war visibility and exploration`

---

### Task 10: Victory, extended replay, golden hash

**Files:**
- Modify: `sim/world.gd` (`winner`, victory check), `sim/replay.gd`, `tests/test_replay.gd`
- Create: `tests/test_victory.gd`

**Interfaces:**
- Produces `World.winner: int = -1`, `World.defeated: Array[bool]`; included in `state_hash`.
- `Replay.sample_schedule` extended (keeping existing entries): tick 100: player 0's lowest-id scavenger builds a `shelter` at the first tile `t` (scanning outward from hub tile + (4, 0), row-major within a 6×6 box) where `can_place` is true; tick 900: player 0 queues 1 scavenger at its hub; tick 1500: player 1's lowest-id scavenger is ordered to attack player 0's hub (it will be killed or keep hitting — either is fine; it exercises combat deterministically).

- [ ] **Step 1: Write failing tests**

```gdscript
func test_destroying_last_building_wins():
    var w := World.new(GameMap.new(40), 2); var h0 := w.spawn_building(0, "hub", Vector2i(1, 1)); var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
    w.step([]); assert_eq(w.winner, -1)
    w.damage(h1, 5000, -1); w.step([]); assert_eq(w.winner, 0); assert_true(w.defeated[1])
func test_units_alone_do_not_prevent_defeat():
    var w := World.new(GameMap.new(40), 2); w.spawn_building(0, "hub", Vector2i(1, 1)); w.spawn_unit(1, "militia", Vector2i(30, 30))
    w.step([]); assert_eq(w.winner, 0)
func test_foundation_counts_as_building():
    var w := World.new(GameMap.new(40), 2); w.spawn_building(0, "hub", Vector2i(1, 1)); w.spawn_building(1, "wall", Vector2i(30, 30), false)
    w.step([]); assert_eq(w.winner, -1)
func test_extended_replay_deterministic():
    var sched := Replay.sample_schedule(MatchSetup.create(21))
    assert_eq(Replay.run(21, sched, 3000), Replay.run(21, sched, 3000))
```
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Re-pin golden hash** (`Replay.run(21, sched, 2400)` constant) and add a second pinned constant for 3000 ticks with the extended schedule.
- [ ] **Step 5: Run all** → PASS. **Commit** `feat(sim): victory/defeat; extended deterministic replay`

---

### Task 11: View — new entities, construction, health bars, fog rendering

**Files:**
- Modify: `view/entity_view.gd`, `view/map_view.gd`, `view/game.gd`, `scenes/game.tscn`
- Create: `view/fog_view.gd`, `view/health_bars.gd`, `shaders/fogged.gdshaderinc` (or equivalent), `tests/test_view_rules.gd`

**Interfaces:**
- Produces `class_name ViewRules` (pure, static, testable): `static func entity_visible_to(world: World, player: int, e: Entity) -> bool` — own entities always; enemy units only on visible tiles; enemy buildings and resources once their tile (any footprint tile) is explored. `static func fog_value(world, player, t) -> int` → 255 visible, 128 explored, 0 unexplored. `static func show_health_bar(e: Entity, selected: bool) -> bool` — selected, or damaged (`hp < max_hp`) and not a resource.
- `FogView`: owns a 128×128 `Image`/`ImageTexture` (R8) set as a **global shader parameter** `fog_texture` (declare it in `project.godot` `[shader_globals]`); refreshed only when `world.vis_version` changes. Ground, rubble, ruins, water and entity materials sample it by world XZ: unexplored ×0.08, explored ×0.45 (slightly desaturated), visible ×1.
- `EntityView`: placeholder shapes for every building/unit type (distinct silhouettes: shelter low box, farm flat green-brown plot, scrapyard box + rust heap, fuel depot cylinder tank, barracks large box with roof, watchtower tall thin box, wall short block, militia capsule + short box "weapon", crossbow capsule + long thin box); incomplete buildings drawn as a lower, translucent "scaffold" scaled by `progress/build_ticks`; hides entities per `ViewRules.entity_visible_to(world, local_player, e)`.
- `HealthBars`: billboarded two-quad bars above entities per `show_health_bar`, green→red by hp ratio; shared meshes.

- [ ] **Step 1: Write failing tests** (`tests/test_view_rules.gd`)

```gdscript
func test_enemy_unit_hidden_outside_vision():
    var w := World.new(GameMap.new(60), 2); w.spawn_unit(0, "scavenger", Vector2i(5, 5))
    var near := w.spawn_unit(1, "scavenger", Vector2i(8, 5)); var far := w.spawn_unit(1, "scavenger", Vector2i(40, 40)); w.step([])
    assert_true(ViewRules.entity_visible_to(w, 0, near)); assert_false(ViewRules.entity_visible_to(w, 0, far))
func test_enemy_building_stays_shown_once_explored():
    var w := World.new(GameMap.new(60), 2); var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
    var b := w.spawn_building(1, "barracks", Vector2i(9, 5)); w.step([])
    w.step([Commands.move(0, [u.id], Vector2i(50, 50))])
    for i in 900: w.step([])
    assert_false(w.is_visible(0, Vector2i(9, 5))); assert_true(ViewRules.entity_visible_to(w, 0, b))
func test_fog_values():
    var w := World.new(GameMap.new(60), 1); w.spawn_unit(0, "scavenger", Vector2i(5, 5)); w.step([])
    assert_eq(ViewRules.fog_value(w, 0, Vector2i(5, 5)), 255); assert_eq(ViewRules.fog_value(w, 0, Vector2i(50, 50)), 0)
func test_health_bar_rules():
    var e := Entity.new(); e.kind = "unit"; e.hp = 10; e.max_hp = 10
    assert_false(ViewRules.show_health_bar(e, false)); assert_true(ViewRules.show_health_bar(e, true)); e.hp = 9; assert_true(ViewRules.show_health_bar(e, false))
```
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement ViewRules**; tests PASS.
- [ ] **Step 4: Implement FogView, EntityView changes, HealthBars.**
- [ ] **Step 5: Verify visually** with the screenshot tool (`shots/` under the plan workspace): a frame showing explored-but-not-visible dimming and black unexplored areas, a scaffold, and health bars. Look at it and fix anything unreadable.
- [ ] **Step 6: Run all tests** → PASS. **Commit** `feat(view): buildings/units placeholders, construction scaffolds, health bars, fog of war`

---

### Task 12: Command UI — build/train cards, placement, selection panel, control groups, victory overlay

**Files:**
- Create: `view/ui/command_card.gd` (pure logic `CommandCard` + a `Control` presenter), `view/ui/placement.gd`, `view/ui/selection_panel.gd`, `view/ui/control_groups.gd`, `view/ui/end_overlay.gd`, `tests/test_command_ui.gd`
- Modify: `view/input/order_logic.gd`, `view/input/selection_controller.gd`, `view/hud.gd`, `view/game.gd`, `scenes/game.tscn`

**Interfaces:**
- Produces `class_name CommandCard` (pure): `static func buttons_for(world: World, player: int, selection: Array) -> Array` → list of `{"action": "build"|"train"|"cancel", "type": String, "hotkey": String, "enabled": bool}`. Builders selected → build buttons with hotkeys **Q shelter, W farm, E scrapyard, R fuel_depot, A barracks, S watchtower, D wall, F hub**, enabled iff affordable. A single own complete building selected → its `trains` with hotkeys Q, W… in order (enabled iff affordable and queue < 5), plus `cancel` (hotkey X) when its queue is non-empty. Mixed/none → [].
- `OrderLogic.order_for_right_click` extended: enemy unit/building → `attack`; own incomplete building with builders selected → `assist`; own complete farm with builders → `gather`; resource with builders → `gather`; a single own training building selected and ground clicked → `rally`; otherwise `move`. Military-only selection right-clicking a resource → `move`.
- Produces `class_name ControlGroups extends RefCounted` (pure): `assign(n: int, ids: Array)`, `recall(n: int, world: World) -> Array` (drops dead ids).
- Placement mode: ghost footprint follows the cursor tile, tinted green when `world.can_place(local_player, type, tile)` and affordable, red otherwise; left-click queues `Commands.build` with the selected builders; shift keeps placement active; right-click/Esc cancels.
- Selection panel: single selection → name, hp/max_hp, carry or production queue with progress; multiple → counts by type. HUD adds `Pop used/cap`.
- Control groups: Ctrl+1..9 assigns, 1..9 recalls. Esc clears placement, then selection.
- End overlay: when `world.winner != -1` show "Victory" / "Defeat" with a "Play again" button (reloads the scene).

- [ ] **Step 1: Write failing tests**

```gdscript
func _w() -> World:
    var w := World.new(GameMap.new(40), 2)
    w.spawn_building(0, "hub", Vector2i(1, 1)); w.spawn_unit(0, "scavenger", Vector2i(6, 2))   # ids 1, 2
    w.spawn_unit(0, "militia", Vector2i(7, 2)); w.spawn_unit(1, "militia", Vector2i(20, 20))  # ids 3, 4
    w.spawn_building(0, "shelter", Vector2i(10, 1), false)                                       # id 5
    w.step([]); return w
func test_builder_card_has_build_buttons_with_hotkeys():
    var b := CommandCard.buttons_for(_w(), 0, [2])
    assert_eq(b[0], {"action": "build", "type": "shelter", "hotkey": "Q", "enabled": true})
    assert_eq(b.filter(func(x): return x.type == "hub")[0].enabled, false)
func test_hub_card_trains_scavenger_and_cancel_when_queued():
    var w := _w(); assert_eq(CommandCard.buttons_for(w, 0, [1]).map(func(x): return x.action), ["train"])
    w.step([Commands.train(0, 1, "scavenger")])
    assert_eq(CommandCard.buttons_for(w, 0, [1]).map(func(x): return x.hotkey), ["Q", "X"])
func test_right_click_enemy_is_attack_and_unfinished_is_assist():
    var w := _w()
    assert_eq(OrderLogic.order_for_right_click(w, 0, [3], 4, Vector2i(20, 20)).type, "attack")
    assert_eq(OrderLogic.order_for_right_click(w, 0, [2], 5, Vector2i(10, 1)).type, "assist")
    assert_eq(OrderLogic.order_for_right_click(w, 0, [3], 5, Vector2i(10, 1)).type, "move")
func test_right_click_ground_with_building_is_rally():
    assert_eq(OrderLogic.order_for_right_click(_w(), 0, [1], -1, Vector2i(9, 9)).type, "rally")
func test_control_groups_drop_dead():
    var w := _w(); var g := ControlGroups.new(); g.assign(1, [2, 3]); w.remove_entity(3)
    assert_eq(g.recall(1, w), [2])
```
(Note `order_for_right_click` now receives building ids in the selection; selection of an own building is a single-building selection.)
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement pure logic**; tests PASS.
- [ ] **Step 4: Implement presenters, placement ghost, panel, HUD pop, control groups, end overlay; wire into the scene.**
- [ ] **Step 5: Run all tests** → PASS. **Commit** `feat(view): command card, building placement, selection panel, control groups, end overlay`

---

### Task 13: Demo modes, raid option, screenshots, README

**Files:**
- Modify: `view/game.gd`, `tools/screenshot.gd`, `README.md`
- Create: `tests/test_demo_setup.gd`

**Interfaces:**
- Produces `class_name DemoSetup` (pure, in `view/demo_setup.gd`): `static func battle(world: World) -> Array` — spawns 8 militia + 4 crossbow per player facing each other near the map centre and returns the opening attack commands; `static func raid_commands(world: World, attacker: int) -> Array` — spawns 6 militia for `attacker` next to its hub and returns one attack command targeting the other player's hub.
- `game.gd` flags: `--demo-build` (player 0 scavengers build a barracks then train 2 militia; fast-forward under screenshot), `--demo-battle` (DemoSetup.battle; fast-forward 15 s under screenshot), `--raid=SECONDS` (at that sim time, apply `raid_commands(world, 1)` — gives a human something to fight before the AI exists).
- Screenshots for build, battle, and fog; README documents new controls, hotkeys, command card, control groups, flags.

- [ ] **Step 1: Write failing tests**

```gdscript
func test_battle_setup_is_symmetric_and_fights():
    var w := MatchSetup.create(5); var cmds := DemoSetup.battle(w)
    var count := func(p, t): return w.entities.values().filter(func(e): return e.owner == p and e.type == t).size()
    assert_eq(count.call(0, "militia"), 8); assert_eq(count.call(1, "crossbow"), 4)
    w.step(cmds)
    for i in 600: w.step([])
    assert_true(count.call(0, "militia") + count.call(1, "militia") < 16)
func test_raid_targets_enemy_hub():
    var w := MatchSetup.create(5); var cmds := DemoSetup.raid_commands(w, 1)
    assert_eq(cmds.size(), 1); assert_eq(cmds[0].type, "attack"); assert_eq(w.get_entity(cmds[0].target).owner, 0)
```
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Screenshots** (build, battle with health bars, fog) — look at each.
- [ ] **Step 5: README update; run all tests** → PASS. **Commit** `feat(view): demo modes, raid option, docs`

---

## Plan-2 done means
- All tests pass headless; golden hashes pinned for 2400 and 3000 ticks.
- In the game you can: build every Scavenger-era building with a placement ghost, train Scavengers/Militia/Crossbows under a pop cap, fight with health bars and towers, explore through fog, and win by destroying all enemy buildings (via `--raid` or a demo).
