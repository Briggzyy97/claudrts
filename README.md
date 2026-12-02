# Reclamation

A Godot 4 RTS whose game logic is a deterministic, test-driven simulation in GDScript.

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

### Controls

| Input | Action |
| --- | --- |
| Left-click | Select one of your units or buildings (replaces the selection) |
| Left-drag | Box-select your units inside the rectangle |
| Shift + left-click / drag | Add units to the current selection |
| Right-click ground | Move the selected units there (building selected: set its rally point) |
| Right-click a resource node / own farm | Gather from it (scavengers carry loads back to a drop-off) |
| Right-click an enemy unit or building | Attack it |
| Right-click own unfinished building | Help build it (scavengers) |
| Command card buttons / Q W E R, A S D F | Scavengers: build (shelter, farm, scrapyard, fuel depot / barracks, watchtower, wall, hub). Building: train (Q, W…); X cancels the last queued unit |
| Placing a building | Left-click places, Shift + left-click keeps placing, right-click / Esc cancels |
| Ctrl + 1..9 / 1..9 | Assign / recall a control group |
| Esc | Cancel placement, else clear the selection |
| Arrow keys / mouse at screen edge | Pan the camera |
| Mouse wheel | Zoom in / out |

## Screenshot tool

`tools/screenshot.gd` renders `scenes/game.tscn` for ~30 frames and saves the viewport as a PNG.
Headless machines need a virtual X server:

```bash
xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan \
  -s tools/screenshot.gd -- --out=/tmp/shot.png [--seed=N] [--demo-gather] [--demo-select] [--demo-fog] [--demo-ui] [--demo-ui-hub] [--demo-end] [--cam-height=H]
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
| `--cam-height=H` | Camera height in metres (12–60) for the capture |
