# Reclamation — Plan 6: Voxel Graphics — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the placeholder primitives with code-authored voxel art and add terrain detail, animated water, unit animation, combat/building effects and a lighting pass — view only.

**Architecture:** A voxel toolkit (`view/voxel/`: palette, grid, greedy mesher with baked AO) feeds a model registry keyed by entity type that `EntityView` uses instead of `PlaceholderMeshes`. Animation and effects are derived in the view from frame-to-frame World diffs by pure, unit-tested logic classes (`UnitAnimator`, `FxLogic`) with thin pooled presenters. Every new material goes through the existing fogged shader includes so fog of war stays the single source of truth.

**Tech Stack:** Godot 4.7.2, GDScript, in-repo headless test runner (`godot --headless --path . -s tests/run_tests.gd [-- --filter=<substr>]`), screenshots via `xvfb-run godot --path . -s tools/screenshot.gd -- --out=<png> [--demo-…] [--cam-height=H]`.

**Spec:** `docs/superpowers/specs/2026-12-05-voxel-graphics-design.md` (parent: `2026-12-02-post-collapse-rts-design.md`).

## Global Constraints

- **No edits under `sim/`.** Golden replay hashes in `tests/test_replay.gd` must pass unchanged. View code only reads the World.
- Test runner rules: no engine errors/warnings during a test, clean exit, no "leaked"/"still in use" lines.
- Vertex-colour convention: alpha 1 = team part (rgb = shade multiplier of team colour), alpha 0 = fixed colour. All world materials use `FogView.lit_material(...)` or include `res://shaders/fogged.gdshaderinc`.
- Model space: base at y = 0, centred on the entity, facing −Z; `VOXEL := 1.0 / 16.0` metres (16 voxels per tile); building models fit inside `footprint × footprint` tiles.
- Readability first: team colour (alpha-1 voxels) covers ≥ 25% of each unit's and each player building's visible voxel faces (tested).
- Nothing the local player can't see is drawn: effects, corpses, projectiles are gated by `ViewRules.entity_visible_to` or the fog value at their position.
- Performance: meshes cached per type, materials per team/type, props via MultiMesh, effects pooled with hard caps (stated per task). Target 60 fps with ~200 units.
- Headless: use `CPUParticles3D` or MultiMesh-driven effects (no `GPUParticles3D`) so the dummy renderer never warns.
- Branch `feat/plan6-graphics`. Each task ends with all tests passing and a commit; visual tasks also save a screenshot to `docs/screenshots/plan6-<name>.png` and the implementer looks at it before committing.

## Review Focus

1. A unit or building that dies inside fog, or whose death happens while the camera can't see it, produces no corpse/debris/projectile visible to the player (Task 6/7 tests `test_no_fx_in_fog`, `test_corpse_only_when_visible`).
2. A unit that teleports (Rail Link moves it many tiles in one tick) doesn't kick up a trail of dust or play a long walk cycle, and projectiles in flight toward it end at the target's last visible position instead of crossing the map (Task 6 `test_teleport_not_walking`, Task 7 `test_projectile_retargets_to_last_seen`).
3. Building placed on, or destroyed over, grass with props: props under the footprint hide while it stands and return afterwards (Task 4 `test_props_hidden_under_building`).
4. Resource depletion (entity removed with `kind == "resource"`) and construction cancel produce no death/destruction effect (Task 7 `test_resource_removal_no_fx`).
5. A type missing a model (future content) still renders via a visible fallback cube instead of crashing (Task 2 `test_unknown_type_fallback`).

---

### Task 1: Voxel toolkit (palette, grid, mesher)

**Files:**
- Create: `view/voxel/palette.gd`, `view/voxel/voxel_grid.gd`, `view/voxel/voxel_mesher.gd`
- Test: `tests/test_voxel_mesher.gd`

**Interfaces:**
- Produces:
  - `class_name Palette` — `const` Colors (alpha 0): `CONCRETE, CONCRETE_DARK, ASPHALT, RUST, RUST_DARK, COPPER, WOOD, WOOD_DARK, CANVAS, SOIL, CROP, LEAF, LEAF_DARK, BONE, HIDE, METAL, METAL_DARK, GLASS, EMBER, SKIN, STONE, GOLD, WATER`; `static func team(shade: float = 1.0) -> Color` (rgb = shade, a = 1).
  - `class_name VoxelGrid extends RefCounted` — `func _init(sx: int, sy: int, sz: int)`; `size: Vector3i`; `func set_v(p: Vector3i, c: Color)`; `func get_v(p: Vector3i) -> Variant` (Color or null); `func fill(from: Vector3i, to: Vector3i, c: Color)` (inclusive box); `func clear(from: Vector3i, to: Vector3i)`; `func line(a: Vector3i, b: Vector3i, c: Color)`; `func mirror_x()` (copies the x < sx/2 half onto the other half); `func count() -> int`; `func origin` — `Vector3` offset applied when meshing, default centres x/z with base at y 0.
  - `class_name VoxelMesher` — `static func mesh(g: VoxelGrid, voxel: float = VOXEL) -> ArrayMesh`; `const VOXEL := 1.0 / 16.0`; `static func face_count(g: VoxelGrid) -> int` (visible faces before merging, for tests); `static func team_face_ratio(g: VoxelGrid) -> float`.

- [ ] **Step 1: Write failing tests** in `tests/test_voxel_mesher.gd`:
  - `test_single_voxel_six_faces`: 1 voxel → `face_count == 6`; mesh AABB size ≈ `Vector3(VOXEL, VOXEL, VOXEL)`, AABB position.y == 0.
  - `test_adjacent_cull`: 2 adjacent voxels → `face_count == 10`.
  - `test_greedy_merge`: a 4×1×4 slab of one colour → mesh has exactly 6 quads (24 vertices or 12 triangles: assert index count == 36).
  - `test_no_merge_across_colours`: 2×1×1 with two colours → top face not merged (index count > 36).
  - `test_team_alpha_preserved`: voxel coloured `Palette.team(0.7)` → every vertex colour has a == 1.0; `Palette.RUST` voxel → a == 0.0.
  - `test_ao_darkens_inner_corner`: an L of 3 voxels (floor + wall): the floor vertex in the inner corner is darker than the floor's outer vertex (compare rgb sums from the mesh arrays).
  - `test_origin_centres`: 16×8×16 grid → AABB x/z centred on 0 (±1e-4), base y 0.
  - `test_team_ratio`: half team / half fixed cube faces → ratio within 0.4..0.6.
- [ ] **Step 2:** Run `godot --headless --path . -s tests/run_tests.gd -- --filter=voxel_mesher` → FAIL (class not found).
- [ ] **Step 3: Implement.** Grid stored as a flat `Array` (null = empty) of size sx·sy·sz. Mesher: for each of the 6 directions, per slice build a 2D mask of (colour, 4 AO values) for faces whose neighbour is empty; greedy-merge rectangles only when colour **and** all four AO values are equal; emit quads with normals. AO per vertex = classic 0–3 from the two side + corner neighbours, mapped to brightness `[0.55, 0.72, 0.87, 1.0]`; face shade by normal: top 1.0, sides ±X 0.86, ±Z 0.92, bottom 0.6. Multiply rgb only (keep alpha). Flip the quad diagonal when `ao0 + ao2 < ao1 + ao3` to avoid AO artefacts.
- [ ] **Step 4:** Run the filter → PASS; run full suite → PASS.
- [ ] **Step 5: Commit** `feat(view): voxel grid, palette and greedy mesher with baked AO`

### Task 2: Unit models, registry, EntityView switch

**Files:**
- Create: `view/voxel/voxel_models.gd`, `view/voxel/models/unit_models.gd`
- Modify: `view/entity_view.gd` (`_mesh`, `top_height`), `view/health_bars.gd` if it reads `PlaceholderMeshes.HEIGHTS`
- Test: `tests/test_voxel_models.gd`

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `class_name VoxelModels` — `static func grid(type: String) -> VoxelGrid` (null if unknown); `static func mesh(type: String) -> Mesh` (builds a fresh mesh, null if unknown; callers cache — `EntityView._meshes` already does; no `static var`); `static func height(type: String) -> float` (AABB top in metres, `EntityView.UNIT_BAR_TOP` if unknown); `static func has_model(type: String) -> bool`.
  - `class_name UnitModels` — `static func build(type: String) -> VoxelGrid` for: `scavenger, militia, crossbow, warden, sentinel, bone_rider, war_rig`.
  - Later tasks register more builders by adding a `match` arm in `VoxelModels.grid` that calls `BuildingModels.build` / `NatureModels.build`.

- [ ] **Step 1: Write failing tests** `tests/test_voxel_models.gd`:
  - `test_all_units_have_models`: for every key in `Defs.UNITS`, `VoxelModels.has_model(k)`.
  - `test_unit_sizes`: each unit grid fits 16×24×24 voxels (x,y,z) except `bone_rider`/`war_rig` (≤ 20×28×28); height in 0.6..1.8 m.
  - `test_units_team_coloured`: `VoxelMesher.team_face_ratio(grid) >= 0.25` for player units (`scavenger, militia, crossbow, bone_rider, war_rig`) and ≥ 0.15 for guards (`warden, sentinel`, whose team colour is the neutral gold).
  - `test_faces_minus_z`: each unit's "front marker" — the voxel with the smallest z among non-empty voxels lies in the front half (z < size.z/2 in grid space, which maps to −Z).
  - `test_unknown_type_fallback`: `EntityView` `_mesh("nonexistent")` returns a non-null mesh (instantiate `EntityView`, call, then `free()`).
- [ ] **Step 2:** Run filter `voxel_models` → FAIL.
- [ ] **Step 3: Implement models.** Design guidance (silhouettes must differ at 26 m camera height):
  - scavenger ≈ 10 tall: team tunic, skin head, rust backpack with a pipe sticking up, team cap.
  - militia ≈ 12: team body, dark-team helmet, big rectangular team shield on left, metal club/blade right.
  - crossbow ≈ 11: team hooded cloak, wood crossbow held forward (long along −Z), quiver on back.
  - warden ≈ 13: stone armour body, gold (team) helmet with crest, tall tower shield, spear.
  - sentinel ≈ 12: stone body, gold hood + cape, long gold bow.
  - bone_rider ≈ 22 long: hide beast with bone skull head and curved horns, team saddle cloth, team rider, bone lance.
  - war_rig ≈ 18 long: dark tracks with metal wheels, team hull, cab with dark slit, angled metal ram blade at front, exhaust stack.
- [ ] **Step 4: Switch EntityView.** `_mesh(key)` tries `VoxelModels.mesh(key)` first, then `PlaceholderMeshes.build`, then the fallback cube. `top_height` uses `VoxelModels.height` when `has_model`, else `PlaceholderMeshes.HEIGHTS`.
- [ ] **Step 5:** Full suite PASS. Screenshot `--demo-battle --cam-height=16` → `docs/screenshots/plan6-units.png`; look at it; fix anything unreadable.
- [ ] **Step 6: Commit** `feat(view): voxel unit models`

### Task 3: Building, enclave and resource models; construction reveal

**Files:**
- Create: `view/voxel/models/building_models.gd`, `view/voxel/models/nature_models.gd`, `shaders/fogged_reveal.gdshader`
- Modify: `view/voxel/voxel_models.gd`, `view/entity_view.gd` (`_update_building`, `_team_material`, site frame), `view/fog_view.gd` (`lit_material` gets a `reveal` variant), `shaders/fogged_lit.gdshaderinc` (`#ifdef FOG_REVEAL` block)
- Test: `tests/test_voxel_models.gd` (extend)

**Interfaces:**
- Consumes: Tasks 1–2.
- Produces:
  - `class_name BuildingModels` — `static func build(type: String) -> VoxelGrid` for all `Defs.BUILDINGS` keys (`hub, shelter, farm, scrapyard, fuel_depot, barracks, watchtower, wall, workshop, rail_clan, signal_keepers, dam_wardens, bone_riders, foundry_children`) and `"site"` (scaffold frame, 1×1 tile, scaled by footprint as today).
  - `class_name NatureModels` — `static func build(type: String) -> VoxelGrid` for `Defs.RESOURCE_NODES` keys (`food_crop, scrap_heap, fuel_well, tech_cache`) and prop/ruin pieces used by Task 4: `grass_tuft, flowers, pebbles, debris, reeds, ruin_wall_a, ruin_wall_b, ruin_slab, ruin_pillar` (each ≤ 1 tile).
  - `FogView.lit_material(params, scaffold := false, reveal := false)`; reveal material uniform `reveal_height: float` (metres, model space) set **per instance** via `instance uniform` so buildings of one team share a material.

- [ ] **Step 1: Write failing tests:**
  - `test_all_buildings_have_models` (every `Defs.BUILDINGS` key + `"site"`), `test_all_resources_have_models`.
  - `test_buildings_fit_footprint`: grid x and z ≤ `footprint * 16`; height ≤ 4.5 m; watchtower is the tallest player building.
  - `test_player_buildings_team_coloured`: ratio ≥ 0.25 for player buildings except `wall` and `farm` (≥ 0.10); enclaves ≥ 0.15.
  - `test_reveal_height_progress`: new pure helper `EntityView.reveal_height(e: Entity) -> float` = `scaffold_scale(e) * VoxelModels.height(e.type)` for incomplete buildings and a large value (≥ 100) for complete ones.
- [ ] **Step 2:** Run filter → FAIL.
- [ ] **Step 3: Implement models.** Each enclave must be identifiable by silhouette: rail_clan (locomotive + rails + platform), signal_keepers (tall lattice radio mast with dish), dam_wardens (concrete dam wall with water channel and wheel), bone_riders (hide tents, bone arch), foundry_children (furnace with tall chimney, glowing ember voxels). Player buildings: hub (fortified concrete keep, team banners, antenna), shelter (corrugated-roof hut), farm (soil rows + crops + fence posts in team colour), scrapyard (shed + rust heap + crane arm), fuel_depot (team tank + pipes), barracks (long team hall, sandbags, flag), watchtower (wood/metal stilts, team platform roof), wall (concrete block with rebar, tiles visually with neighbours), workshop (sheds with workbench, chimney). Resources: crop rows, scrap pile, pump-jack well, glowing tech crate (emissive cyan voxels — keep `_resource_material` emission).
- [ ] **Step 4: Construction reveal.** Incomplete buildings render the full-scale model with the reveal material: fragments above `reveal_height` are discarded; a 1-voxel band just below the line is tinted light team colour; the site frame stays visible (no longer counter-scaled since the mesh is no longer y-scaled). Remove the y-scaling in `_update_building`.
- [ ] **Step 5:** Full suite PASS. Screenshots: `--demo-fog --cam-height=18` → `plan6-buildings.png`, `--demo-enclave --cam-height=18` → `plan6-enclaves.png`. Look; fix readability.
- [ ] **Step 6: Commit** `feat(view): voxel buildings, enclaves, resources; construction reveal`

### Task 4: Terrain detail, props, ruins, uncharted fog

**Files:**
- Modify: `view/map_view.gd`, `shaders/fogged.gdshaderinc` (unexplored colour), `view/game.gd` (notify MapView of building footprints)
- Create: `view/terrain_logic.gd` (pure)
- Test: `tests/test_terrain.gd`

**Interfaces:**
- Consumes: `NatureModels` props/ruins (Task 3), `MapView.tile_hash`.
- Produces:
  - `class_name TerrainLogic` — `static func ground_color(map: GameMap, sub: Vector2i) -> Color` (sub = quarter-tile coords, 4 per tile); `static func props_for_tile(map: GameMap, t: Vector2i) -> Array` of `{type: String, offset: Vector3, rot: float, scale: float}` (deterministic, empty for WATER and non-grass/rubble tiles; RUIN tiles get one ruin piece; rubble tiles get debris/pebbles; grass ~35% of tiles get 1–3 tufts/flowers; reeds on grass tiles adjacent to water).
  - `MapView.set_footprint_occupied(tile: Vector2i, footprint: int, occupied: bool)` — hides/restores prop instances on those tiles (instance transform scaled to zero / restored).

- [ ] **Step 1: Write failing tests** `tests/test_terrain.gd`:
  - `test_props_deterministic`: same map + tile → identical arrays across two calls and two `GameMap` instances from the same seed.
  - `test_no_props_on_water`; `test_ruin_tile_gets_ruin_piece`; `test_reeds_only_near_water`.
  - `test_ground_color_varies`: across a 16×16 grass region at least 3 distinct colours; all within the grass/dirt hue band (g channel ≥ r·0.8 for grass sub-tiles).
  - `test_props_hidden_under_building`: build a `MapView` on a small map, record visible prop count on tile T, `set_footprint_occupied(T, 2, true)` → 0 visible on those tiles; `false` → restored count. Free nodes after.
- [ ] **Step 2:** Run filter `terrain` → FAIL.
- [ ] **Step 3: Implement.** Ground mesh: one quad per quarter-tile with `TerrainLogic.ground_color` (flat y = 0; at 128² map that's 262k quads — build as vertex-coloured mesh in 16×16-tile chunks so frustum culling works). Water tiles: ground drops to y = −0.25 with stepped voxel-height bank faces (2 steps of 1/16 m… use 0.125 m steps) on edges facing land. Props/ruins: one MultiMesh per prop type using its voxel mesh. Outskirts: replace the flat plane with a ring of darker wasteland ground at y = 0 dropping to a cliff 1 m below at 4 tiles beyond the edge. `game.gd` calls `set_footprint_occupied` when a building entity first appears/disappears (track ids in a Dictionary).
- [ ] **Step 4: Uncharted fog.** In `fogged.gdshaderinc`, unexplored is no longer `albedo × 0.08`: blend toward `vec3(0.06, 0.07, 0.09)` plus ±0.015 value noise from world xz (cheap hash), keeping explored/visible maths unchanged. Haze still dims with fog.
- [ ] **Step 5:** Full suite PASS. Screenshot default start `--cam-height=22` → `plan6-terrain.png`. Look; check props never float, ruins sit on ground, banks have no gaps.
- [ ] **Step 6: Commit** `feat(view): voxel terrain detail, props, ruins and uncharted fog`

### Task 5: Animated water

**Files:**
- Create: `shaders/water.gdshader`
- Modify: `view/map_view.gd` (`_build_water`)
- Test: `tests/test_terrain.gd` (extend)

**Interfaces:**
- Consumes: `fogged.gdshaderinc`; water tile list.
- Produces: `MapView.water` stays a node named `Water` (tests/other code may reference it); a single merged mesh of all water tiles with per-vertex `shore` distance in vertex colour R (0 at a land edge, 1 at ≥ 2 tiles from land).

- [ ] **Step 1: Failing tests:** `test_water_shore_values`: for a map with a 5×5 lake, vertex colours at the lake rim have R ≤ 0.05 and the centre vertex R ≥ 0.95. `test_water_material_is_shader`: `water.material_override` (or surface material) is a `ShaderMaterial` whose shader path ends with `water.gdshader`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3: Implement.** Water surface at y = −0.1. Shader: `#include fogged.gdshaderinc`; vertex: two summed sine waves (amplitude 0.02 m, `TIME`-based); fragment: colour = mix(shallow `#4fa7b5`, deep `#1d5a73`, shore R), foam band where R < 0.15 animated by a moving stripe, fresnel brightening, `ROUGHNESS 0.15`; fog applied with `fog_apply` and `FOG = fog_haze(...)`; render_mode `blend_mix, depth_draw_opaque, cull_back`. No screen/depth textures (headless-safe).
- [ ] **Step 4:** Full suite PASS. Screenshot of a lake area (`--seed=1` and find a water tile near start; add `--focus=X,Y` support to `tools/screenshot.gd` if needed) → `plan6-water.png`. Look.
- [ ] **Step 5: Commit** `feat(view): animated water with shore foam`

### Task 6: Unit animation and corpses

**Files:**
- Create: `view/anim/unit_animator.gd` (pure), `view/anim/corpse_view.gd`
- Modify: `view/entity_view.gd` (apply pose; spawn corpse when a unit id disappears), `view/game.gd` (pass real time)
- Test: `tests/test_unit_animator.gd`

**Interfaces:**
- Produces:
  - `class_name UnitAnimator` — `static func pose(state: Dictionary, t: float) -> Dictionary` returning `{offset: Vector3, tilt: float, lunge: float}`; `state` keys: `moving: bool, speed: float (tiles/s), attacking: bool, attack_phase: float (0..1 from cooldown/max cooldown), gathering: bool, seed: int`.
  - `static func is_moving(prev: Vector2i, cur: Vector2i) -> bool` — true if 0 < distance ≤ 300 milli per sim tick (a larger jump is a teleport, not walking).
  - `class_name CorpseView extends Node3D` — `func spawn(mesh: Mesh, material: Material, xform: Transform3D)`; corpses topple 90° over 0.4 s, sink/fade over the next 1.6 s, then free; max 60 live corpses (oldest removed).

- [ ] **Step 1: Failing tests:**
  - `test_idle_no_bob`: idle state → offset == Vector3.ZERO, tilt == 0 for any t.
  - `test_walk_bob_periodic`: moving → offset.y in [0, 0.06]; pose(t) == pose(t + period) where period = `0.5 / max(speed, 0.5)`.
  - `test_attack_lunge`: attacking with attack_phase 0.0 (just fired) → lunge > 0; phase 0.5 → lunge == 0.
  - `test_seed_desyncs`: two moving units with different seeds have different offsets at the same t.
  - `test_teleport_not_walking`: `is_moving(Vector2i(0,0), Vector2i(5000,0)) == false`; `(0,0)->(60,0)` true; same pos false.
  - `test_corpse_only_when_visible`: EntityView with a stub World — a visible unit removed → one corpse child; a unit hidden by fog at removal → none. Corpse count caps at 60.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3: Implement** and wire: `EntityView._update` applies offset/tilt/lunge (lunge moves along the facing, max 0.12 m); `attack_phase` from `e.cooldown / Stats-free unit_def cooldown`; gather swing = small periodic tilt while `gather_state == "harvesting"`. Corpse uses the unit's current mesh/material, darkened via a `corpse` material param (`albedo_color` 0.6).
- [ ] **Step 4:** Full suite PASS. Screenshot `--demo-battle --cam-height=16` → `plan6-anim.png` (should show corpses).
- [ ] **Step 5: Commit** `feat(view): unit walk/attack/gather animation and corpses`

### Task 7: Combat and building effects

**Files:**
- Create: `view/fx/fx_logic.gd` (pure), `view/fx/fx_view.gd`
- Modify: `view/game.gd` (create FxView, feed frames), `scenes/game.tscn` if a node is needed
- Test: `tests/test_fx_logic.gd`

**Interfaces:**
- Consumes: `ViewRules.entity_visible_to`, `Defs`.
- Produces:
  - `class_name FxLogic extends RefCounted` — `func diff(world: World, player: int) -> Array` called once per new sim tick; keeps the previous snapshot `{id: {kind, type, owner, pos, hp, cooldown, target_id, complete, visible}}` internally; returns events `{type, ...}`:
    - `"shot"` `{from: Vector2, to_id: int, to: Vector2, ranged: bool}` — attacker's cooldown increased since last snapshot and it has a live target; `ranged` = attack range > 2000 or attacker is a building.
    - `"hit"` `{at: Vector2}` — hp decreased.
    - `"died"` `{id, at: Vector2}` — unit id vanished.
    - `"destroyed"` `{at: Vector2, footprint: int}` — building id vanished.
    - `"completed"` `{at: Vector2, footprint: int}` — building `complete` false→true.
    - `"dust"` `{at: Vector2}` — unit moved (per `UnitAnimator.is_moving`) — at most once per unit every 4 ticks.
    - Emits an event only if the relevant entity was visible to `player` in the previous or current snapshot (for `shot`: attacker **or** target visible). Resource removals emit nothing.
  - `func damaged_buildings(world, player) -> Array` (ids with hp < 50% max, visible) and `func working_buildings(world, player) -> Array` (visible, complete, queue non-empty, or a complete `foundry_children`/`workshop`).
  - `class_name FxView extends Node3D` — `func play(events: Array, world: World)`, `func set_smoke(damaged: Array, working: Array, world: World)`. Caps: 64 projectiles, 48 spark bursts, 96 dust puffs, 24 debris bursts, 32 smoke emitters. Projectiles: bolts fly in a shallow arc at 18 m/s toward the target's current position while visible, else its last visible position; melee shots make no projectile. Sparks: small orange/yellow `CPUParticles3D` one-shot. Dust: tan puff. Completion: light puff ring sized by footprint. Destruction: voxel cube debris burst + lingering smoke 3 s. Smoke: grey `CPUParticles3D` column from building top (damaged: dark, working: light, from chimney height).
  - Capture shimmer: enclaves with `capture_player >= 0` get a pulsing ring in the capturer's team colour (reuse the selection ring mesh).

- [ ] **Step 1: Failing tests** (synthetic Worlds built with `World.new(GameMap.new(40), 2)`, `spawn_unit`, `step`):
  - `test_shot_event_from_cooldown`: crossbow vs enemy militia in range, step until cooldown resets → exactly one `shot` with `ranged == true` that tick.
  - `test_melee_shot_not_ranged`.
  - `test_hit_and_died`: kill a unit → `hit` events then `died` at its last position.
  - `test_destroyed_and_completed`: building hp set to 0 via combat (or `remove_entity`) → `destroyed`; incomplete building finished by construction → `completed`.
  - `test_no_fx_in_fog`: same fight placed outside player 0's vision → no events for player 0 (but events for player 1 who owns the units).
  - `test_resource_removal_no_fx`: `remove_entity` on a resource → no events.
  - `test_dust_throttled`: a moving unit emits ≤ 1 dust per 4 ticks; a teleported unit (pos set +10 tiles) emits none.
  - `test_damaged_and_working`: building at 40% hp → in `damaged_buildings`; barracks with a queue → in `working_buildings`; enemy building in fog → neither.
  - `test_projectile_retargets_to_last_seen`: FxView projectile toward a target that becomes invisible ends at the last visible position (test via FxView API `projectile_goal(i) -> Vector3`).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3: Implement** both classes; `game.gd` calls `fx_logic.diff` when `world.tick` advanced (once per tick even if several ticks ran in one frame — loop per tick in `SimDriver` if it exposes per-tick hooks; otherwise diff once per frame and accept merged events) and `fx_view.play(...)`; smoke refreshed at ≤ 4 Hz. All effect materials include fog (CPUParticles use a ShaderMaterial built on `fogged.gdshaderinc`, unshaded).
- [ ] **Step 4:** Full suite PASS. Screenshot `--demo-battle --cam-height=16` → `plan6-fx.png`; a damaged-base shot via `--demo-fog` → `plan6-smoke.png`. Look.
- [ ] **Step 5: Commit** `feat(view): projectiles, hits, dust, smoke and building effects`

### Task 8: Lighting pass, cleanup, docs

**Files:**
- Modify: `scenes/game.tscn` (environment, sun, sky), `view/rts_camera.gd` (default height), `view/entity_view.gd` (selection ring look), `README.md`
- Delete: `view/placeholder_meshes.gd` (+ `.uid`) once nothing references it; move `site_frame` / fallback into voxel code
- Test: `tests/test_voxel_models.gd` (`test_no_placeholder_refs`)

- [ ] **Step 1: Failing test** `test_no_placeholder_refs`: scan `res://view` `.gd` files — none contains `PlaceholderMeshes`.
- [ ] **Step 2: Lighting.** Sun: elevation ~38°, azimuth from south-west, colour `#ffe2b8`, energy ~1.25, shadows on with `directional_shadow_max_distance` ~80, bias tuned so 1/16 m voxels self-shadow without acne; sky gradient warm horizon `#d9c3a0` → top `#7fa6c9`; ambient from sky 0.6; SSAO keep (radius 1.0, intensity 1.6); glow subtle; `adjustment_enabled` with saturation ~1.1, contrast ~1.05; tonemap ACES/AgX as currently set (keep `tonemap_mode`). Default camera height 22 (from 26). Selection ring: thin bright ring with a soft inner fill, team-agnostic green kept.
- [ ] **Step 3: Remove placeholders**; make `test_no_placeholder_refs` pass; full suite PASS.
- [ ] **Step 4: Screenshots** (look at each): `plan6-base.png` (default start), re-shoot `plan6-units.png`, `plan6-enclaves.png`, `plan6-fx.png`, `plan6-terrain.png`. Check fps in a windowed run is not required (no GPU), but count draw calls via `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)` printed by the screenshot tool for `--demo-battle`; must be < 1500.
- [ ] **Step 5: README:** "Graphics" section (voxel models in code, where to edit/add models, palette) and refreshed screenshots.
- [ ] **Step 6: Commit** `feat(view): lighting pass, remove placeholders, docs`

## Plan-6 done means

All tests pass with a clean exit, sim goldens unchanged, and the game shows voxel units/buildings/enclaves on textured terrain with animated water, animated units, combat effects and a warm lighting pass — with nothing leaking through the fog.
