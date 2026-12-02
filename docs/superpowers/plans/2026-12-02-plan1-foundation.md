# Reclamation — Plan 1: Foundation (deterministic sim + 3D sandbox) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Godot 4 project where you can watch a generated post-collapse map in 3D, select your Scavengers, move them, and have them gather all four resources into your Hub — driven by a deterministic, replayable simulation.

**Architecture:** All game logic lives in `sim/` as plain GDScript classes (no nodes, no floats, no physics) that advance in fixed 20 Hz ticks from a list of command dictionaries. The `view/` layer only reads simulation state and draws it in 3D, interpolating between ticks; player input becomes command dictionaries, the same path the AI and future online play will use.

**Tech Stack:** Godot 4.7.2-stable (built from source, headless-capable), GDScript, a tiny in-repo test runner (no third-party test framework), Xvfb + Mesa for screenshots.

**Spec:** `docs/superpowers/specs/2026-12-02-post-collapse-rts-design.md`

### Roadmap (this is plan 1 of 5)
1. **Foundation** (this plan): toolchain, sim core, map, pathfinding, movement, gathering, determinism, 3D view, selection/orders.
2. Buildings, construction, training, population, combat, fog of war, victory/defeat.
3. Enclaves: guards, capture, traits, contesting, the 5 v1 enclaves.
4. Eras + research, scripted AI opponent.
5. Look & UI: asset packs, lighting pass, minimap, command card, menus, desktop export.

## Global Constraints

- Engine: Godot **4.7.2-stable**, GDScript only. Project root = repo root `/home/user/reclamation` (contains `project.godot`).
- Simulation: **20 ticks/s**; **no floats** anywhere in `sim/`; positions are `Vector2i` in milli-tiles (`Fx.SCALE = 1000`; tile centre = `tile * 1000 + 500`).
- Simulation code must not reference `Node`, `SceneTree`, `Engine`, `OS`, `Time`, or `randf/randi`. Randomness only via `SimRng`.
- Iterate entities in ascending id order in every system (determinism).
- All player/AI actions are command `Dictionary`s applied through `World.step(commands)`.
- Rendering: 1 tile = 1 metre; tile `(x, y)` → `Vector3(x + 0.5, 0, y + 0.5)`. Forward+ renderer.
- Map: 128×128, 2 players, point-symmetric (fair).
- Run tests with: `godot --headless --path . -s tests/run_tests.gd` (exit code 0 = pass). Run `godot --headless --path . --import` once first and after adding any `class_name`.

## Review Focus

1. **Right-click on water/ruins or an unreachable tile** → units walk to the nearest reachable tile and stop; no freeze, no error. (Task 4 `test_blocked_goal_uses_nearest_passable`, Task 6 `test_move_to_water_stops_nearby`)
2. **A resource runs out while Scavengers are walking to or harvesting it** → they switch to the nearest node of the same resource within 10 tiles, else go idle holding their load. (Task 7 `test_depleted_node_retargets`, `test_depleted_no_alternative_goes_idle`)
3. **Commands with stale, foreign or nonsense ids/types** (dead units, enemy units, buildings, unknown command type) → ignored silently; matters for online play. (Task 5 `test_command_ignores_foreign_and_missing_units`, `test_unknown_command_ignored`)
4. **A frame hitch (e.g. 2 s stall)** → sim catches up at most 5 ticks per frame, never spirals. (Task 9 `test_driver_caps_ticks_per_frame`)
5. **Many units ordered to one tile** → every unit finishes its move and goes idle (stacking is acceptable in plan 1). (Task 6 `test_group_move_all_arrive`)

---

### Task 1: Toolchain, repository and test runner

**Files:**
- Create: `/home/user/reclamation/project.godot`, `.gitignore`, `tests/test_case.gd`, `tests/run_tests.gd`, `tests/test_smoke.gd`, `README.md`

**Interfaces:**
- Produces: `TestCase` base class (`tests/test_case.gd`, `class_name TestCase extends RefCounted`) with `assert_eq(actual, expected, msg := "")`, `assert_true(cond, msg := "")`, `assert_false(cond, msg := "")`, `assert_ne(a, b, msg := "")`. Each records failures in `var failures: Array[String]`.
- Produces: runner `tests/run_tests.gd` (`extends SceneTree`): loads every `res://tests/test_*.gd`, instantiates it, calls every method whose name starts with `test_` (fresh instance per method), prints `PASS`/`FAIL file::method` plus messages, prints a total, `quit(0)` if all pass else `quit(1)`. Optional filter: a user arg `--filter=<substring>` (via `OS.get_cmdline_user_args()`) runs only matching `file::method`.

- [ ] **Step 1: Install build dependencies**

Run: `apt-get update && apt-get install -y scons pkg-config libx11-dev libxcursor-dev libxinerama-dev libgl1-mesa-dev libglu1-mesa-dev libasound2-dev libpulse-dev libudev-dev libxi-dev libxrandr-dev libwayland-dev xvfb mesa-vulkan-drivers libgl1-mesa-dri`
Expected: exits 0.

- [ ] **Step 2: Build Godot 4.7.2 editor from source**

```bash
cd /home/user && GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot /home/user/godot-src
cd /home/user/godot-src && scons platform=linuxbsd target=editor production=yes debug_symbols=no -j4
cp bin/godot.linuxbsd.editor.x86_64 /usr/local/bin/godot
```
Run in background with a long timeout (expect 45–90 min on 4 cores). If the session's network later allows GitHub release downloads, the official `Godot_v4.7.2-stable_linux.x86_64.zip` may be used instead.
Verify: `godot --version` prints a line starting `4.7.2.stable`.

- [ ] **Step 3: Create repo + project skeleton**

`git init` in `/home/user/reclamation`. `project.godot`: `config/name="Reclamation"`, `config/features=PackedStringArray("4.7", "Forward Plus")`, `run/main_scene="res://scenes/game.tscn"` (scene arrives in Task 9). `.gitignore`: `.godot/` and `/export/` (keep `*.import` files tracked).

- [ ] **Step 4: Write `tests/test_smoke.gd`**

```gdscript
extends TestCase
func test_arithmetic_is_integer():
    assert_eq(7 / 2, 3)
func test_failure_is_reported_by_runner_selfcheck():
    var t := TestCase.new()
    t.assert_eq(1, 2, "expected")
    assert_eq(t.failures.size(), 1)
```

- [ ] **Step 5: Run it to verify it fails** — `godot --headless --path . -s tests/run_tests.gd` → fails (runner/TestCase missing).

- [ ] **Step 6: Implement `tests/test_case.gd` and `tests/run_tests.gd`** per Interfaces.

- [ ] **Step 7: Run** `godot --headless --path . --import && godot --headless --path . -s tests/run_tests.gd` → `2 passed, 0 failed`, exit 0. Also confirm a deliberately failing test makes exit code 1, then remove it.

- [ ] **Step 8: README** — how to build Godot, import, run tests, run the game. **Commit:** `git add -A && git commit -m "chore: project skeleton, Godot toolchain notes, test runner"`

---

### Task 2: Fixed-point math and deterministic RNG

**Files:**
- Create: `sim/fx.gd`, `sim/sim_rng.gd`, `tests/test_fx.gd`, `tests/test_sim_rng.gd`

**Interfaces:**
- Produces `class_name Fx` (static only): `const SCALE := 1000`; `static func tile_center(t: Vector2i) -> Vector2i`; `static func to_tile(p: Vector2i) -> Vector2i` (floor division, works for 0..max); `static func isqrt(n: int) -> int` (floor sqrt, integer Newton); `static func dist(a: Vector2i, b: Vector2i) -> int` (Euclidean, milli-tiles, via isqrt); `static func step_toward(from: Vector2i, to: Vector2i, max_step: int) -> Vector2i` (returns `to` if within `max_step`, else moves exactly `max_step * d / dist` per axis using integer division).
- Produces `class_name SimRng extends RefCounted`: `func _init(seed: int)`; `func next_u32() -> int` (xorshift32: `x ^= x<<13; x ^= x>>17; x ^= x<<5`, each masked `& 0xFFFFFFFF`; seed 0 replaced by `0x9E3779B9`); `func range_int(lo: int, hi: int) -> int` (inclusive, `lo + next_u32() % (hi - lo + 1)`).

- [ ] **Step 1: Write failing tests**

```gdscript
# tests/test_fx.gd
extends TestCase
func test_tile_center(): assert_eq(Fx.tile_center(Vector2i(3, 4)), Vector2i(3500, 4500))
func test_to_tile(): assert_eq(Fx.to_tile(Vector2i(3999, 4000)), Vector2i(3, 4))
func test_isqrt():
    assert_eq(Fx.isqrt(0), 0); assert_eq(Fx.isqrt(15), 3); assert_eq(Fx.isqrt(16), 4)
    assert_eq(Fx.isqrt(2_000_000_000_000), 1414213)
func test_dist(): assert_eq(Fx.dist(Vector2i(0, 0), Vector2i(3000, 4000)), 5000)
func test_step_toward_partial(): assert_eq(Fx.step_toward(Vector2i(0, 0), Vector2i(3000, 4000), 500), Vector2i(300, 400))
func test_step_toward_arrives(): assert_eq(Fx.step_toward(Vector2i(0, 0), Vector2i(30, 40), 500), Vector2i(30, 40))
```
```gdscript
# tests/test_sim_rng.gd
extends TestCase
func test_same_seed_same_sequence():
    var a := SimRng.new(42); var b := SimRng.new(42)
    for i in 100: assert_eq(a.next_u32(), b.next_u32())
func test_different_seed_differs(): assert_ne(SimRng.new(1).next_u32(), SimRng.new(2).next_u32())
func test_known_first_value(): assert_eq(SimRng.new(1).next_u32(), 270369)
func test_range_inclusive_bounds():
    var r := SimRng.new(7)
    for i in 1000:
        var v := r.range_int(3, 5); assert_true(v >= 3 and v <= 5)
```

- [ ] **Step 2: Run** `godot --headless --path . -s tests/run_tests.gd --filter=test_fx` (and `test_sim_rng`) → FAIL (classes missing).
- [ ] **Step 3: Implement `sim/fx.gd` and `sim/sim_rng.gd`** per Interfaces; run `--import`.
- [ ] **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `feat(sim): fixed-point helpers and deterministic RNG`

---

### Task 3: Game map and symmetric map generator

**Files:**
- Create: `sim/defs.gd`, `sim/map/game_map.gd`, `sim/map/map_generator.gd`, `tests/test_game_map.gd`, `tests/test_map_generator.gd`

**Interfaces:**
- Consumes: `SimRng`, `Fx`.
- Produces `class_name Defs` (consts only):
  - `const RESOURCES := ["food", "scrap", "fuel", "tech"]`
  - `const START_STOCK := {"food": 200, "scrap": 200, "fuel": 100, "tech": 0}`
  - `const RESOURCE_NODES := {"food_crop": {"res": "food", "amount": 150}, "scrap_heap": {"res": "scrap", "amount": 300}, "fuel_well": {"res": "fuel", "amount": 400}, "tech_cache": {"res": "tech", "amount": 250}}`
  - `const UNITS := {"scavenger": {"hp": 25, "speed": 60, "carry": 10, "gather_ticks": 40}}` (speed in milli-tiles/tick = 1.2 tiles/s; gather 1 unit per 40 ticks = 0.5/s)
  - `const BUILDINGS := {"hub": {"hp": 2000, "size": 3, "dropoff": true}}`
- Produces `class_name GameMap extends RefCounted`: `const OPEN := 0, RUBBLE := 1, WATER := 2, RUIN := 3`; `var size: int`; `var terrain: PackedByteArray`; `var blocked: PackedByteArray` (1 = occupied by building/resource); `func _init(p_size: int)` (all OPEN, none blocked); `func in_bounds(t: Vector2i) -> bool`; `func get_terrain(t: Vector2i) -> int`; `func set_terrain(t: Vector2i, v: int) -> void`; `func set_blocked(t: Vector2i, b: bool) -> void`; `func is_passable(t: Vector2i) -> bool` (in bounds, terrain OPEN or RUBBLE, not blocked).
- Produces `class_name MapGenerator`: `static func generate(seed: int, size: int = 128) -> Dictionary` returning `{"map": GameMap, "starts": [Vector2i(16, 16), Vector2i(size - 17, size - 17)], "resources": Array[{"type": String, "tile": Vector2i}]}`.
  - Generate terrain for tiles with `y < size/2` (plus left half of the middle row) using `SimRng`: scatter 10 water blobs and 18 ruin blobs (radius 2–5) and RUBBLE noise (~10% of open tiles); then mirror every tile to `(size-1-x, size-1-y)`.
  - Force OPEN within radius 8 of each start.
  - Player-0 resources at seeded positions 6–12 tiles from start on open tiles: 2× `food_crop` clusters (4 tiles each), 2× `scrap_heap` clusters (4 each), 1× `fuel_well` cluster (3), 1× `tech_cache` (2); plus 12 extra single scattered nodes in player 0's half; then mirror all.
  - Does NOT set `blocked` (World does that when spawning).
  - Connectivity: if `Pathfinder` (Task 4) can't connect the starts, retry with `seed + 1` up to 20 times. *Until Task 4 exists, implement the check with a flood fill over passable tiles; Task 4 may keep the flood fill.*

- [ ] **Step 1: Write failing tests**

```gdscript
# tests/test_game_map.gd
extends TestCase
func test_new_map_open_and_passable():
    var m := GameMap.new(8)
    assert_true(m.is_passable(Vector2i(0, 0))); assert_false(m.in_bounds(Vector2i(8, 0)))
func test_water_and_ruin_block():
    var m := GameMap.new(8)
    m.set_terrain(Vector2i(1, 1), GameMap.WATER); m.set_terrain(Vector2i(2, 2), GameMap.RUIN)
    m.set_terrain(Vector2i(3, 3), GameMap.RUBBLE)
    assert_false(m.is_passable(Vector2i(1, 1))); assert_false(m.is_passable(Vector2i(2, 2)))
    assert_true(m.is_passable(Vector2i(3, 3)))
func test_blocked_tile_not_passable():
    var m := GameMap.new(8); m.set_blocked(Vector2i(4, 4), true)
    assert_false(m.is_passable(Vector2i(4, 4)))
```
```gdscript
# tests/test_map_generator.gd
extends TestCase
func test_same_seed_same_map():
    assert_eq(MapGenerator.generate(5).map.terrain, MapGenerator.generate(5).map.terrain)
func test_different_seed_different_map():
    assert_ne(MapGenerator.generate(5).map.terrain, MapGenerator.generate(6).map.terrain)
func test_point_symmetric():
    var m: GameMap = MapGenerator.generate(9).map
    for y in m.size: for x in m.size:
        assert_eq(m.get_terrain(Vector2i(x, y)), m.get_terrain(Vector2i(m.size-1-x, m.size-1-y)))
func test_starts_clear():
    var g := MapGenerator.generate(3)
    for s in g.starts: for dy in range(-8, 9): for dx in range(-8, 9):
        if dx*dx + dy*dy <= 64: assert_eq(g.map.get_terrain(s + Vector2i(dx, dy)), GameMap.OPEN)
func test_resources_mirrored_and_all_types_near_each_start():
    var g := MapGenerator.generate(11)
    for s in g.starts:
        for t in ["food_crop", "scrap_heap", "fuel_well", "tech_cache"]:
            var near := g.resources.filter(func(r): return r.type == t and Fx.dist(Fx.tile_center(r.tile), Fx.tile_center(s)) <= 12000)
            assert_true(near.size() >= 1, "%s near %s" % [t, s])
func test_resources_on_open_tiles_and_starts_connected():
    for seed in [1, 2, 3, 4, 5]:
        var g := MapGenerator.generate(seed)
        for r in g.resources: assert_eq(g.map.get_terrain(r.tile), GameMap.OPEN)
        assert_true(MapGenerator.starts_connected(g.map, g.starts[0], g.starts[1]))
```
(`static func starts_connected(map: GameMap, a: Vector2i, b: Vector2i) -> bool` is public on MapGenerator.)

- [ ] **Step 2: Run** filtered tests → FAIL.
- [ ] **Step 3: Implement** `defs.gd`, `game_map.gd`, `map_generator.gd`; `--import`.
- [ ] **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `feat(sim): game map and point-symmetric map generator`

---

### Task 4: Pathfinder

**Files:**
- Create: `sim/pathfinder.gd`, `tests/test_pathfinder.gd`

**Interfaces:**
- Consumes: `GameMap`.
- Produces `class_name Pathfinder` (static):
  - `static func find_path(map: GameMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]` — 8-directional A*, step costs 10 (orthogonal) / 14 (diagonal), octile heuristic, **no diagonal corner-cutting** (both orthogonal neighbours must be passable). Returns tiles excluding `from`, ending at the goal. If `to` is not passable, goal = `nearest_passable(map, to)`. Returns `[]` if already at goal or unreachable. Open-set ties broken by lower f, then lower h, then insertion counter (deterministic). Expansion cap 20 000 nodes → `[]`.
  - `static func nearest_passable(map: GameMap, t: Vector2i) -> Vector2i` — ring search outward from `t` (radius 1..size); within a ring pick min squared distance, ties by lower y then lower x. Returns `t` if already passable.
  - `static func approach_tile(map: GameMap, target: Vector2i, from: Vector2i, footprint: int = 1) -> Vector2i` — the passable tile on the ring just outside the `footprint×footprint` area whose top-left is `target`, closest to `from` (ties y then x); falls back to `nearest_passable(map, target)`.

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func _wall_map() -> GameMap:
    var m := GameMap.new(10)
    for y in range(0, 9): m.set_terrain(Vector2i(5, y), GameMap.RUIN)   # wall with gap at y=9
    return m
func test_straight_path(): 
    var p := Pathfinder.find_path(GameMap.new(10), Vector2i(0, 0), Vector2i(3, 0))
    assert_eq(p, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)] as Array[Vector2i])
func test_routes_around_wall():
    var p := Pathfinder.find_path(_wall_map(), Vector2i(2, 2), Vector2i(8, 2))
    assert_true(p.size() > 0); assert_eq(p[-1], Vector2i(8, 2)); assert_true(Vector2i(5, 9) in p)
func test_no_corner_cutting():
    var m := GameMap.new(4); m.set_terrain(Vector2i(1, 0), GameMap.RUIN); m.set_terrain(Vector2i(0, 1), GameMap.RUIN)
    assert_eq(Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(1, 1)), [] as Array[Vector2i])
func test_blocked_goal_uses_nearest_passable():
    var m := GameMap.new(10); m.set_terrain(Vector2i(6, 6), GameMap.WATER)
    var p := Pathfinder.find_path(m, Vector2i(0, 6), Vector2i(6, 6))
    assert_eq(p[-1], Vector2i(6, 5))   # ring-1 tie broken by lower y
func test_unreachable_returns_empty():
    var m := GameMap.new(6)
    for y in 6: m.set_terrain(Vector2i(3, y), GameMap.WATER)
    assert_eq(Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(5, 5)), [] as Array[Vector2i])
func test_deterministic():
    var m := MapGenerator.generate(4).map
    assert_eq(Pathfinder.find_path(m, Vector2i(16, 16), Vector2i(111, 111)), Pathfinder.find_path(m, Vector2i(16, 16), Vector2i(111, 111)))
func test_approach_tile_for_3x3():
    var t := Pathfinder.approach_tile(GameMap.new(20), Vector2i(10, 10), Vector2i(0, 11), 3)
    assert_eq(t, Vector2i(9, 11))
```

- [ ] **Step 2: Run** `--filter=test_pathfinder` → FAIL.
- [ ] **Step 3: Implement `sim/pathfinder.gd`**; `--import`.
- [ ] **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `feat(sim): deterministic A* pathfinder`

---

### Task 5: World core — entities, commands, tick, state hash, match setup

**Files:**
- Create: `sim/entity.gd`, `sim/commands.gd`, `sim/world.gd`, `sim/match_setup.gd`, `tests/test_world.gd`

**Interfaces:**
- Consumes: `Defs`, `GameMap`, `MapGenerator`, `Fx`.
- Produces `class_name Entity extends RefCounted`: `var id: int`, `owner: int` (-1 = neutral), `kind: String` (`"unit" | "building" | "resource"`), `type: String`, `pos: Vector2i` (milli-tiles; buildings: centre of footprint), `prev_pos: Vector2i`, `hp: int`, `tile: Vector2i` (resource tile / building top-left), `footprint: int` (1 for units/resources), `amount: int` (resources), and unit fields `order: String = "idle"` (`"idle" | "move" | "gather"`), `path: Array[Vector2i] = []`, `target_id: int = -1`, `gather_res: String = ""`, `gather_state: String = ""` (`"to_resource" | "harvesting" | "to_dropoff"`), `carry_res: String = ""`, `carry: int = 0`, `timer: int = 0`.
- Produces `class_name Commands` (static): `move(player: int, unit_ids: Array, tile: Vector2i) -> Dictionary` → `{"type": "move", "player", "units", "tile"}`; `gather(player: int, unit_ids: Array, resource_id: int) -> Dictionary` → `{"type": "gather", ..., "target"}`; `stop(player: int, unit_ids: Array) -> Dictionary` → `{"type": "stop", ...}`.
- Produces `class_name World extends RefCounted`:
  - `const TICK_RATE := 20`; `var tick: int = 0`; `var map: GameMap`; `var entities: Dictionary` (id → Entity); `var next_id: int = 1`; `var stock: Array` (per player, a copy of `Defs.START_STOCK`).
  - `func _init(p_map: GameMap, players: int)`.
  - `func spawn_unit(owner: int, type: String, tile: Vector2i) -> Entity` (pos = tile centre, hp from Defs).
  - `func spawn_building(owner: int, type: String, top_left: Vector2i) -> Entity` (marks footprint `blocked`; pos = centre of footprint).
  - `func spawn_resource(type: String, tile: Vector2i) -> Entity` (owner -1, amount from Defs, marks tile `blocked`).
  - `func remove_entity(id: int) -> void` (unblocks tiles).
  - `func get_entity(id: int) -> Entity` (null if missing).
  - `func sorted_ids() -> Array` (ascending).
  - `func owned_units(player: int, ids: Array) -> Array` — filters to existing `kind == "unit"` entities owned by `player`.
  - `func step(commands: Array) -> void` — for each entity `prev_pos = pos`; apply commands in given order (unknown `type` ignored; units filtered via `owned_units`); then `Movement.update(self)` and `Gathering.update(self)` (Task 5 creates stub files `sim/systems/movement.gd` (`class_name Movement`) and `sim/systems/gathering.gd` (`class_name Gathering`), each with `static func update(world: World) -> void: pass`, plus empty command handlers `_cmd_move/_cmd_gather/_cmd_stop` in World; Tasks 6–7 fill them in); then `tick += 1`.
  - `func state_hash() -> int` — builds one String from `tick`, each entity in sorted id order (`id, owner, kind, type, pos, hp, amount, order, gather_state, carry_res, carry, target_id, path.size()`), and each player's stock in `Defs.RESOURCES` order; returns `.hash()`.
- Produces `class_name MatchSetup` (static): `static func create(seed: int) -> World` — generate map; `World.new(map, 2)`; per player p: hub at `starts[p] - Vector2i(1, 1)`; 3 scavengers at `starts[p] + Vector2i(-1 + i, 3)` for i in 0..2; spawn every generated resource.

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func test_match_setup_contents():
    var w := MatchSetup.create(1)
    var units := w.entities.values().filter(func(e): return e.kind == "unit")
    var hubs := w.entities.values().filter(func(e): return e.type == "hub")
    assert_eq(units.size(), 6); assert_eq(hubs.size(), 2)
    assert_eq(w.stock[0], Defs.START_STOCK); assert_eq(w.stock[1], Defs.START_STOCK)
func test_spawn_building_blocks_footprint():
    var w := World.new(GameMap.new(20), 1)
    var h := w.spawn_building(0, "hub", Vector2i(5, 5))
    assert_false(w.map.is_passable(Vector2i(7, 7))); assert_true(w.map.is_passable(Vector2i(8, 8)))
    assert_eq(h.pos, Vector2i(6500, 6500))
func test_remove_entity_unblocks():
    var w := World.new(GameMap.new(10), 1); var r := w.spawn_resource("scrap_heap", Vector2i(2, 2))
    w.remove_entity(r.id); assert_true(w.map.is_passable(Vector2i(2, 2))); assert_eq(w.get_entity(r.id), null)
func test_step_advances_tick(): var w := MatchSetup.create(1); w.step([]); assert_eq(w.tick, 1)
func test_command_ignores_foreign_and_missing_units():
    var w := World.new(GameMap.new(20), 2)
    var mine := w.spawn_unit(0, "scavenger", Vector2i(1, 1)); var theirs := w.spawn_unit(1, "scavenger", Vector2i(2, 2))
    var hub := w.spawn_building(0, "hub", Vector2i(10, 10))
    assert_eq(w.owned_units(0, [mine.id, theirs.id, hub.id, 999]), [mine.id])
func test_unknown_command_ignored():
    var w := MatchSetup.create(1); var h := w.state_hash()
    var w2 := MatchSetup.create(1); w.step([{"type": "explode", "player": 0, "units": [1]}]); w2.step([])
    assert_eq(w.state_hash(), w2.state_hash()); assert_ne(h, w.state_hash())
func test_hash_same_seed_equal_different_seed_differs():
    assert_eq(MatchSetup.create(3).state_hash(), MatchSetup.create(3).state_hash())
    assert_ne(MatchSetup.create(3).state_hash(), MatchSetup.create(4).state_hash())
```

- [ ] **Step 2: Run** `--filter=test_world` → FAIL.
- [ ] **Step 3: Implement** entity, commands, world (with system stubs), match_setup; `--import`.
- [ ] **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `feat(sim): world, entities, commands, state hash, match setup`

---

### Task 6: Movement system and move/stop commands

**Files:**
- Modify: `sim/world.gd` (`_cmd_move`, `_cmd_stop`), `sim/systems/movement.gd`
- Create: `tests/test_movement.gd`

**Interfaces:**
- Consumes: `World`, `Entity`, `Pathfinder`, `Fx`, `Defs.UNITS[type].speed`.
- Produces: `class_name Movement` — `static func update(world: World) -> void`: for each unit (ascending id) with non-empty `path`, `pos = Fx.step_toward(pos, Fx.tile_center(path[0]), speed)`, popping waypoints when reached; leftover step distance carries to the next waypoint in the same tick. When a unit with `order == "move"` has an empty path, set `order = "idle"`.
- Produces: `static func set_path(world: World, unit: Entity, goal: Vector2i) -> void` on `Movement` — `unit.path = Pathfinder.find_path(world.map, Fx.to_tile(unit.pos), goal)`. Used by gathering.
- `_cmd_move`: for each owned unit: clear gather fields (`gather_res`, `gather_state`, `target_id = -1`; keep `carry`), `order = "move"`, `Movement.set_path(...)`. `_cmd_stop`: `order = "idle"`, `path = []`, clear gather fields.

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func _w() -> World: return World.new(GameMap.new(32), 1)
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_unit_moves_at_speed():
    var w := _w(); var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
    w.step([Commands.move(0, [u.id], Vector2i(10, 0))])
    assert_eq(u.pos, Vector2i(560, 500))
func test_unit_arrives_and_idles():
    var w := _w(); var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
    w.step([Commands.move(0, [u.id], Vector2i(10, 0))]); _run(w, 200)
    assert_eq(u.pos, Fx.tile_center(Vector2i(10, 0))); assert_eq(u.order, "idle")
func test_move_to_water_stops_nearby():
    var w := _w(); w.map.set_terrain(Vector2i(10, 0), GameMap.WATER)
    var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
    w.step([Commands.move(0, [u.id], Vector2i(10, 0))]); _run(w, 300)
    assert_eq(Fx.to_tile(u.pos), Vector2i(9, 0)); assert_eq(u.order, "idle")
func test_stop_halts():
    var w := _w(); var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
    w.step([Commands.move(0, [u.id], Vector2i(20, 0))]); _run(w, 5)
    w.step([Commands.stop(0, [u.id])]); var p := u.pos; _run(w, 10)
    assert_eq(u.pos, p); assert_eq(u.order, "idle")
func test_cannot_move_enemy_unit():
    var w := World.new(GameMap.new(32), 2); var u := w.spawn_unit(1, "scavenger", Vector2i(0, 0))
    w.step([Commands.move(0, [u.id], Vector2i(10, 0))]); assert_eq(u.order, "idle")
func test_group_move_all_arrive():
    var w := _w(); var ids := []
    for i in 12: ids.append(w.spawn_unit(0, "scavenger", Vector2i(i, 5)).id)
    w.step([Commands.move(0, ids, Vector2i(20, 20))]); _run(w, 600)
    for id in ids: assert_eq(w.get_entity(id).order, "idle")
```

- [ ] **Step 2: Run** `--filter=test_movement` → FAIL.
- [ ] **Step 3: Implement**; **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `feat(sim): unit movement and move/stop commands`

---

### Task 7: Gathering system and gather command

**Files:**
- Modify: `sim/world.gd` (`_cmd_gather`), `sim/systems/gathering.gd`
- Create: `tests/test_gathering.gd`

**Interfaces:**
- Consumes: `Movement.set_path`, `Pathfinder.approach_tile`, `Defs`.
- `_cmd_gather`: target must exist with `kind == "resource"`, else command ignored for all units. For each owned unit: `order = "gather"`, `target_id`, `gather_res = Defs.RESOURCE_NODES[target.type].res`, `gather_state = "to_resource"`; if carrying a *different* resource, drop it (`carry = 0`). Path to `approach_tile(map, target.tile, unit_tile)`.
- Produces `class_name Gathering` — `static func update(world: World) -> void`, per gather-unit (ascending id), state machine:
  - `to_resource`: when path empty → if target still exists, `harvesting` with `timer = 0` (no harvesting happens on the tick of this switch); else retarget.
  - `harvesting`: if target gone → retarget. `timer += 1`; every `gather_ticks` ticks move 1 from `target.amount` to `carry` (`carry_res = gather_res`). If `target.amount == 0` → `world.remove_entity`. When `carry == carry capacity` (or target removed and carry > 0 with no alternative… see retarget) → `to_dropoff`: path to `approach_tile` of the nearest (by `Fx.dist`, ties by id) owned building with `dropoff`, using its footprint.
  - `to_dropoff`: when path empty → `world.stock[owner][carry_res] += carry`, `carry = 0`; if target exists go `to_resource` (re-path), else retarget.
  - **Retarget:** nearest resource entity with the same `res` whose tile is within 10 tiles (10000 milli) of the unit; ties by id. If found → set `target_id`, `to_resource` (or `to_dropoff` first if `carry == capacity`). If none → if `carry > 0` go `to_dropoff` once and then idle; else `order = "idle"`, clear gather fields.
- Removing an entity mid-tick must not break iteration (iterate a pre-sorted id list and re-fetch each entity).

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func _setup() -> Array:   # [world, unit, hub, scrap]
    var w := World.new(GameMap.new(40), 1)
    var hub := w.spawn_building(0, "hub", Vector2i(5, 5))
    var u := w.spawn_unit(0, "scavenger", Vector2i(9, 6))
    var s := w.spawn_resource("scrap_heap", Vector2i(14, 6))
    return [w, u, hub, s]
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_gather_cycle_deposits_to_stock():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.gather(0, [a[1].id], a[3].id)]); _run(w, 1200)
    assert_true(w.stock[0].scrap >= 200 + 10, "deposited at least one load")
    assert_eq(a[3].amount + (w.stock[0].scrap - 200) + a[1].carry, 300)
func test_harvest_rate():
    var a := _setup(); var w: World = a[0]; var u: Entity = a[1]
    w.step([Commands.gather(0, [u.id], a[3].id)])
    while u.gather_state != "harvesting": w.step([])
    _run(w, 80); assert_eq(u.carry, 2)
func test_gather_non_resource_ignored():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.gather(0, [a[1].id], a[2].id)]); assert_eq(a[1].order, "idle")
func test_depleted_node_retargets():
    var a := _setup(); var w: World = a[0]; var s2 := w.spawn_resource("scrap_heap", Vector2i(16, 9))
    a[3].amount = 3; w.step([Commands.gather(0, [a[1].id], a[3].id)]); _run(w, 600)
    assert_eq(w.get_entity(a[3].id), null); assert_eq(a[1].target_id, s2.id); assert_eq(a[1].order, "gather")
func test_depleted_no_alternative_goes_idle():
    var a := _setup(); var w: World = a[0]; a[3].amount = 3
    w.step([Commands.gather(0, [a[1].id], a[3].id)]); _run(w, 800)
    assert_eq(a[1].order, "idle"); assert_eq(w.stock[0].scrap, 203)
func test_move_cancels_gather_keeps_carry():
    var a := _setup(); var w: World = a[0]; var u: Entity = a[1]
    w.step([Commands.gather(0, [u.id], a[3].id)]); _run(w, 300)
    var c := u.carry; w.step([Commands.move(0, [u.id], Vector2i(30, 30))])
    assert_eq(u.order, "move"); assert_eq(u.carry, c)
```

- [ ] **Step 2: Run** `--filter=test_gathering` → FAIL.
- [ ] **Step 3: Implement**; **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `feat(sim): resource gathering and drop-off`

---

### Task 8: Determinism — replay harness

**Files:**
- Create: `sim/replay.gd`, `tests/test_replay.gd`

**Interfaces:**
- Produces `class_name Replay` (static): `static func run(seed: int, schedule: Dictionary, ticks: int) -> int` — `MatchSetup.create(seed)`, then for t in `ticks`: `world.step(schedule.get(t, []))`; returns `world.state_hash()`.
- Produces `static func sample_schedule(world: World) -> Dictionary` — deterministic schedule for tests: tick 0: player 0's scavengers gather the nearest `scrap_heap`, player 1's the nearest `food_crop`; tick 300: player 0 unit 1 moves to map centre; tick 600: player 1's units gather nearest `fuel_well`.

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func test_replay_identical_runs():
    var sched := Replay.sample_schedule(MatchSetup.create(21))
    assert_eq(Replay.run(21, sched, 2400), Replay.run(21, sched, 2400))
func test_replay_diverges_with_different_commands():
    var sched := Replay.sample_schedule(MatchSetup.create(21))
    var other := sched.duplicate(true); other.erase(300)
    assert_ne(Replay.run(21, sched, 2400), Replay.run(21, other, 2400))
func test_economy_progresses_in_replay():
    var w := MatchSetup.create(21); var sched := Replay.sample_schedule(w)
    for t in 2400: w.step(sched.get(t, []))
    assert_true(w.stock[0].scrap > 200); assert_true(w.stock[1].food > 200)
```

- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run all tests** → PASS.
- [ ] **Step 5: Commit** `test(sim): deterministic replay harness`

---

### Task 9: 3D view — fixed-step driver, map, entities, camera, lighting

**Files:**
- Create: `view/sim_driver.gd`, `view/map_view.gd`, `view/entity_view.gd`, `view/rts_camera.gd`, `view/game.gd`, `scenes/game.tscn`, `tools/screenshot.gd`, `tests/test_sim_driver.gd`

**Interfaces:**
- Consumes: `World`, `MatchSetup`, `GameMap`, `Entity`, `Fx`.
- Produces `class_name SimDriver extends RefCounted` (pure, testable): `const MAX_TICKS_PER_FRAME := 5`; `var world: World`; `var pending: Array`; `var accumulator: float`; `func _init(p_world: World)`; `func queue(cmd: Dictionary) -> void`; `func advance(delta: float) -> int` — adds delta, runs up to 5 ticks of `1.0 / World.TICK_RATE` (pending commands go into the first tick run, then cleared), drops excess accumulated time beyond 5 ticks, returns ticks run (compare with a 1e-6 epsilon so `advance(0.1)` yields exactly 2 ticks); `func alpha() -> float` (accumulator / tick length, 0..1). (Floats are allowed here: this is view code.)
- `view/game.gd` (root `Node3D` of `game.tscn`): creates `MatchSetup.create(seed)` (seed from user arg `--seed=N`, default 1), a `SimDriver`, builds `MapView` once, calls `EntityView.sync(world, driver.alpha())` every frame. Exposes `var driver: SimDriver` and `var local_player := 0` for Task 10.
- `MapView.build(map: GameMap)`: ground plane 128×128; `MultiMeshInstance3D` per non-open terrain (WATER: flat plane slightly below ground, RUBBLE: low scattered boxes, RUIN: tall varied-height grey boxes — height from tile hash so it is stable).
- `EntityView.sync(world: World, alpha: float)`: one `MeshInstance3D` per entity id (created/freed as entities appear/disappear). Units: capsule, team colour (player 0 `#3a7bd5`, player 1 `#d5533a`); hub: 3×3×2 box in team colour; resources: food green, scrap rust-brown, fuel black, tech cyan, scaled by remaining amount. Position = `lerp(prev_pos, pos, alpha) / 1000` mapped per Global Constraints.
- `RtsCamera` (`Camera3D` script): pitch 55°, pan with WASD/arrows and screen-edge (20 px), zoom with wheel (height 12–60), clamped to map; starts looking at player 0's hub.
- Scene lighting (`WorldEnvironment` + `DirectionalLight3D`): shadows on, SSAO on, fog on (light haze), glow on, ACES tonemap, warm sun. Exact values are the builder's call; aim for a sun-bleached overgrown-ruins mood.
- `tools/screenshot.gd` (`extends SceneTree`): loads `scenes/game.tscn`, waits 30 frames, saves the viewport to `user arg --out=<path>` as PNG, quits.

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func test_driver_runs_ticks_for_elapsed_time():
    var d := SimDriver.new(MatchSetup.create(1))
    assert_eq(d.advance(0.1), 2); assert_eq(d.world.tick, 2)
func test_driver_caps_ticks_per_frame():
    var d := SimDriver.new(MatchSetup.create(1))
    assert_eq(d.advance(2.0), 5); assert_eq(d.advance(0.0), 0)
func test_driver_delivers_queued_commands_once():
    var w := MatchSetup.create(1); var d := SimDriver.new(w)
    var u: Entity = w.entities.values().filter(func(e): return e.kind == "unit" and e.owner == 0)[0]
    d.queue(Commands.move(0, [u.id], Vector2i(64, 64))); d.advance(0.05)
    assert_eq(u.order, "move"); assert_eq(d.pending.size(), 0)
```

- [ ] **Step 2: Run** `--filter=test_sim_driver` → FAIL.
- [ ] **Step 3: Implement `SimDriver`**; run tests → PASS.
- [ ] **Step 4: Implement map/entity views, camera, game scene, lighting, screenshot tool.**
- [ ] **Step 5: Verify visually**: `xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan -s tools/screenshot.gd -- --out=/tmp/claude-shot.png` (fallback: `--rendering-method gl_compatibility`). Expected: PNG shows terrain with water, ruins, rubble, the blue hub, 3 scavengers, resource nodes, visible shadows. Look at it; fix anything unreadable.
- [ ] **Step 6: Run all tests** → PASS. **Commit** `feat(view): 3D map and entity rendering, RTS camera, sim driver`

---

### Task 10: Selection, orders and resource bar

**Files:**
- Create: `view/input/order_logic.gd`, `view/input/selection_controller.gd`, `view/hud.gd`, `tests/test_order_logic.gd`
- Modify: `scenes/game.tscn`, `view/game.gd`

**Interfaces:**
- Consumes: `SimDriver.queue`, `World`, `Commands`, `Fx`.
- Produces `class_name OrderLogic` (pure, static):
  - `static func units_in_rect(world: World, player: int, rect: Rect2, project: Callable) -> Array` — ids (ascending) of `player`'s units whose projected screen point (`project.call(Vector3) -> Vector2`, given the unit's world position) lies inside `rect`.
  - `static func entity_at(world: World, ground: Vector2, radius_milli: int = 700) -> int` — nearest entity to the ground point (`ground` in tiles as floats → convert to milli-tiles) within radius; buildings match anywhere on their footprint; `-1` if none. Ties by id.
  - `static func order_for_right_click(world: World, player: int, unit_ids: Array, clicked_id: int, tile: Vector2i) -> Dictionary` — empty dict if `unit_ids` empty; `Commands.gather` if clicked entity is a resource; otherwise `Commands.move` to `tile`.
- `SelectionController` (`Control` covering the screen): left-click selects one own unit (via ground raycast to y=0 plane → `entity_at`), left-drag draws a box and selects with `units_in_rect`, shift adds to selection; right-click queues `order_for_right_click`. Selected units get a ring/outline (via `EntityView.set_selected(ids: Array)`).
- `Hud`: top bar label `Food 200 · Scrap 200 · Fuel 100 · Tech 0` for the local player, updated each frame.

- [ ] **Step 1: Write failing tests**

```gdscript
extends TestCase
func _w() -> World:
    var w := World.new(GameMap.new(40), 2)
    w.spawn_unit(0, "scavenger", Vector2i(2, 2)); w.spawn_unit(0, "scavenger", Vector2i(10, 10))
    w.spawn_unit(1, "scavenger", Vector2i(3, 3)); w.spawn_resource("scrap_heap", Vector2i(20, 20))
    w.spawn_building(0, "hub", Vector2i(30, 30))
    return w
func _proj(v: Vector3) -> Vector2: return Vector2(v.x * 10.0, v.z * 10.0)
func test_box_selects_only_own_units_inside():
    assert_eq(OrderLogic.units_in_rect(_w(), 0, Rect2(0, 0, 50, 50), _proj), [1])
func test_entity_at_resource_and_building_footprint():
    var w := _w()
    assert_eq(OrderLogic.entity_at(w, Vector2(20.5, 20.5)), 4)
    assert_eq(OrderLogic.entity_at(w, Vector2(32.2, 30.1)), 5)
    assert_eq(OrderLogic.entity_at(w, Vector2(15.5, 35.5)), -1)
func test_right_click_resource_is_gather():
    var c := OrderLogic.order_for_right_click(_w(), 0, [1], 4, Vector2i(20, 20))
    assert_eq(c.type, "gather"); assert_eq(c.target, 4)
func test_right_click_ground_is_move():
    var c := OrderLogic.order_for_right_click(_w(), 0, [1], -1, Vector2i(7, 8))
    assert_eq(c.type, "move"); assert_eq(c.tile, Vector2i(7, 8))
func test_right_click_without_selection_does_nothing():
    assert_eq(OrderLogic.order_for_right_click(_w(), 0, [], -1, Vector2i(7, 8)), {})
```

- [ ] **Step 2: Run** `--filter=test_order_logic` → FAIL.
- [ ] **Step 3: Implement `OrderLogic`**; run → PASS.
- [ ] **Step 4: Implement SelectionController, selection rings, HUD; wire into `game.tscn`.**
- [ ] **Step 5: Verify end to end** with a scripted screenshot variant: `tools/screenshot.gd -- --out=/tmp/claude-shot2.png --demo-gather` where `--demo-gather` makes `game.gd` queue a gather order for player 0's scavengers at start and advance ~40 s of sim before capture. Expected: scavengers at a resource or walking back, HUD numbers above starting values.
- [ ] **Step 6: Run all tests** → PASS. **Commit** `feat(view): unit selection, right-click orders, resource HUD`

---

## Plan-1 done means
- All tests pass headless.
- `godot --path .` opens a 3D map; you can box-select Scavengers, right-click ground to move, right-click resources to gather, and watch the HUD rise.
- Replay determinism test passes.
