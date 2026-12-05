# Reclamation

A Godot 4 RTS whose game logic is a deterministic, test-driven simulation in GDScript.

![Start of a match: the hub, three scavengers and the fog of war](docs/screenshots/plan6-base.png)

| | |
| --- | --- |
| ![Militia and crossbows fighting at the map centre](docs/screenshots/plan6-units.png) | ![Enclaves around the hub: foundry, signal mast, bone riders, rail station, dam](docs/screenshots/plan6-enclaves.png) |
| ![Hit sparks and crossbow bolts mid-battle](docs/screenshots/plan6-fx.png) | ![Terrain, water, buildings and explored-but-unseen ground](docs/screenshots/plan6-terrain.png) |

## Setup: build Godot from source

Target engine: Godot 4.7.2 (tag `4.7.2-stable`).

```bash
apt-get install -y scons pkg-config libx11-dev libxcursor-dev libxinerama-dev \
  libgl1-mesa-dev libglu1-mesa-dev libasound2-dev libpulse-dev libudev-dev \
  libxi-dev libxrandr-dev libwayland-dev xvfb mesa-vulkan-drivers libgl1-mesa-dri
GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot godot-src
cd godot-src
scons platform=linuxbsd target=editor production=yes debug_symbols=no -j4
cp bin/godot.linuxbsd.editor.x86_64 /usr/local/bin/godot
godot --version   # 4.7.2.stable...
```

The build takes 45-90 minutes on 4 cores. The official
`Godot_v4.7.2-stable_linux.x86_64.zip` release may be used instead if downloads are available.

## Import

Run once after cloning, and whenever `class_name` scripts are added:

```bash
godot --headless --path . --import
```

(Until `scenes/game.tscn` exists, import logs a missing main scene error; it is harmless.)

## Run tests

```bash
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/run_tests.gd -- --filter=smoke   # substring of file::method
```

Exit code is 0 when all tests pass, 1 otherwise. Tests live in `tests/test_*.gd`, extend
`TestCase`, and any method named `test_*` is run on a fresh instance.

## Run the game

```bash
godot --path .              # map seed 1
godot --path . -- --seed=7  # any integer seed; same seed = same map
```

### Fight something now: `--raid=SECONDS`

There is no AI opponent yet, so to get something to fight use the raid option:

```bash
godot --path . -- --raid=90          # at 90 s of sim time, six enemy militia attack your hub
godot --path . -- --seed=7 --raid=60
```

When sim time first reaches `SECONDS`, player 1 spawns 6 militia beside its hub and sends them
at your hub, once. Build a barracks, train militia / crossbows, and defend. The value must be a
positive integer; anything else is ignored. Unlike the `--demo-*` flags this works in a normal
game window.

The raid is a debug aid, not part of the simulation: its militia are spawned directly into the
world by the view, bypassing `World.step` and the command stream, so a game that used `--raid`
is not replay-safe (replaying its commands will not reproduce the raiders). Future AI must act
through commands or a sim-side hook.

### Controls

| Input | Action |
| --- | --- |
| Left-click | Select one of your units or buildings (replaces the selection) |
| Left-drag | Box-select your units inside the rectangle (no units inside: your buildings of one type) |
| Double-click | Select every unit or building of that type on screen |
| Shift + left-click / drag | Add to the current selection (units to units; buildings of the same type to buildings) |
| Right-click ground | Move the selected units there (buildings selected: set all their rally points) |
| Right-click a resource node / own farm | Gather from it (scavengers carry loads back to a drop-off) |
| Right-click an enemy unit or building | Attack it |
| Right-click own unfinished building | Help build it (scavengers assist) |
| T, then left-click ground or the minimap | Attack-move: selected military units walk there and fight any hostile they meet, then resume (Shift keeps the mode; Esc / right-click cancels). Does nothing without own military selected; starting a building placement cancels it |
| Minimap (bottom-left) | Left-click / drag moves the camera; right-click issues the order a world right-click would (move, rally point); in T mode it cancels the mode instead; alert pings flash on it |
| Period (.) | Select the next idle worker and centre the camera on it (the HUD "Idle: N" button does the same) |
| Ctrl + Period | Select all idle workers |
| Space | Jump the camera to the latest under-attack / lost-unit alert |
| Command card buttons | Click, or use the hotkey printed on the button |
| Q W E R / A S D F / Z (scavengers selected) | Build: Q shelter, W farm, E scrapyard, R fuel depot, A barracks, S watchtower, D wall, F hub, Z workshop |
| Q / W (production building selected) | Train the first / second unit the building offers (barracks: Q militia, W crossbow; hub: Q scavenger). With several buildings selected, each order goes to the one with the shortest queue |
| Q W E R A S D F Z C V (hub / workshop selected) | Train buttons first, then one button per research. Research keys are stable: a finished research leaves its slot empty instead of shifting later keys (see Research & upgrades) |
| X | Cancel the last queued unit or research (several buildings: in the one with the longest queue) |
| Placing a building | Placement ghost follows the cursor (red = can't build). Left-click places, Shift + left-click keeps placing, right-click / Esc cancels |
| Ctrl + 1..9 | Assign the current selection to a control group (units, or buildings of one type) |
| Shift + 1..9 | Add the current selection to that group (only units to a unit group, same-type buildings to a building group) |
| 1..9 | Recall that control group; press twice quickly to centre the camera on it |
| Esc | Cancel T (attack-move) mode or building placement first, else clear the selection |
| Arrow keys / mouse at screen edge | Pan the camera |
| Mouse wheel | Zoom in / out |

WASD panning was removed on purpose: W, A, S and D are command-card hotkeys (W farm / train, A barracks,
S watchtower, D wall), so they would pan and order at once. Use the arrow keys or the screen edge.

### Quality of life

- **Attack-move** (T): units fight what they meet on the way instead of walking past it.
- **Minimap**: terrain, fog, your units and buildings, visible enemies, explored enemy buildings and resources; click or drag to move the camera, right-click to order, pings mark alerts.
- **Idle workers**: the HUD "Idle: N" button, Period (next) and Ctrl + Period (all).
- **Alerts**: a banner and minimap ping when your units or base are hit, and when an own unit or building is lost (a farm that vanishes because it ran dry is not an alert unless it was hit in the last 3 seconds). Space jumps to the latest.
- **Research never stalls behind a full population**: if a unit at the head of a production queue is blocked by the population cap, the first queued research jumps ahead and trains meanwhile (the panel reads "Researching <Name> · N%"); the blocked unit resumes from its saved progress afterwards.
- **Stable research hotkeys**: each research keeps the same key; finished ones just leave a gap.

### Research & upgrades

The Workshop (build hotkey **Z** with scavengers selected, 150 scrap, 30 s to build, 800 hp) researches
combat and defence upgrades; the Hub researches economy upgrades. Costs are paid when the research is
queued; a research needs no population and finishes after its time. Effects apply at once to all your
current and future units / buildings. Each research can be done once per player, and only one copy may
be queued at a time across all your buildings.

| Research | Building | Cost | Time | Requires | Effect |
| --- | --- | --- | --- | --- | --- |
| Salvage Tools | Hub | 100 food, 50 scrap | 30 s | none | Workers' gather time -25% (40 → 30 ticks) |
| Pack Frames | Hub | 75 food, 75 scrap | 25 s | none | Workers carry +5 per trip |
| Irrigation Ditches | Hub | 100 scrap, 25 fuel | 30 s | none | Farms completed afterwards hold +100 food (existing farms are not topped up) |
| Honed Edges | Workshop | 100 scrap, 50 fuel | 35 s | none | Infantry (militia) +1 attack |
| Scrap Plating | Workshop | 150 scrap, 50 fuel | 40 s | none | Military units +1 armor |
| Heavy Plating | Workshop | 250 scrap, 100 fuel, 25 tech | 50 s | Scrap Plating | Military units +1 armor |
| Tension Strings | Workshop | 100 scrap, 75 fuel | 35 s | none | Ranged units (crossbow) +1 range and +1 attack |
| Fortified Walls | Workshop | 150 scrap | 30 s | none | Defensive buildings (walls, watchtowers) +2 armor |
| Signal Lenses | Workshop | 75 scrap, 50 fuel | 25 s | none | Watchtowers +2 range and +2 sight |

On the command card, research buttons come after the train buttons and take the following keys (so
the hub shows Q scavenger, then W / E / R for its researches; the Workshop starts at Q). Researches
already completed disappear from the card and the remaining buttons move up a key. X cancels the last
queued item (unit or research) with a full refund. A research that cannot be queued is greyed out and
says why: "Researching" (already queued somewhere), "Requires <research>", "Queue full" or "Not enough
resources". The selection panel shows the research queue with progress; the card tooltip lists the
effects.

### Enclaves

Six neutral enclaves (three mirrored pairs) sit on the map, each with its own silhouette: Rail Clan
(platform and rail), Signal Keepers (mast), Dam Wardens (dam wall and sluices), Bone Riders (horned
corral) and Foundry Children (furnace and stack). Neutral enclaves and their grey-gold guards are
drawn in stone and gold; a captured enclave takes its owner's team colour. Click any enclave you can
see to inspect it: the panel shows its owner, its trait and what the trait does, and its status
("Guarded (N)", "Capturing · NN%", "Owned", "Trait active", "Trait suspended"). Enclaves you don't own
are read-only (empty command card); enclaves can't be attacked, but right-clicking a guard attacks it.

**What they are.** Enclaves are neutral, invulnerable 3x3 settlements of five factions: Rail Clan,
Signal Keepers, Dam Wardens, Bone Riders and Foundry Children. Owning one gives you its trait (a
one-off research) and lets you drop off resources there. They never count as buildings for defeat or
victory.

**Placement.** The map has 3 mirrored pairs (6 enclaves): a home pair close to each base (about 20
tiles out), one contested pair near the middle of the map, and one contested pair out toward the two
side corners. Both contested pairs are roughly equidistant from the two bases, and each enclave is the
point mirror of its partner. The faction types are drawn per match from the seed (no repeats), so the
two sides always get the same offer.

**Guards.** Each neutral enclave starts with 5 guards (3 Wardens, 2 Sentinels). They attack player units
that come within 7 tiles of the enclave centre, never chase beyond a leash of 9 tiles (then walk home)
and fight back if hit. While the enclave stays neutral a new guard (alternating Warden / Sentinel)
respawns every 60 s up to 5. A captured enclave no longer respawns guards.

**Capture.** Clear all its guards, then keep units within 3 tiles of the enclave for 20 s
uncontested. If several players stand there progress pauses; with nobody present it decays; if the
owner has a unit present the enclave is defended and others make no progress. When ownership changes the
enclave's production and research queues are cleared without refund.

While capturing, a bar in the capturing player's colour fills above the enclave. An owned enclave's card offers its trait research; Bone Riders and
Foundry Children also train their unit (Bone Rider, War Rig), greyed out with "Requires <trait>" until
the trait is researched. With Rail Link active the top bar shows "Rail ready" / "Rail N s": select units
standing within 3 tiles of one of your stations (Hub or owned enclave) and right-click another station
to send up to 10 of them there.

| Trait (enclave) | Cost | Time | Effect |
| --- | --- | --- | --- |
| Rail Link (Rail Clan) | 200 scrap, 100 fuel, 50 tech | 45 s | Unlocks rail travel between your stations |
| Signal Network (Signal Keepers) | 150 scrap, 50 tech | 30 s | Your enclaves see +10 tiles further |
| Irrigation Works (Dam Wardens) | 150 scrap, 50 fuel, 50 tech | 35 s | Farm harvest time -40% (x0.6) for your workers |
| Beast Taming (Bone Riders) | 150 food, 100 fuel, 50 tech | 40 s | Your Bone Riders enclave can train Bone Riders |
| War Foundry (Foundry Children) | 200 scrap, 150 fuel, 75 tech | 50 s | Your Foundry enclave can train War Rigs |

Each trait is researched at an owned enclave of its type and can be bought only once per player.
A trait is active while you own at least one enclave of its type; if you lose the last one it is
suspended (units already trained stay, but you cannot train that unit or rail, and queued trait units
are refunded), and it comes back for free when you own such an enclave again.

- **Bone Rider** (Bone Riders enclave, 80 food, 40 fuel, 28 s, 1 pop): 90 hp, fast (speed 90 = 1.8 tiles/s), attack 7,
  range 1.5, armor 1.
- **War Rig** (Foundry enclave, 150 scrap, 100 fuel, 25 tech, 45 s, 1 pop): 260 hp, slow (speed 36 = 0.72 tiles/s),
  attack 6 (+24 against buildings), range 1.5, armor 4.
- **Rail Link usage:** select up to 10 units standing within 3 tiles of one of your stations (Hub or
  owned enclave) and right-click another of your stations (complete Hub or owned enclave); they appear
  on free tiles around it, idle. Shared cooldown of 60 s per player (shown in the top bar).

### Winning

A player is defeated when they have no buildings left (units alone do not keep you alive;
unfinished foundations count as buildings). The last player standing wins and the Victory (or
Defeat) overlay appears. Destroy every enemy building: with `--raid` you can defend against the
attack, then counter-attack the enemy hub and everything around it.

## Graphics

Everything is drawn from code; there are no imported 3D assets.

- **Voxel models** are built in code under `view/voxel/models/`: `unit_models.gd`,
  `building_models.gd` (including enclaves and the construction-site frame) and
  `nature_models.gd` (resources, grass/flower/pebble props, ruins). Each builder fills a
  `VoxelGrid` (`view/voxel/voxel_grid.gd`) of 1/16 m voxels. Grid x is right, y is up and
  z index 0 is the front, so models face −Z.
- **Palette:** fixed colours live in `view/voxel/palette.gd`. `Palette.team(shade)` marks
  a voxel as a team part (vertex alpha 1, rgb a brightness shade). The material tints these
  parts with the owner's colour, or neutral gold for unowned enclaves and their guards.
- **Meshing:** `view/voxel/voxel_mesher.gd` greedy-meshes a grid and bakes per-vertex
  ambient occlusion and face shading into the vertex colours. `view/voxel/voxel_models.gd`
  (`VoxelModels`) maps an entity type to its grid. `EntityView` builds every mesh once at
  game start (`warm_meshes`) and shares it per type. A type with no model is drawn as a
  small team-coloured cube.
- **Adding a model for a new type:** write a builder (`static func _my_type() -> VoxelGrid`)
  in the matching `*_models.gd`, add a branch for it in that file's `build()`, and add the
  type to its `TYPES` list (`VoxelModels.grid`, `types` and `has_model` read those lists).
  The mesher bakes AO for you, so no extra step is needed. `tests/test_voxel_models.gd`
  checks sizes, team parts and facing.
- **Materials and fog:** world materials come from `FogView.lit_material(...)` or shaders
  that include `res://shaders/fogged.gdshaderinc`, so nothing shows outside the local
  player's vision. Terrain is built by `view/map_view.gd`; water uses `shaders/water.gdshader`.
- **Effects** (bolts, hit sparks, dust, smoke, debris, capture rings) are in `view/fx/`.
  `fx_logic.gd` picks events from the World and `fx_view.gd` plays them.
- **Animation** (walk bob, attack lunge/recoil, gather swing) is procedural, in
  `view/anim/unit_animator.gd`. Fading corpses are in `view/anim/corpse_view.gd`.
- **Lighting** is set in `scenes/game.tscn`: a warm late-afternoon sun from the south-west
  with shadows, a procedural sky, sky ambient, SSAO, subtle glow and a small
  saturation/contrast boost.

## Screenshot tool

`tools/screenshot.gd` renders `scenes/game.tscn` for ~30 frames and saves the viewport as a PNG.
Headless machines need a virtual X server:

```bash
xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan \
  -s tools/screenshot.gd -- --out=/tmp/shot.png [--seed=N] [--demo-gather] [--demo-select] [--demo-fog] [--demo-ui] [--demo-ui-hub] [--demo-end] [--demo-build] [--demo-battle] [--demo-research] [--demo-enclave] [--demo-minimap] [--demo-hud] [--cam-height=H] [--focus=X,Y] [--kill-units=N]
```

(If Vulkan is unavailable, use `--rendering-method gl_compatibility` instead of `--rendering-driver vulkan`.)

| Flag | Effect |
| --- | --- |
| `--out=<path.png>` | Output file (default `user://screenshot.png`) |
| `--seed=N` | Map seed, as for the game |
| `--demo-gather` | Orders player 0's scavengers to the nearest scrap heap and fast-forwards ~40 s of sim before capture |
| `--demo-select` | Selects player 0's scavengers so the selection rings show |
| `--demo-fog` | Builds a test scene for fog/scaffold/health-bar checks: one of each player-0 building, a half-built barracks, damaged units, a scavenger sent out (~20 s fast-forward) leaving explored-but-not-visible ground, and player-1 units/buildings in and out of sight (screenshot tool only) |
| `--demo-ui` | Selects player 0's scavengers and shows the barracks placement ghost on a valid spot (screenshot tool only) |
| `--demo-ui-hub` | Queues three scavengers at player 0's hub, runs ~5 s, selects the hub (screenshot tool only) |
| `--demo-end` | Removes player 1's buildings so the Victory overlay shows (screenshot tool only) |
| `--demo-build` | Player 0's scavengers build a barracks near the hub, which then trains 2 militia (fast-forwarded, up to 6000 ticks; tops up scrap so both are affordable). Screenshot tool only |
| `--demo-battle` | 8 militia + 4 crossbows per side meet at the map centre, fast-forwarded 15 s so health bars show mid-fight (screenshot tool only) |
| `--demo-enclave` | Near player 0's hub: a neutral Signal Keepers enclave with its five guards, a neutral Dam Wardens enclave half captured by three militia (capture bar ~50%), an owned Bone Riders enclave with Beast Taming researched and a Bone Rider training (selected), an owned Rail Clan (HUD "Rail ready"), a neutral Foundry, a Bone Rider and a War Rig (screenshot tool only) |
| `--demo-hud` | Full HUD check: minimap, the "Idle: N" button with a count, and an under-attack banner raised by an enemy militia hitting a scavenger (screenshot tool only) |
| `--cam-height=H` | Camera height in metres (12–60) for the capture |
| `--focus=X,Y` | Centre the camera on tile (X, Y) |
| `--kill-units=N` | Removes the N visible units nearest the view centre just before capture, so their corpses show |

The tool also prints the frame's draw-call count (`draw calls: N`) before saving.
