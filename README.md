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
godot --path .
```
