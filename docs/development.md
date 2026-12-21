# Development

## Workflow

- The development uses Godot "headless": only the command line, not the GUI/Editor.
- Run isolated checks with `godot --headless --check-only --quit`. No global test suite is provided.
- Debug keys are implemented in `scripts/player.gd` and `scripts/enemy_spawner.gd` (worldmap scroll-speed keys in `scripts/worldmap_background.gd`) — see the Controls table in the README.
- The `start_at` field in `spawnlist.json` jumps to a specific spawn entry for testing.

## Player Notes

- An intro sequence (ship flying up from below the screen on spawn) is implemented in `player.gd`: the player starts below the visible screen and slides up to a fixed target y of 1200. It also runs on respawn (via the debug X-key explosion), so the player moves in from the bottom of the screen just like on the initial game start.
- Movement and shooting are disabled while the game is paused (**P**).
- Tilt animation thresholds: 0.04s / 0.12s of sustained horizontal input step through the tilt frames.

## Debug Features

- **Enemy spawning toggle (E)**: toggles `GameBus.enemy_spawning_enabled`; when off, the spawn timer stops and fixed targets (turrets, garage tanks) cease fire. State is shown via the info label.
- **Collision explosion toggle (C)**: toggles `EnemyBase.collision_explosions_disabled` (default: `true`). When disabled, enemies that collide with the player do not explode and are not removed — they simply pass through. The current state is shown via `InfoLabel` (also printed at startup).
- **Spawn vault (V)** / **spawn enemy4 (F)**: debug spawns. The vault is forced to x=1400; only one vault or vault item may exist at a time.

## HUD Systems

- **Info Label**: The `InfoLabel` singleton supports both `show_info()` (with auto-fade) and `hide_info()` (immediate hide, used by the pause system). Displays weapon names, pickup messages, debug status (collision toggle, spawn toggle), and pause status.
- **Pause Label**: The `PauseLabel` class no longer renders a big centered "PAUSED" overlay. Instead it calls `InfoLabel.show_info("PAUSED")` on pause and `InfoLabel.hide_info()` on resume, showing the text in the standard info label slot.
- **Dev HUD** (`dev_hud.gd`): on-screen debug stats overlay. Registers custom performance monitors (active player/enemy bullets, explosions, worldmap tile cache size, pending tile loads, building counts).

## Spawner Internals

- **SubViewport pre-warm**: On startup, the spawner instantiates an off-screen enemy1 scene and removes it after one GPU frame to force initialization of any SubViewport 3D pipeline resources (needed if `enemy1.tscn` contains a SubViewport, though the actual enemy1 script now uses 2D crossfade).
- **JSON scripted spawner**: The spawner reads `data/spawnlist.json` instead of using hardcoded wave logic. All entries are position-driven: each specifies `tile` + `ypos` (spawns when worldmap scroll reaches `(tile - 1) * tile_height + ypos`), `type`, `count`, `delay_each`, optional `direction` (for enemy2), and optional `xpos` array for precise per-enemy positioning. A `start_at` field allows skipping to a specific entry for debugging spawn sequences. Per-enemy x-positions are popped from a queue in spawn order; if the queue is empty or absent the enemy uses its normal random placement. Press **E** to toggle spawning on/off.

## Utilities

- **`scripts/split_worldmap.py`**: utility Python script for splitting a large source worldmap image (PNG or TIFF, default `worldmap/input/worldmap.tiff`) into the individual tile images (`worldmap/tile_00.png`–`tile_21.png`, 2800×2800 each) consumed by the worldmap background system. Run with `python3 scripts/split_worldmap.py` (the source images are git-ignored and editor-ignored — kept on disk only).
- **Weapons validation** (`tests/validate_weapons.gd`): validates `data/weapons.json` structure (4 weapons × 6 grades, expected volley/shot counts). Run with `godot --headless -s tests/validate_weapons.gd`. Note: on this machine the Godot CLI aborts at shutdown with exit 134 (a known pre-existing environment crash) — the printed `[weapons] OK` / `[weapons] ERROR` lines are the source of truth.
- **Debug scenes**: `enemy1_tilt.tscn` (SubViewport tilt tester) is runnable standalone in the editor — select it and press F6. Not part of gameplay.
- **Spawnlist validation** (`tests/validate_spawnlist.gd`): validates `data/spawnlist.json` (types, counts, delays, xpos, tile/ypos presence, `start_at` bounds). Same run/exit-code caveat as above.
- **Positions validation** (`tests/validate_positions.gd`): validates `data/positions.json` (sprite set incl. garage variants, tile bounds, numeric x/y, tracker field rules). Same run/exit-code caveat as above.
- **`.gdignore` folders**: `web/`, `worldmap/input/` contain a `.gdignore` file so the Godot editor skips them entirely (no import, no FileSystem-dock scan). Anything placed there cannot be loaded via `res://`. `resources/` is intentionally not ignored — `gold_gradient.tres` is preloaded by `info_label.gd`. `web/` is also git-ignored: it holds the prebuilt Web export (rebuild via Project → Export… with the `Web` preset).
- **`archive/`** (old working-version zips, ~3 GB) was moved out of the project into the parent folder — the `.gitignore` keeps a guard rule for it.

## Performance Notes

- Bullets are pooled under a single `ObjectPool` container node (never reparented on reuse); explosions are spawned under the requesting parent (reparented if reused across spawners).
- `worldmap_background.gd` keeps at most 3 decoded tiles resident (`CACHE_BUDGET`), loads tiles on threads, and limits tile loads to 1 per frame to avoid upload spikes.
- `garage.gd` avoids redundant per-frame work — see the Garage section in [Worldmap & Buildings](worldmap.md).
- Historical performance analyses live in this folder: `kiro_performance_analysis_1a_report.md`, `kiro_performance_analysis_1b_notes.txt`, `kiro_performance_analysis_2.txt`.
