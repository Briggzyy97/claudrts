# Reclamation — Plan 3: Research & Upgrades — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Players research upgrades at the Hub (economy) and a new Workshop building (military/defence); completed research changes unit and building stats through one modifier layer that enclave traits (Plan 4) will reuse.

**Architecture:** A pure `Stats` layer answers every stat query as `base (Defs) + Σ add, then × (100 + Σ pct) / 100` over the owner's completed research effects; every sim system reads stats through it instead of `Defs` directly. Research items share a building's production queue with units (queue entries are unit types or research ids), are paid on queueing, refunded on cancel, and on completion are recorded per player in `World.researched` (hashed).

**Tech Stack:** Godot 4.7.2, GDScript, in-repo test runner.

**Spec:** `docs/superpowers/specs/2026-12-02-post-collapse-rts-design.md` (Workshop = research building; enclave traits are "researched" — Plan 4 adds them as research entries using the same effect format).

**Roadmap (revised with the user, 2026-12-05):** Plan 3 research & upgrades (this) → Plan 4 enclaves → Plan 5 quality-of-life (attack-move, minimap, idle-worker keys) → later: eras + AI, voxel art, export.

## Global Constraints

- Everything in `docs/superpowers/plans/2026-12-02-plan2-buildings-combat.md` → Global Constraints still binds (20 Hz integer sim, no floats / engine APIs / `static var` in `sim/`, ascending ids, commands only through `World.step`, untrusted-command handling, golden hashes re-pinned only deliberately, pristine test output, clean exit).
- Branch `feat/plan3-research`.
- Integer stat math only: `value = (base + add_sum) * (100 + pct_sum) / 100` (truncating). Stats never go below: speed 1, cooldown 1, gather_ticks 1, armor 0, range 0.

## Content values (pin exactly)

```gdscript
# Defs additions
const UNIT_TAGS := {"scavenger": ["worker"], "militia": ["military", "infantry"], "crossbow": ["military", "ranged"]}
const BUILDING_TAGS := {"wall": ["defense"], "watchtower": ["defense"]}
# BUILDINGS: add "workshop"; add "researches" to hub
"workshop": {"hp": 800, "size": 2, "armor": 0, "cost": {"scrap": 150}, "build_ticks": 600, "sight": 4,
             "researches": ["honed_edges", "scrap_plating", "heavy_plating", "tension_strings", "fortified_walls", "signal_lenses"]},
# hub gains: "researches": ["salvage_tools", "pack_frames", "irrigation_ditches"]
# effect: {"scope": "unit"|"building", "match": <type or tag>, "stat": <key>, "add": int (default 0), "pct": int (default 0)}
const RESEARCH := {
  "salvage_tools":      {"name": "Salvage Tools",      "cost": {"food": 100, "scrap": 50},  "ticks": 600, "requires": [],
                         "effects": [{"scope": "unit", "match": "worker", "stat": "gather_ticks", "pct": -25}]},
  "pack_frames":        {"name": "Pack Frames",        "cost": {"food": 75, "scrap": 75},   "ticks": 500, "requires": [],
                         "effects": [{"scope": "unit", "match": "worker", "stat": "carry", "add": 5}]},
  "irrigation_ditches": {"name": "Irrigation Ditches", "cost": {"scrap": 100, "fuel": 25},  "ticks": 600, "requires": [],
                         "effects": [{"scope": "building", "match": "farm", "stat": "food", "add": 100}]},
  "honed_edges":        {"name": "Honed Edges",        "cost": {"scrap": 100, "fuel": 50},  "ticks": 700, "requires": [],
                         "effects": [{"scope": "unit", "match": "infantry", "stat": "attack", "add": 1}]},
  "scrap_plating":      {"name": "Scrap Plating",      "cost": {"scrap": 150, "fuel": 50},  "ticks": 800, "requires": [],
                         "effects": [{"scope": "unit", "match": "military", "stat": "armor", "add": 1}]},
  "heavy_plating":      {"name": "Heavy Plating",      "cost": {"scrap": 250, "fuel": 100, "tech": 25}, "ticks": 1000, "requires": ["scrap_plating"],
                         "effects": [{"scope": "unit", "match": "military", "stat": "armor", "add": 1}]},
  "tension_strings":    {"name": "Tension Strings",    "cost": {"scrap": 100, "fuel": 75},  "ticks": 700, "requires": [],
                         "effects": [{"scope": "unit", "match": "ranged", "stat": "range", "add": 1000},
                                     {"scope": "unit", "match": "ranged", "stat": "attack", "add": 1}]},
  "fortified_walls":    {"name": "Fortified Walls",    "cost": {"scrap": 150},              "ticks": 600, "requires": [],
                         "effects": [{"scope": "building", "match": "defense", "stat": "armor", "add": 2}]},
  "signal_lenses":      {"name": "Signal Lenses",      "cost": {"scrap": 75, "fuel": 50},   "ticks": 500, "requires": [],
                         "effects": [{"scope": "building", "match": "watchtower", "stat": "range", "add": 2000},
                                     {"scope": "building", "match": "watchtower", "stat": "sight", "add": 2}]},
}
```
A `match` hits an entity when it equals its type or is one of its tags.

## Rules

- **Research command** `{"type": "research", "player", "building", "research"}` (`Commands.research(player, building_id, research_id)`): valid iff own complete building whose def `researches` contains the id, the id is not already researched by the player, not queued in any of the player's buildings, all `requires` are researched (completed), queue < `QUEUE_MAX`, and affordable (pay on queueing).
- **Production:** a research head needs no population; `train_timer` counts to `ticks`; on completion `world.researched[owner][id] = true`, head popped, timer reset. `cancel` (existing command) pops the last item — unit or research — with full refund. A destroyed building's queued research is lost without refund and may be queued again elsewhere.
- **Effects apply immediately** to all current and future entities of the owner through `Stats`; farms completed after Irrigation get the bonus at completion (existing farms are not topped up).
- **Hash:** `state_hash` includes each player's researched ids (sorted).

## Review Focus

1. Queuing the same research twice (same or another building), or a tier-2 item before its prerequisite completes → rejected, nothing charged. (Task 2 `test_research_rejections_charge_nothing`)
2. Cancel / building destroyed mid-research → full refund on cancel, nothing on destruction, and the research can be queued again. (Task 2 `test_cancel_refunds_and_destroyed_loses`)
3. A queue mixing units and research → each item processed in order; research never blocked by pop cap. (Task 2 `test_mixed_queue_order_and_pop`)
4. Stats never drop below their floors (e.g. stacked negative pct on gather_ticks). (Task 1 `test_stat_floors`)
5. Research completing mid-fight changes damage/range on the very next attack. (Task 3 `test_effect_applies_next_attack`)

---

### Task 1: Stats modifier layer (no behaviour change)

**Files:** Create `sim/stats.gd`, `tests/test_stats.gd`. Modify `sim/defs.gd` (tags only), `sim/world.gd` (`researched` storage + hash), every sim read of a combat/move/gather/vision stat: `sim/systems/{movement,combat,gathering,visibility,construction}.gd`.

**Interfaces:**
- `World.researched: Array` — one Dictionary per player (`id -> true`); `World.has_research(player, id) -> bool`; hashed.
- `class_name Stats` (static): `unit(world, owner: int, type: String, key: String, default := 0) -> int`; `building(world, owner, type, key, default := 0) -> int`; `static func matches(scope: String, type: String, match: String) -> bool`. Applies floors from Global Constraints.
- Replace direct reads of `speed, attack, range, cooldown, armor, sight, carry, gather_ticks` (units) and `armor, attack, range, cooldown, sight, food` (buildings) with `Stats` calls. Don't route `hp/cost/size/pop/dropoff/trains/build_ticks/train_ticks` through Stats.

- [ ] **Step 1: failing tests** (`tests/test_stats.gd`)
```gdscript
func _w() -> World: return World.new(GameMap.new(20), 2)
func test_base_values_unchanged():
    var w := _w()
    assert_eq(Stats.unit(w, 0, "militia", "attack"), 6); assert_eq(Stats.building(w, 0, "watchtower", "range"), 7000)
    assert_eq(Stats.unit(w, 0, "scavenger", "gather_ticks"), 40)
func test_add_then_pct_per_owner():
    var w := _w(); w.researched[0]["salvage_tools"] = true; w.researched[0]["pack_frames"] = true
    assert_eq(Stats.unit(w, 0, "scavenger", "gather_ticks"), 30); assert_eq(Stats.unit(w, 0, "scavenger", "carry"), 15)
    assert_eq(Stats.unit(w, 1, "scavenger", "gather_ticks"), 40)
func test_tag_matching():
    assert_true(Stats.matches("unit", "militia", "infantry")); assert_true(Stats.matches("unit", "crossbow", "military"))
    assert_false(Stats.matches("unit", "scavenger", "military")); assert_true(Stats.matches("building", "wall", "defense"))
func test_stat_floors():
    var w := _w(); for i in 6: w.researched[0]["salvage_tools"] = true
    assert_true(Stats.unit(w, 0, "scavenger", "gather_ticks") >= 1)
func test_golden_unchanged_by_refactor():
    pass  # covered by tests/test_replay.gd goldens staying green
```
(`test_stat_floors` with one research can't go below 1; additionally unit-test the floor helper directly, e.g. a private `_floor(key, v)` returning 1 for `gather_ticks` given -5.)

- [ ] **Step 2:** run → FAIL. **Step 3:** implement; replace reads. **Step 4:** full suite green, goldens unchanged. **Commit** `refactor(sim): Stats modifier layer for research effects`

---

### Task 2: Research production, Workshop, prerequisites

**Files:** Modify `sim/defs.gd` (RESEARCH, workshop, hub researches), `sim/commands.gd`, `sim/world.gd` (`_cmd_research`, routing), `sim/systems/production.gd`. Create `tests/test_research.gd`.

- [ ] **Step 1: failing tests**
```gdscript
func _setup() -> Array:
    var w := World.new(GameMap.new(40), 2)
    var hub := w.spawn_building(0, "hub", Vector2i(2, 2)); var ws := w.spawn_building(0, "workshop", Vector2i(10, 2))
    w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 200}; return [w, hub, ws]
func _run(w: World, n: int) -> void:
    for i in n: w.step([])
func test_research_completes_and_records():
    var a := _setup(); var w: World = a[0]
    w.step([Commands.research(0, a[2].id, "scrap_plating")]); assert_eq(w.stock[0].scrap, 1850)
    _run(w, 798); assert_false(w.has_research(0, "scrap_plating")); _run(w, 2); assert_true(w.has_research(0, "scrap_plating"))
func test_research_rejections_charge_nothing():
    var a := _setup(); var w: World = a[0]; var hub: Entity = a[1]; var ws: Entity = a[2]
    w.step([Commands.research(0, ws.id, "heavy_plating")])                     # prerequisite missing
    w.step([Commands.research(0, hub.id, "honed_edges")])                      # wrong building
    w.step([Commands.research(0, ws.id, "nonsense")])
    assert_eq(w.stock[0], {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 200})
    w.step([Commands.research(0, ws.id, "honed_edges")]); var s := w.stock[0].scrap
    var ws2 := w.spawn_building(0, "workshop", Vector2i(20, 2))
    w.step([Commands.research(0, ws.id, "honed_edges"), Commands.research(0, ws2.id, "honed_edges")])
    assert_eq(w.stock[0].scrap, s); assert_eq(ws.queue.size() + ws2.queue.size(), 1)
func test_prerequisite_unlocks_after_completion():
    var a := _setup(); var w: World = a[0]; var ws: Entity = a[2]
    w.step([Commands.research(0, ws.id, "scrap_plating")]); w.step([Commands.research(0, ws.id, "heavy_plating")])
    assert_eq(ws.queue.size(), 1); _run(w, 800)
    w.step([Commands.research(0, ws.id, "heavy_plating")]); assert_eq(ws.queue, ["heavy_plating"] as Array[String])
func test_cancel_refunds_and_destroyed_loses():
    var a := _setup(); var w: World = a[0]; var ws: Entity = a[2]
    w.step([Commands.research(0, ws.id, "tension_strings")]); w.step([Commands.cancel(0, ws.id)])
    assert_eq(w.stock[0].scrap, 2000); assert_eq(w.stock[0].fuel, 2000)
    w.step([Commands.research(0, ws.id, "tension_strings")]); w.damage(ws, 5000, -1); w.step([])
    assert_eq(w.stock[0].scrap, 1900)
    var ws2 := w.spawn_building(0, "workshop", Vector2i(20, 2)); w.step([Commands.research(0, ws2.id, "tension_strings")])
    assert_eq(ws2.queue.size(), 1)
func test_mixed_queue_order_and_pop():
    var a := _setup(); var w: World = a[0]; var hub: Entity = a[1]
    for i in 5: w.spawn_unit(0, "scavenger", Vector2i(30, i))   # pop 5/5
    w.step([Commands.research(0, hub.id, "pack_frames"), Commands.train(0, hub.id, "scavenger")])
    _run(w, 520); assert_true(w.has_research(0, "pack_frames")); assert_eq(hub.queue, ["scavenger"] as Array[String])
func test_already_researched_rejected():
    var a := _setup(); var w: World = a[0]; var hub: Entity = a[1]; w.researched[0]["pack_frames"] = true
    w.step([Commands.research(0, hub.id, "pack_frames")]); assert_eq(hub.queue.size(), 0)
```
- [ ] **Step 2:** run → FAIL. **Step 3:** implement. **Step 4:** full suite green. **Commit** `feat(sim): research queue, Workshop, prerequisites`

---

### Task 3: Effects in play

**Files:** Create `tests/test_research_effects.gd`. Modify only what's needed (Task 1 already routes reads; this task proves each effect end-to-end and fixes any read that was missed, e.g. farm food at completion).

- [ ] **Step 1: failing/coverage tests** — one per research id, asserting the in-game effect, e.g.:
```gdscript
func test_salvage_tools_speeds_harvest():   # harvest rate: 80 ticks after arriving → carry 2 base, 2 at 30-tick rate → carry 2… use 120 ticks: base 3, upgraded 4
func test_pack_frames_bigger_loads():       # a full load is 15 before the drop-off trip
func test_irrigation_new_farms_250_plus_100(): # farm completed after research has amount 350; an existing farm keeps its amount
func test_honed_edges_militia_damage():     # militia vs militia: 7-1 = 6 per hit
func test_plating_reduces_damage_taken():   # scrap + heavy plating: militia hit by militia takes 6-3 = 3
func test_tension_strings_range_and_attack(): # crossbow hits a target 6 tiles away for 6
func test_fortified_walls_armor():          # militia vs wall: max(1, 6-4) = 2
func test_signal_lenses_tower_range_and_sight(): # tower hits a unit 9 tiles away; sight radius 12 revealed
func test_effect_applies_next_attack():     # research completes mid-fight; the next hit uses the new value
```
(Write concrete setups/assertions with the exact numbers in the comments.)
- [ ] **Step 2:** run; fix any missed reads until green. **Step 3:** full suite green. **Commit** `test(sim): research effects end to end`

---

### Task 4: Research UI and Workshop visuals

**Files:** Modify `view/ui/command_card.gd`, `view/ui/selection_panel.gd`, `view/ui/ui_style.gd` (names), `view/entity_view.gd` / placeholder meshes (workshop), `view/input/selection_controller.gd` (activate research), tests in `tests/test_command_ui.gd`.

- Build card adds Workshop on hotkey **Z** (slot after F).
- A building's card: train buttons first (Q, W…), then its research buttons continuing the same key sequence (Hub: Q scavenger, W Salvage Tools, E Pack Frames, R Irrigation Ditches; Workshop: Q..A order of its list), cancel on X. Action `"research"`. A research button is **hidden** once researched; **disabled** (with reason in tooltip) when queued anywhere, prerequisite missing, unaffordable, or no queue room. Tooltips show cost and a generated effect line (e.g. "+1 armor for military units").
- Multi-building selection: research goes to `CommandCard.train_target` (shortest queue).
- Selection panel status shows "Researching <Name> · NN%"; queue icons for research use the research's initials with a distinct colour.
- Workshop placeholder: distinct silhouette (box with a chimney/antenna), team colour.
- Tests: hub card hotkeys `["Q", "W", "E", "R"]`; researched item hidden; prerequisite-locked item disabled; workshop build button on Z.
- Screenshot (gated demo flag `--demo-research`): Workshop selected with its card, one research in progress. Look at it.
- **Commit** `feat(view): research buttons, Workshop`

---

### Task 5: Replay, README

- `Replay.sample_schedule`: add tick 1200 — player 0 queues `salvage_tools` at its hub. Re-pin both goldens (record old→new) and assert the research completed by tick 3000.
- README: Workshop, every research item with effect, hotkeys.
- **Commit** `docs: research & upgrades; replay covers research`

## Plan-3 done means
- All tests pass with a clean exit; goldens re-pinned.
- In game: build a Workshop, research all 9 upgrades from Hub/Workshop cards, and see their effects in play.
