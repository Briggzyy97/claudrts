# Reclamation — Voxel Graphics Overhaul — Design

**Date:** 2026-12-05 · **Branch:** `feat/plan6-graphics` · **Parent spec:** `2026-12-02-post-collapse-rts-design.md` (art direction: voxel)

## Intent

The game plays well but looks like a prototype: units are capsules, buildings are grey/blue boxes, the ground is a flat washed-out green plane, unexplored land is pure black, and nothing moves except sliding meshes. The goal is to make Reclamation *look like a game* in the voxel style the spec already chose: chunky, readable, warm "hopeful rebuilding after the collapse" — concrete, rust and overgrowth reclaimed by greenery, with clear team colours.

## Approaches considered

1. **Voxel models authored in code + full rendering pass** *(chosen by the user)* — every model is a small voxel grid defined in GDScript, meshed at startup; plus terrain detail, water shader, view-side animation, particles and a lighting/colour pass. Complete coverage, consistent palette, no external assets; simpler than artist-made art.
2. **External art pack** — rejected for now: asset sites are unreachable from the build environment, packs don't cover enclaves/War Rigs/Bone Riders, and it would mix styles.
3. **Only a lighting/terrain pass on the existing primitives** — rejected: the primitive capsules are the main thing that reads as "placeholder".

## Goals

- Every unit, building, enclave, resource node and ruin has a hand-designed voxel model (~16 voxels per tile, shared palette, team-colour slot), swappable via a registry keyed by entity type.
- Baked per-vertex ambient occlusion and face shading so voxels read as solid blocks.
- Terrain with texture: varied grass/dirt/cracked asphalt patches, grass tufts, flowers, small debris props, sunken water with stepped banks, voxel ruin structures, a map border.
- Animated water (waves, depth tint, shoreline foam).
- View-side animation: walk bob/sway, attack lunge, gather swing, death topple + fade (a corpse lingers ~2 s after the entity is removed), construction that rises block by block, turret/tower facing.
- Effects: crossbow/sentinel/tower bolts that fly to the target, melee hit sparks, walking dust, building completion puff, building destruction debris + smoke, smoke from damaged buildings (< 50% hp), chimney smoke from working buildings, capture shimmer on enclaves.
- Lighting/colour: warmer late-afternoon sun with tuned shadows, gentle colour grading, unexplored fog rendered as dark, slightly textured "uncharted" ground instead of flat black; explored-but-not-visible stays dimmed/desaturated (existing behaviour).

## Non-goals

- No sim changes. Sim goldens must stay byte-identical. Ground stays flat (y = 0) on passable tiles; height detail is cosmetic only (banks, ruins, border).
- No new gameplay, audio, skeletal rigs, imported assets, or UI reskin (HUD stays; plan may touch only colours/icons if trivial).

## Anti-goals (failure even if it "works")

- Units or teams become harder to tell apart at default zoom (readability beats detail: team colour must cover a large share of every unit/building silhouette).
- Effects or fog leak information (a projectile, corpse, smoke or dust must never appear where the player can't see; reuse `ViewRules.entity_visible_to` / fog texture).
- Frame rate drops noticeably: target 60 fps with ~200 units on screen on a mid GPU; meshes are shared per type/team, props use MultiMesh, particles are pooled/capped.
- Determinism broken by view code (view must only read the World).

## Constraints

- Godot 4.7.2, GDScript, existing headless test runner (no engine warnings/errors, clean exit, no leaks).
- Keep the vertex-colour convention used by the fogged materials: alpha 1 = team part (rgb = shade multiplier of team colour), alpha 0 = fixed colour. Existing fog-of-war shaders (`shaders/fogged*.gdshaderinc`) stay the single source of fog behaviour; new materials (water, particles, corpses) include them.
- Model scale: base at y = 0, centred, facing −Z, building models fit within their footprint; `HEIGHTS` (health-bar anchor) derived from model bounds instead of a hand table.
- Headless: anything requiring a real GPU (GPUParticles) must degrade gracefully under the dummy renderer; prefer CPUParticles3D or MultiMesh-driven effects if GPU particles warn headless.

## Design (how)

### Voxel models
- `view/voxel/voxel_grid.gd`: sparse/dense grid of palette indices with helpers — `fill(box, color)`, `hollow`, `line`, `mirror_x`, `set`, plus a `team(shade)` colour slot.
- `view/voxel/voxel_mesher.gd`: culls hidden faces, merges coplanar same-colour faces (greedy), bakes 4-level corner AO and a fixed per-direction face shade into vertex colours (alpha preserved for team slots), outputs an `ArrayMesh` scaled by `VOXEL = 1/16 m`.
- `view/voxel/palette.gd`: the shared palette (concrete, asphalt, rust, oxidised copper, wood, canvas, soil, crops, leaf greens, bone, hide, metal, glass, ember…).
- `view/voxel/models/units.gd`, `buildings.gd`, `enclaves.gd`, `nature.gd` (resources, ruins, props): one function per type; `VoxelModels.build(type) -> Mesh` registry with mesh cache; unknown types fall back to the old placeholder (kept until all types are covered, then deleted).
- Units ~10–14 voxels tall with exaggerated heads/weapons; multi-part units (War Rig turret, Bone Rider) get separate meshes only where animation needs it.
- Building models include a "construction" variant: the shader reveals voxels bottom-up by progress with a scaffold frame (replaces today's translucent scaled box).

### Terrain
- Ground mesh keeps one quad grid but samples colour per quarter-tile from noise layers (grass, dry grass, dirt, cracked asphalt near ruins) for a pixel-voxel look; flat at y = 0.
- MultiMesh props scattered deterministically by `tile_hash`: grass tufts, flowers, pebbles, small debris on rubble tiles, reeds by water. Props never on building footprints (hidden when a building occupies the tile).
- Water tiles sunk with stepped voxel banks; ruin tiles get voxel ruin pieces (broken walls, rebar, overgrown slabs) chosen from several variants and rotations; outskirts beyond the map are a darker voxel wasteland with a cliff edge.

### Water
- `shaders/water.gdshader`: vertex waves, depth-based colour, foam near banks (from a shoreline distance baked into vertex colour), fresnel highlight, fog-of-war aware.

### Animation & effects
- `view/anim/unit_animator.gd` (pure: given entity state deltas + time → per-unit transform offsets: bob, sway, lunge, swing) applied in `EntityView._update`.
- `view/fx/fx_logic.gd` (pure, testable): derives events by diffing frames — attack started (cooldown reset), damage taken, unit died (id vanished with hp ≤ 0 last frame), building completed/destroyed, building damaged state, working state — and filters them by visibility to the local player.
- `view/fx/fx_view.gd`: pooled presenters — projectiles (arc for bolts, straight for towers), sparks, dust, smoke columns, debris bursts, corpses.

### Lighting & camera
- Re-tune `scenes/game.tscn` environment: sun angle/colour, shadow distance/bias for 1/16 m voxels, ambient sky, SSAO, mild glow, colour adjustment; sky gradient.
- Unexplored fog colour: dark blue-grey with subtle noise (in `fogged.gdshaderinc`), so the world edge reads as "uncharted", not void.
- Camera: keep controls; slightly lower default height for the chunkier models.

## Testing

- Mesher: face culling (single voxel = 6 faces; two adjacent = 10 faces' area), greedy merge counts, AO values at a corner, team-slot alpha preserved, scale/bounds.
- Registry: every type in `Defs.UNITS`, `Defs.BUILDINGS`, `RESOURCE_NODES` has a model; building model bounds fit the footprint; units face −Z; derived heights > 0.
- FX logic: events detected from synthetic frame pairs; nothing emitted for entities hidden from the player; corpse emitted on death only when visible.
- Animator: deterministic offsets for a given state/time; idle units don't bob.
- Sim goldens unchanged (no edits under `sim/`).
- Screenshot demo flags for: base close-up, battle with projectiles, enclave, construction, terrain/water; reviewed by eye each task.

## Left to the builder

Exact model designs and palette values, task breakdown and order, prop densities, shader parameters, particle counts — within the goals and anti-goals above. Suggested order: mesher + palette → units → buildings/enclaves → terrain/water → animation → effects → lighting pass → cleanup (remove placeholders) and screenshots.
