# Post-Collapse RTS — Design

Date: 2026-12-02
Status: Draft, awaiting approval
Working title: *Reclamation* (placeholder)

## 1. Intent

A real-time strategy game with Age of Empires–style pacing (economy build-up,
raids, mid-game pushes, 20–40 minute matches) set in a shattered, post-collapse
world. What makes it fresh: **the map is a menu of upgrades you fight for.**
Neutral *enclaves* hold fragments of the old world; conquering one lets you
absorb its unique trait into your civ. Two players who start identical end up
with different armies depending on which enclaves they took.

Tone: hopeful rebuilding, not grim survival. Survivors reclaiming a broken world.

## 2. Goals, non-goals, anti-goals

**Goals (first playable version)**
- A complete, winnable match: 1 human vs 1 AI, as a desktop game.
- A modern look: stylized voxel 3D (models built from small cubes) with
  real-time lighting, shadows, fog and post-processing.
- AoE-like feel: gather → build → age up → fight. Readable combat, responsive
  controls (box select, right-click orders, control groups, hotkeys, minimap).
- The enclave mechanic working end to end: scout, fight guards, capture,
  research/train the absorbed trait, contest it.
- Code structured so online multiplayer (lockstep) can be added later without a
  rewrite.

**Non-goals (for now)**
- Online multiplayer (planned later; architecture prepares for it).
- Multiple distinct major civs (both sides use one civ in v1; civ kits later).
- Absorbing defeated *major* civs (only meaningful in free-for-all; later).
- Campaign mode, custom/commissioned art, sound design, browser build.

**Anti-goals (failure even if it "works")**
- Enclave traits that are just "+10% attack." Each must change *how* you play.
- Runaway snowball: first capture should not decide the match.
- A dead early game with nothing to do.
- Imitating AoE's names, units, art, or look. Pacing is the inspiration; the
  content is original.

## 3. Constraints

- Desktop (Windows/macOS/Linux) via Godot 4 export. Mouse + keyboard.
- Target: ~300 units on screen at 60 fps on a mid-range laptop with a
  discrete or recent integrated GPU.
- Must be buildable and testable headless (Claude builds it in a Linux
  container): game logic tests run via Godot's headless mode.
- Simulation must be **deterministic** (same inputs → same state on any machine).

## 4. Approaches considered

| Approach | Trade-off |
|---|---|
| TypeScript + HTML Canvas 2D, custom engine | Fastest to play, shareable by link, easy determinism. Flat 2D look — doesn't meet "modern." |
| TypeScript + Phaser | Faster 2D visuals; fights us on structure. Still 2D. |
| Unity | Most mature, biggest asset store and RTS tutorials. Can't realistically be built/tested in Claude's environment; licensing risk. |
| **Godot 4, stylized 3D** *(chosen)* | Modern rendering, free/open source, headless testing possible. Desktop download instead of a link; smaller ecosystem than Unity. |

The user first chose the browser approach, then asked for a modern look and
chose Godot 4 on Claude's recommendation. Game logic stays engine-independent
in spirit (pure deterministic code), so the online plan is unchanged.

## 5. Setting & content

### Resources
| Resource | Source | Role |
|---|---|---|
| Food | Farms, foraging, hunting mutated wildlife | Units |
| Scrap | Salvaging ruins | Basic building material |
| Fuel | Limited fuel pockets | Advanced units, vehicles, era-ups |
| Salvage Tech | Rare ruin sites | Advanced research, enclave traits, defenses |

### Eras (ages)
1. **Scavenger** — workers, basic militia, shelters.
2. **Settlement** — barracks units, first enclave traits researchable.
3. **Reclamation** — salvaged vehicles, stronger defenses. *(post-v1 content OK)*
4. **Restoration** — top-tier rebuilt tech. *(post-v1)*

v1 must include eras 1–2 fully; 3–4 may be stubbed.

### Major civ (v1: one shared civ)
- **Buildings:** Hub (town center, drop-off, trains workers, era-up), Shelter
  (population), Farm, Scrapyard (scrap/salvage drop-off), Fuel Depot, Barracks,
  Workshop (research), Watchtower, Wall segment.
- **Units:** Scavenger (worker), Militia (melee), Crossbow (ranged),
  Outrider (fast light cavalry on a motorbike or beast; Settlement era).
- Classic counters: melee > ranged-in-melee, ranged > slow melee, outriders > ranged/raid workers, spear-style militia upgrade > outriders.

### Enclaves
- 4–6 per map, drawn at random from a pool (v1 pool: 5; target pool later: 12+).
- Each enclave: a village with a central structure, defended by its own units
  (respawning slowly while uncaptured), and **one signature trait**.
- **Capture:** clear the defenders, then hold units in the capture radius for
  ~20 s (contested if enemy units present). On capture, the village becomes your
  building (forward drop-off + small garrison point).
- **Absorbing:** capture *unlocks* the trait; you still pay resources + research
  time to activate it (researched at the captured village or your Workshop).
- **Contested:** an enclave belongs to one player at a time. Lose the village →
  lose the ability to train its unit / the trait is suspended until retaken.
  (Builder's call: whether already-researched passives persist; default = suspended.)
- Pacing target: first captures around minute 8–12.

v1 enclave pool:
| Enclave | Trait when absorbed |
|---|---|
| Rail Clan | Rail link: instant-ish troop transfer between your Hub and captured villages (cooldown). |
| Signal Keepers | Radio tower: reveals a large radius around each captured village; alerts when enemies approach your buildings. |
| Dam Wardens | Irrigation: farms produce substantially faster; unlocks a one-off flood that slows units in an area. |
| Bone Riders | Trainable Bone Rider: fast, tough beast cavalry. |
| Foundry Children | Trainable War Rig: slow armored vehicle, strong vs buildings. |

## 6. Technical architecture

- **Engine/language:** Godot 4 (latest stable 4.x), GDScript. Tests with a
  GDScript test framework (GUT or gdUnit4) run headless. Hot paths may move to
  C# or GDExtension later if profiling demands it. *(Claude's call)*
- **Simulation (pure, no scene tree):**
  - Plain GDScript classes, independent of nodes/physics; the scene tree only
    *displays* simulation state.
  - Fixed tick (20 ticks/s), rendering interpolates at display rate.
  - Integer / fixed-point math for positions and combat (no floats in the
    sim); seeded PRNG.
  - All player actions are **commands** (data objects) applied at a tick —
    the same path the AI uses and online play will use.
  - Entity storage simple and fast (arrays/ECS-lite); no physics library.
- **Map:** tile grid (e.g. 128×128) with terrain (open, rubble, water, ruins,
  forest-overgrowth). v1: one seeded generator ensuring fair start positions
  and enclaves placed between players.
- **Pathfinding:** grid A* (Godot's AStarGrid2D or our own, as long as results
  are deterministic) with path smoothing; group movement with simple
  formation/separation. Flow fields are a later optimization.
- **Fog of war:** per-player visibility grid; unexplored / explored / visible.
- **AI:** scripted opponent — economy build order, era-up, army composition,
  scouting, enclave targeting, attack waves; difficulty via timing/efficiency
  knobs, never by cheating vision in v1.
- **Rendering:** Godot 3D, angled RTS camera (pan via edge scroll +
  WASD/arrows, zoom, optional rotate). Forward+ renderer: directional sun with
  shadows, SSAO, fog/volumetric haze, glow, color grading for a sun-bleached
  overgrown-ruins mood. Units drawn efficiently (MultiMesh or pooled
  instances). Clear team colors on every unit and building.
- **Art direction: voxel.** Units, buildings, ruins, props and vehicles are
  voxel models authored in MagicaVoxel (free) and exported to `.glb`/`.obj`
  for Godot. One consistent voxel scale (e.g. ~0.0625 m per voxel, 16 voxels
  per tile) and a shared limited palette per material family (concrete, rust,
  vegetation, team colour) keep everything coherent. Team colour comes from a
  reserved palette slot recoloured per player. The world itself stays the
  current tile/terrain tech — voxels are an art style, not destructible
  terrain. v1 may start from free CC0 voxel packs and fill gaps with
  self-made models; models are referenced via data so they can be swapped
  later. *(User decision, 2026-12-02.)*
- **UI:** resource bar, selection panel, command card with hotkeys, minimap,
  enclave status, era-up progress, victory/defeat screen.

## 7. v1 milestone (vertical slice) — "done" means

1. Start a match vs AI on a generated map.
2. Gather all four resources, build every v1 building, train every v1 unit.
3. Advance from Scavenger to Settlement era.
4. Find, fight, capture, and use each of the 5 enclaves (across several games).
5. AI plays a full game: builds, ages up, takes enclaves, attacks.
6. Win by destroying the enemy Hub and all buildings; lose likewise.
7. Simulation determinism test: replaying the same command log yields an
   identical final state hash.

## 8. Left to the builder

- All balance numbers (costs, HP, damage, timings) — tune for the pacing targets above.
- Exact choice of voxel packs / models, lighting/post-processing tuning, UI layout
  details, hotkey assignments.
- Data format for units/buildings/enclaves (should be data-driven so new
  enclaves are easy to add).
- Internal module layout.
