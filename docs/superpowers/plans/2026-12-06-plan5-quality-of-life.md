# Reclamation — Plan 5: Quality of Life — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Reclamation pleasant to play at scale: attack-move, a minimap, idle-worker hotkeys, under-attack alerts, and fixes to known UX snags carried over from plans 3–4.

**Architecture:** One new sim command (`attack_move`) and one production rule change; everything else is view/UI built on pure, unit-testable helpers (`MinimapLogic`, `IdleLogic`, `AlertLog`) with thin Godot presenters.

**Tech Stack:** Godot 4.7.2, GDScript, in-repo test runner.

**Spec:** `docs/superpowers/specs/2026-12-02-post-collapse-rts-design.md` §2 (minimap, control groups, hotkeys) · **Carry-over:** `docs/superpowers/plans/plan3-carryover.md`, `plan4-carryover.md`.

## Global Constraints

- All constraints of plans 2–4 still bind (20 Hz integer sim, no floats/engine APIs/`static var` in `sim/`, ascending ids, commands only via `World.step`, untrusted commands, player-range check, deliberate golden re-pins, pristine output, clean exit).
- Branch `feat/plan5-qol`. View-only tasks must not change `sim/` (goldens unchanged); sim tasks re-pin only if moved.
- Hotkeys must not collide with existing ones: command card Q W E R A S D F Z C V X, Esc, 1–9 (+Ctrl/Shift), arrows.

## Content values / rules (pin exactly)

- **Attack-move** `{"type": "attack_move", "player", "units", "tile"}` (`Commands.attack_move`): units path to the tile like `move` (formation spread for groups). While moving, a **military** unit acquires the nearest hostile unit within its sight (same staggered `(id + tick) % 5` check and leash as auto-acquire, then hostile non-wall buildings) and fights it; when the target dies or is lost it resumes toward its attack-move goal. Non-military units in the order just move. Entity gets `amove_goal: Vector2i = (-1,-1)` (hashed); cleared on arrival, `move`, `stop`, or any other order. Hotkey: **T** then left-click ground (or minimap), with a red cursor hint; Esc/right-click cancels. Shift is not needed.
- **Research never waits behind a pop-blocked unit:** in Production, if the head is a unit that is blocked by the population cap and a research item exists later in the queue, the first research item trains instead (its own timer; the blocked unit stays at the head). Represented by moving that research id to index 0 when it starts (timer resets 0 → counts its ticks). Status text: "Waiting for population — researching <Name>".
- **Minimap:** 200×200 px panel in the bottom-left above the selection panel; terrain colours (ground, water, ruins), fog (unexplored black, explored dimmed), own units/buildings in team colour, enemy units only when visible, enemy buildings/enclaves once explored (last known state = current state for now), resources as small dots, camera view trapezoid outline. Left-click/drag on it moves the camera; right-click issues the same order a world right-click would on that ground point (move / attack-move when in T mode / rally); alert pings flash on it. Redraw at ≤ 10 Hz.
- **Idle workers:** a worker (builder unit) is idle when `order == "idle"` and not carrying a pending path. HUD shows an "Idle: N" button. **Period (.)** selects the next idle worker (cycling by id) and centres the camera on it; **Ctrl + .** selects all idle workers. Clicking the HUD button = Period.
- **Alerts:** when an own unit or building takes damage from a hostile and no alert was raised within 8 tiles in the last 10 s, push an alert `{tile, kind: "unit"|"building", time}`; a banner "Your base is under attack" / "Your units are under attack" shows for 3 s; the minimap pings that spot; **Space** centres the camera on the latest alert. Alerts are derived in the view by comparing hp between frames (no sim change). At most one banner at a time.
- **Smaller UX fixes:** tooltip for Irrigation Ditches says "new farms"; research hotkeys stay stable (a researched item leaves its slot empty instead of shifting later keys); HUD rail tooltip reads "Rail Link: right-click your Hub or an owned enclave to send units standing near another station".

## Review Focus

1. Attack-move units resume their goal after each fight and stop exactly at the goal; non-military units never engage. (Task 1)
2. A research item queued behind a pop-blocked unit completes while the unit keeps waiting; the unit trains as soon as pop frees. (Task 2)
3. Minimap clicks never also select/order in the 3D world underneath; minimap shows nothing the player can't see (fog). (Task 3)
4. Idle-worker cycling skips dead units and units that became busy; works with zero idle workers (no-op). (Task 4)
5. Alerts never fire for damage the player couldn't know about (enemy-on-enemy, guards fighting other players). (Task 5)

---

### Task 1: Attack-move (sim + input)

**Files:** `sim/commands.gd`, `sim/world.gd` (`_cmd_attack_move`, clear `amove_goal` on other orders, hash), `sim/entity.gd`, `sim/systems/combat.gd` (acquire while attack-moving, resume after target lost), `sim/systems/movement.gd` (clear on arrival), `view/input/selection_controller.gd` + `view/input/order_logic.gd` (T mode), `tests/test_attack_move.gd`.

- [ ] Tests (concrete, with numbers): group of 4 militia attack-moved through 2 enemy scavengers → kills both, then all reach the goal and go idle with `amove_goal == (-1,-1)`; scavenger in the same order never attacks; a later `move` cancels attack-move (no engagement en route); leash: a fleeing target beyond `sight*1500` is dropped and the unit resumes; malformed tile ignored; T-mode pure logic builds `attack_move` for the clicked tile.
- [ ] Implement; re-pin goldens if moved. **Commit** `feat: attack-move`

### Task 2: Research jumps pop-blocked units

**Files:** `sim/systems/production.gd`, `view/ui/selection_panel.gd` (status text), `tests/test_production.gd`.

- [ ] Tests: queue [scavenger, pack_frames] at pop 5/5 → pack_frames completes after 500 ticks while the scavenger waits; free pop → scavenger trains; queue [pack_frames] alone unchanged; cancel still pops the last item; status text helper returns "Waiting for population — researching Pack Frames".
- [ ] Implement; re-pin goldens if moved. **Commit** `feat(sim): research no longer waits behind pop-blocked units`

### Task 3: Minimap

**Files:** create `view/minimap.gd` (presenter) and `view/minimap_logic.gd` (pure: world→minimap transform, cell colour for (world, player, tile), entity dot list, camera trapezoid from 4 ground points), wire into `scenes/game.tscn`/`view/game.gd`, `view/input/selection_controller.gd` (right-click forwarding), `tests/test_minimap.gd`.

- [ ] Tests: transform round-trip (tile ↔ px); unexplored tile colour is black, explored dimmed, visible full; enemy unit dot only when visible; enemy building dot once explored; own units in team colour; clicking maps to the right ground point.
- [ ] Implement presenter (ImageTexture updated ≤ 10 Hz; dots drawn in `_draw`; trapezoid from the camera's four screen-corner ground hits). Screenshot (gated flag `--demo-minimap`) and look at it. **Commit** `feat(view): minimap`

### Task 4: Idle workers

**Files:** create `view/idle_logic.gd` (pure: idle worker ids, next after a given id), modify `view/hud.gd` (Idle: N button), `view/input/selection_controller.gd` (Period / Ctrl+Period), `tests/test_idle.gd`.

- [ ] Tests: idle list excludes busy/dead/military/pending-path units; next cycles by id and wraps; empty → -1.
- [ ] Implement. **Commit** `feat(view): idle worker hotkeys`

### Task 5: Under-attack alerts

**Files:** create `view/alert_log.gd` (pure: given previous/current hp snapshots of the local player's visible-to-self entities and their attackers, produce alerts with the 8-tile / 10-s throttle), banner in `view/hud.gd` or a small `view/ui/alert_banner.gd`, minimap ping, Space handler, `tests/test_alerts.gd`.

- [ ] Tests: own unit damaged → alert; second damage nearby within 10 s → none; far away → new alert; damage to enemy/neutral entities → none; healing (guard regen) → none.
- [ ] Implement. **Commit** `feat(view): under-attack alerts`

### Task 6: Small UX fixes, README

- Irrigation tooltip "new farms"; stable research hotkeys (empty slot left for researched items — update the plan-3 key-shift tests accordingly); rail tooltip wording; README controls table (T, Period, Ctrl+Period, Space, minimap) and features. Screenshot of a full HUD (minimap + idle button + banner) via a gated demo flag.
- **Commit** `feat(view): UX polish; docs`

## Plan-5 done means
All tests pass with a clean exit; in game you can attack-move, use the minimap, find idle workers instantly, react to attack alerts, and research is never stuck behind a full population.
