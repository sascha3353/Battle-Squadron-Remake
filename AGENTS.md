# AGENTS.md

## Testing notes
- Do not push to github until asked by user.
- No global test suite provided.

## Detailed Docs
- Full gameplay/technical specs live in `docs/`: `enemies.md`, `worldmap.md`, `weapons.md`, `architecture.md`, `development.md`. Update the relevant doc when changing gameplay behavior.

## Project Details
- **Godot 4.7** project with `gl_compatibility` rendering and 2D transform snapping to pixels.
- **Window size:** 2800×1684px (fixed, non-resizable).
- **Main scene:** `scenes/main.tscn`.

## Key Autoloads
| Name | File | Purpose |
|------|------|---------|
| `ScreenBounds` | `scripts/screen_bounds.gd` | Cached viewport dimensions |
| `ObjectPool` | `scripts/object_pool.gd` | Bullet/explosion pooling |
| `GameBus` | `scripts/game_bus.gd` | Signal bus (`mcapsule_collected`, `enemy_spawning_enabled`) |
| `BulletConfig` | `scripts/bullet_config.gd` | Bullet sprite sheets, frame sizes, and `BulletData` class |
| `HitFlashHelper` | `scripts/hit_flash_helper.gd` | Centralized flash effect management |
| `Sfx` | `scripts/sfx.gd` | SFX audio bus (`SFX`) with a player pool; `play(path)` (one instance per path — retriggering the same path restarts it), `play_random_pitch(path, spread)`, `set_volume(linear)`, `is_muted()`, `set_muted(muted)`; master volume `MASTER_VOLUME := 0.5` applied to the bus on ready |

## Data Files
- **`data/spawnlist.json`** - Scripted enemy spawn timing, types, counts, delays, and x-positions. **Only entries that define both `tile` and `ypos` are spawned** — they trigger when that tile has scrolled down by `ypos` px (`time` ignored). The JSON `tile` value is decremented by 1 internally (`internal_tile = tile - 1`) so `"tile": 1` triggers off tile index 0 (`tile_00.png`). Entries omitting either field (timer-only) are skipped entirely and never trigger. Validated at load by `spawnlist_validator.gd` (strict: any problem disables the spawner); validate with `godot --headless -s tests/validate_spawnlist.gd`.
- **`data/positions.json`** - Worldmap object placements per tile (`objects` array holds all object types). Validated at load by `positions_validator.gd` (strict on the schema; entry-level problems skip that entry loudly); validate with `godot --headless -s tests/validate_positions.gd`.
- **`data/weapons.json`** - Weapon volley definitions (4 weapons × 6 grades; loaded by `weapon_library.gd`, fired by `weapon_firing.gd`). Grades carry an explicit `bullet_grade` (1–6, in-game numbering) that must match their array position. Validate with `godot --headless -s tests/validate_weapons.gd`.

## Worldmap Tiles
- Source images in `worldmap/input/`, split into `worldmap/tile_00.png`–`tile_21.png` using `scripts/split_worldmap.py`.
- `worldmap/stars.png` is currently unreferenced — reserved as future "entry" artwork to show before `tile_00` (pre-map intro). Do not delete.
- `worldmap/input/` is `.gdignore`'d (invisible to the editor) — it is only read by the Python splitter; the game loads tiles from `res://worldmap/`.

## Ignored Folders
- `web/`, `worldmap/input/` contain `.gdignore` files so Godot skips them entirely (no import, no FileSystem scan). Never place anything there that must be loaded via `res://` — `resources/` is intentionally NOT ignored (`gold_gradient.tres` is preloaded by `info_label.gd`).
- The old working-version zips (`archive/`, ~3 GB) live **outside** the project in the parent folder — keep them there; git tags replace that workflow.
- Git ignores `archive/` (guard rule — the folder now lives outside the project), `worldmap/input/` (source maps >100 MB would be rejected by GitHub) and `web/` (prebuilt Web export — ~55 MB of rebuildable binaries; produce it via Project → Export… with the `Web` preset). Nothing over GitHub's 100 MB per-file limit is tracked.

## Debug Keys
| Key | Action |
|-----|--------|
| P | Pause/Resume |
| Q | Quit |
| E | Toggle enemy spawning |
| V | Spawn vault at x=1400 |
| F | Spawn enemy4 |
| C | Toggle collision explosions |
| M | Toggle mute/unmute of all game audio |
| S | Save screenshot to ~/Downloads (debug) |
| X | Spawn player explosion (debug; player then fades out and respawns) |
| F3 | Toggle DevHUD visibility (debug) |
| +/- | Worldmap scroll speed ±100 px/s (min 0) |
| 1-4 | Select/cycle weapon (debug) |

## Collision Layers
| Layer | Bit | Objects |
|-------|-----|---------|
| 1 | 0 | Player |
| 2 | 1 | Player bullets |
| 3 | 2 | All enemies |
| 4 | 3 | Enemy bullets |
| 5 | 4 | Pickups |

## Common Patterns
- Use `ObjectPool.spawn_player_bullet()` / `spawn_enemy_bullet()` / `spawn_explosion()` to acquire pooled instances (pools grow on demand; release via the matching `release_*()` call).
- Use `HitFlashHelper.start_color_flash()` for modulate flashes or `start_visibility_blink()` for shader visibility toggles (`flash(node, count)` is the convenience wrapper; `stop_all_flashes_on(sprite)` cancels). Toggle-style blinks: `flash_visible()` (overlay visibility), `flash_texture()` (hit/normal texture swap), `flash_sprite()` (single-sprite green flash), `stop_toggle_flash()` to cancel — all Tween-driven, no per-frame state.
- Build bullet configs with `BulletConfig.make_cycle(sheet, frame_size)` or a `BulletConfig.BulletData` (`sheet`, `frame_size`, `region_x_cycle`).
- Enemy spawn list entries support `time`, `type`, `count`, `delay_each`, `direction` (enemy2), `xpos` (position overrides).

## Performance Notes
- `garage.gd` avoids redundant per-frame work: the roof clip shader `move_offset_y` is set only when it changes (cached `_last_roof_offset`), and `_update_vulnerability()` early-exits once both zones are vulnerable and uses hitbox geometry cached in `_ready()`.
- Bullets are pooled under a single `ObjectPool` container node (never reparented on reuse); explosions are spawned under the requesting parent (reparented if reused across spawners).
- `worldmap/tile_stream.gd` keeps at most 3 decoded tiles resident (`CACHE_BUDGET`), loads tiles on threads, and limits tile loads to 1 per frame to avoid upload spikes.

## Core Scripts & Architecture
| Script | Purpose |
|--------|---------|
| `enemy_base.gd` | Base class for all enemies (hit handling, flash, explosion, collision, visibility vulnerability) |
| `enemy_spawner.gd` | Reads `spawnlist.json`, manages spawn queue and timing |
| `worldmap_background.gd` | Worldmap orchestrator: scroll position, A/B tile sprite rendering, +/− speed keys, DevHUD passthroughs |
| `worldmap/tile_stream.gd` | Tile discovery, bounded cache (3 resident tiles), threaded loads, eviction |
| `worldmap/worldmap_spawner.gd` | Generic slot lifecycle for all worldmap object types (spawn, kill tracking, reposition) |
| `player.gd` | Player movement, shooting, weapon switching, debug keys |
| `bullet.gd` | Player bullet logic (direction, speed, texture cycling, swerve) |
| `enemy_bullet.gd` | Enemy bullet logic (directional, texture cycling) |
| `vault.gd` / `vault_item.gd` | Vault enemy + pickup with color-cycling crossfade |
| `garage.gd` / `tank.gd` | Two-zone damage building, roof slide; tank.gd = self-contained tank deployed by the garage |
| `turret.gd` / `shed.gd` / `sphere.gd` / `tracker.gd` | Worldmap buildings/enemies |
| `turret_item.gd` | Turret pickup (crossfading textures, scroll tracking) |
| `mcapsule.gd` / `capsule_hud.gd` | MCapsule pickup + HUD icons (max 8) |
| `info_label.gd` / `pause_label.gd` | HUD info/pause labels (gold gradient shader) |
| `explosion.gd` | Pooled 8-frame explosion, stages crossfaded via CrossfadeEngine |
| `dev_hud.gd` | On-screen debug stats (custom performance monitors) |
| `enemy1_tilt.gd` | Debug SubViewport tilt tester — runnable standalone in the editor (F6) |
| `bullet_config.gd` | Bullet sprite sheets/frame sizes; `BulletConfig.make_cycle()` / `BulletData` (autoload: `BulletConfig`) |
| `weapon_library.gd` | Weapon/grade definitions (4 weapons × 6 grades, `bullet_grade` ordering must match array position) |
| `weapon_firing.gd` | Fires a weapon grade's volleys as pooled player bullets |
| `crossfade_engine.gd` | CrossfadeEngine for explosion stages and turret/shed destroyed state |
| `spawnlist_validator.gd` | Strict spawnlist schema validation (any problem disables the spawner) |
| `positions_validator.gd` | positions.json schema validation (entry-level problems skip that entry) |
| `split_worldmap.py` | Splits source worldmap images into `worldmap/tile_XX.png` |

Autoloads: `ScreenBounds`, `ObjectPool`, `GameBus`, `BulletConfig`, `HitFlashHelper`, `Sfx` (see Key Autoloads).

## Enemy Types & Key Behaviors
| Enemy | Hits | Key Behavior |
|-------|------|--------------|
| `enemy1` | 3 | Tracks player X, sway state when aligned, aimed bullet, 2D crossfade tilt |
| `enemy2` | 1 | Horizontal formation, 5-state flight path, drops MCapsule on last death |
| `enemy3` | 3 | 5-state flight with sine sway, aimed bullet after Y=50 |
| `enemy4` | 3 | Camouflage shader, 45° diagonal tracking, proximity/hit/entry blinks |
| `vault` | 28 | Slow descent, step drift, 3-direction bullet cycle, damage texture sequence |
| `garage` | 8 (4+4) | Lower then upper zone, roof slide, spawns tank |
| `turret` | 5 | Tracks player, aimed fire, becomes wreck on death |
| `shed` | 5 | No fire, becomes wreck on death |
| `sphere` | 5 | Blinks (normal ↔ sphere2 texture) once visible ≥1/3 (vulnerable), hit overlay (sphere_hit), destroy overlay (sphere_destroy) |
| `tracker` | 5 | Clip shader rise, pause at stopat, aimed fire |
| `tank` | 5 | Animated treads, aimed fire; deployed by the garage after the roof slide |

## Weapon System (BulletConfig)
- **4 weapon types**: ORANGE, RED, BLUE, GREEN
- **6 grades each** (0-5), upgraded by collecting same-color vault item
- Fire interval: 0.1s → 0.15s → 0.2s → 0.25s → 0.3s → 0.35s
- **Double damage** on big/orb bullets (set via `BulletData.double_damage`)
- Sprite sheets + frame sizes are constants in `BulletConfig` (`ORANGE_SHEET`, `ORANGE_BIG_SHEET`, `ORANGE_ORB_SHEET`, `RED_SHEET`, `BLUE_SHEET`, `BLUE_BIG_SHEET`, `GREEN_MID/LEFT/RIGHT/BIG/BIGGER_SHEET` + matching `*_FRAME`); each sheet is a 3-frame strip (normal → dark → light) cycled via `region_x_cycle`

## Worldmap System
- 22 tiles (`tile_00.png`–`tile_21.png`), vertically scrolling at 200 px/s (adjustable with +/- keys, step 100, min 0)
- Bounded tile cache: at most 3 decoded tiles resident, threaded loads, max 1 tile load per frame; two sprites (A/B) leapfrog for the seamless scroll
- Objects placed via `data/positions.json` — all entries live in a top-level `objects` array; each entry has `tile`, `sprite` (`turret`/`shed`/`sphere`/`garage0`–`garage5`/`tracker`/`tracker2`), `x`, `y` + optional metadata
- Initial worldmap offset is read from `start_offset` in `data/positions.json`
- Destroyed objects tracked by slot key, never respawn
- Garages have `actionpos` (screen Y coordinate, 0–1684, that the body top must reach before the roof slides — garages enter from the screen top and travel down), `sprite_variant` (`garage0`–`garage5`; `garage0` is decorative — no roof/tank/hitboxes), `transition` flags
- Trackers come in two types: `tracker` (vertical, requires `disty`) and `tracker2` (horizontal, requires `distx`). They have `actionpos` (screen Y coordinate, 0–1684, that the sprite top must reach before the move starts — when hidden at start the move triggers one sprite height early so the reveal completes at `actionpos`), `stopat`, optional `hide_at_start` (hides at entry, reveals via clip as it moves out; default true), `hide_at_dest` (hides via clip at destination; default true) and `return` (moves back to origin after reaching the destination; waits 1.5s there before returning) metadata (`move_started` is runtime-only)

## Important Classes & Inheritance
```
enemy_base.gd (extends Area2D)
  ├── enemy1.gd
  ├── enemy2.gd
  ├── enemy3.gd
  ├── enemy4.gd (uses camouflage shader, overrides flash)
  ├── vault.gd (overrides _on_player_collision, damage animation)
  ├── turret.gd (extends enemy_base, wreck state)
  ├── shed.gd (extends enemy_base, wreck state)
  ├── sphere.gd (extends enemy_base, blinks after becoming vulnerable)
  ├── tracker.gd (extends enemy_base, clip shader)
  └── tank.gd (extends enemy_base, self-contained tank deployed by garage.gd)

bullet.gd (extends Area2D) - uses BulletData for config
enemy_bullet.gd (extends Area2D) - 5-frame sheet, 7-step cycle (default→green1→green2→default→white1→white2→default), hidden for the first 100px of travel
```

## Development Workflow
- Run headless: `godot --headless --check-only --quit`
- Debug keys in `player.gd` (P, 1-4, C, X), `enemy_spawner.gd` (E, V, F), `worldmap_background.gd` (+/-), `dev_hud.gd` (F3)
- `spawnlist.json` `start_at` for testing specific spawn entries
- `C` key toggles `EnemyBase.collision_explosions_disabled` (default true)
- `E` key toggles `GameBus.enemy_spawning_enabled`
- Dev HUD (`dev_hud.gd`) shows on-screen debug stats

## Key Constants
| Constant | Value | Location |
|----------|-------|----------|
| Screen width | 2800 | `screen_bounds.gd`, project.godot |
| Screen height | 1684 | `screen_bounds.gd`, project.godot |
| Play area | Full window (fixed view, no camera scrolling) | `screen_bounds.gd` (`play_size == size`) |
| Worldmap scroll speed | 200 px/s (default) | `worldmap_background.gd` |
| Initial worldmap offset | 4000 | `data/positions.json` |
| Pools (player/enemy bullets, explosions) | Dynamic — grow on demand | `object_pool.gd` |
| Tile cache budget | 3 decoded tiles | `worldmap/tile_stream.gd` |

## Z-Index Layering
| z_index | Content |
|---------|---------|
| 0 | Worldmap tiles |
| 3 | Worldmap buildings (garage body/way/roof/tank/overlays are z-0 children of the garage root, ordered by tree order) |
| 4 | Turret item |
| 5 | Enemies, MCapsule |
| 7 | Vault |
| 8 | Vault item |
| 9 | Explosions, player bullets |
| 10 | Player, enemy bullets |

## Shaders
| Shader | Purpose |
|--------|---------|
| `camouflage.gdshader` | Enemy4 visibility control via `visibility` uniform |
| `tracker_clip.gdshader` | Progressive sprite reveal from top (also used for the garage roof clip) |
| `crossfade.gdshader` | Linear mix crossfade to a target texture (turret/shed destroyed state) |
| `gold_gradient.gdshader` | Info/pause label text effect |

## Collision Masks Summary
- Player (layer 1): mask 3+4 (enemies + enemy bullets)
- Player bullets (layer 2): no mask (enemy handles via area_entered)
- Enemies (layer 3): mask 1+2 (player + player bullets)
- Enemy bullets (layer 4): mask 0 (the player detects them via its own mask)
- Pickups (layer 5): mask 1 (player)
- Garage zones: mask 2 (player bullets only)
