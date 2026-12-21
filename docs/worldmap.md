# Worldmap & Buildings

## Worldmap Background (`worldmap_background`)

- A vertically scrolling tiled world map rendered via a `Node2D` in `main.tscn`.
- Uses a **bounded tile cache**: at most 3 decoded tiles are resident (`CACHE_BUDGET`), tiles load on background threads with at most 1 completed load per frame, and two sprites (A/B) leapfrog for a seamless scroll.
- `worldmap/stars.png` is present but unreferenced — it is reserved as future "entry" artwork displayed before `tile_00` (pre-map intro).
- Places interactive objects (turrets, sheds, spheres, garages, trackers, enterhere portals) on the map at positions defined in `data/positions.json` — a top-level `objects` array where each entry has `tile`, `sprite` (`turret`/`shed`/`sphere`/`garage0`–`garage5`/`tracker`/`tracker2`/`enterhere`), `x`, `y`, and optional metadata.
- Each object is spawned when its tile becomes visible and is repositioned for seamless scrolling. Destroyed objects are tracked by slot key and never respawned.
- Scroll speed defaults to 200 px/s and can be adjusted with the **+** / **−** keys (±100 px/s steps, minimum 0). `start_offset` comes from `positions.json`.

### `data/positions.json`

Object placements are defined in `data/positions.json` — a top-level `objects` array where each entry has `tile` (tile index), `sprite` (`turret`/`shed`/`sphere`/`garage0`–`garage5`/`tracker`/`tracker2`), `x`/`y` (position within the tile), and optional parameters: `actionpos` (screen Y coordinate, 0–1684, that the object's measured top must reach before its action starts — objects enter from the screen top and travel down), `transition` (set for objects overlapping the tile bottom; widens the spawn window by one tile), and tracker metadata (`disty`/`distx`, `stopat`, `hide_at_start`, `hide_at_dest`, `return`). A `start_offset` value is read at startup and applied to the scroll position.

## Garage (`garage`)

- A stationary building placed on the worldmap with a **two-zone damage system**:
  - **Lower zone** (bottom third of sprite): 4 hits to destroy. Shows `garage_hit1.png` overlay on each hit with a double flash (2 full on/off cycles).
  - **Upper zone** (middle portion above lower zone): 4 hits to destroy. Becomes vulnerable only after the lower zone is destroyed. Shows `garage_hit2.png` overlay on each hit.
  - Each zone has its own vulnerability check — a zone becomes vulnerable when at least 1/3 of the hitbox is visible on screen.
  - On zone destruction: spawns a scaled-up explosion (1.4×) and fades in a `garage_destroy.png` overlay.
- **Roof slide**: A roof overlay (`garage_roof.png`) sits on top of the body and slides down by its full height over 1.0s once the **body top** reaches the `actionpos` screen Y coordinate (0–1684; the garage enters from the screen top and travels down). The roof uses region-based clipping so it is culled at the body's top edge as it slides.
- **Tank emergence**: After the roof completes its slide (plus a 0.25s delay), a **tank** enemy emerges from inside the garage:
  - Moves upward at 200 px/s from below the roof to near the top of the garage.
  - Initially invisible, region-clipped to reveal from the top as it rises.
  - Once visible, fires aimed bullets at the player every 2 seconds (with a 0.5s initial delay).
  - The tank is vulnerable (can be destroyed) and uses `EnemyBase` collision handling.
- Composed of two sprites: a shared `garage_body.png` at the bottom and a variant-specific `garage_way#.png` on top, seamlessly joining together. The variant is set via metadata (`sprite_variant`: "garage0"–"garage5"; "garage0" is a decorative variant with no roof, tank, or hitboxes).

**Implementation notes**

- **Two-part sprite**: Garages are composed of a shared `garage_body.png` (bottom portion) and a variant-specific `garage_way#.png` (top portion, `garage_way1`–`garage_way5`) that seamlessly join together. The `sprite_variant` metadata (`garage0`–`garage5`) selects which way sprite to use; `garage0` is decorative with no way sprite, roof, tank, or hitboxes.
- **Per-frame optimizations**: `garage.gd` avoids redundant per-frame work. The roof clip shader's `move_offset_y` parameter is only written when the value actually changes (cached via `_last_roof_offset`) — it's constant before the roof slide triggers and after it finishes, so the shader uniform is no longer re-uploaded every frame. `_update_vulnerability()` early-exits once both zones are vulnerable and uses hitbox geometry (`_lower_top_offset`, `_lower_shape_height`, `_upper_top_offset`, `_upper_shape_height`) cached once in `_ready()` rather than re-reading hitbox positions/shape sizes and recomputing the `global_position` math on every frame.

## Turret (`turret`)

- A stationary worldmap turret that extends `enemy_base.gd`.
- **Tracks the player** with rate-limited rotation (constant 100°/s, shortest path — so the barrel turns slower than the player can strafe) and fires aimed bullets every 2 seconds.
- **5 hits** to destroy. Shows a hit texture flash (0.06s toggles, 4 toggles = 2 full cycles). Green modulate flash is suppressed in favor of the texture swap.
- **Destroyed state**: On death, the turret crossfades to the wreck texture (`turret_destroyed.png`) over 0.5s using `crossfade.gdshader`, disables collision, and remains on the worldmap.
- Drops a **turret item** collectible that tracks the destroyed turret's position while it's still on screen.
- Bullets are fired from the turret's center position, aimed at the player.
- The turret becomes vulnerable when at least 1/3 of its sprite is visible on screen.

## Shed (`shed`)

- A stationary worldmap building (no firing) that extends `enemy_base.gd`.
- **5 hits** to destroy. Shows a hit texture flash (0.06s toggles, 4 toggles = 2 full cycles). Green modulate flash is suppressed.
- On death: crossfades to a destroyed texture (`shed_destroyed.png`) over 0.5s via `crossfade.gdshader` and disables collision (no pickup is dropped).
- The shed becomes vulnerable when at least 1/3 of its sprite (collision shape) is visible on screen.
- The collision shape covers the upper half of the sprite (70% width × 35% height).

## Sphere (`sphere`)

- A stationary worldmap obstacle (no firing) that extends `enemy_base.gd`.
- **5 hits** to destroy.
- Becomes vulnerable (and **starts blinking**) when 1/3 of the sprite is visible on screen — blinks between its normal texture (`sphere1.png`) and `sphere2.png` at a randomized interval (0.35s ± 0.05s jitter), pausing while the hit overlay fades.
- On hit: shows a brief `sphere_hit.png` overlay (fades out over 0.25s) instead of the base class flash.
- On death: fades in a `sphere_destroy.png` overlay (permanently visible), fades the main sprite out and back to its normal texture, and disables collision.
- Green modulate flash from the base class is suppressed.

## Tank (`tank`)

- Spawned by the **garage** as part of the roof-slide animation. A self-contained `Area2D` scene (`tank.tscn`) extending `enemy_base.gd`; the garage instantiates it (drawn between way and roof) and calls `deploy()` once the roof slide finishes.
- Animated treads: alternates between `garage_tank1.png` and `garage_tank2.png` every 0.15s while rising, crossfading between the two textures via `CrossfadeEngine` (0.15 s per crossfade).
- Rises upward at 200 px/s until its top edge is a few px below the way's top edge (6px for garage1, 20px for other variants), then stops.
- Once risen, fires aimed bullets at the player every 2 seconds (first shot after 0.5s) — the tank handles its own aiming and firing.
- **5 hits** to destroy; flashes via `HitFlashHelper` (exactly 1 damage per bullet — no double-damage bonus).
- On death: disables its hitbox, spawns a 0.7-scale explosion centered on the tank and hides the sprite (the tank node stays with the garage).
- Vulnerability and hitbox activation are handled inside `deploy()`.

## Tracker (`tracker` / `tracker2`)

- Two tracker types placed via `positions.json`: `tracker` (vertical travel via `disty`, positive = down / negative = up) and `tracker2` (horizontal travel via `distx`, positive = right / negative = left).
- Spawned with metadata: `disty`/`distx` (travel distance in px), `stopat` (pause point as a fraction of the path), `actionpos` (screen Y coordinate, 0–1684, that the sprite top must reach before the move starts), `hide_at_start` (default true), `hide_at_dest` (default true), and `return` (`move_started` is runtime-only).
- Moves at a constant 200 px/s, with a configurable 1-second pause at `stopat` progress. When hidden at start, the move triggers one sprite-height early so the clip reveal completes right at `actionpos`.
- Once fully deployed (reaches the `disty`/`distx` destination), the sprite becomes invisible and collision is disabled.
- **5 hits** to destroy. Before becoming vulnerable (1/3 visible on screen), player bullets pass through harmlessly. Hit feedback: green double flash like other enemies (the clip shader preserves modulate — `v_modulate` in `tracker_clip.gdshader` — so tints survive the alpha clipping), plus a `TrackerFire` muzzle-flash overlay pulse (same as the turret).
- Fires its first aimed bullet as soon as the clip reveal is done, then every 2 seconds; firing stops while the sprite is clipping out at its destination. A pre-fire visual cue: the sprite swaps to `tracker2.png` briefly before each shot.
- On death: marks the slot as killed on the worldmap, spawns an explosion, and `queue_free`s.
- Worldmap trackers have the `worldmap_tracker` metadata key set, which prevents them from being `queue_free`'d when off-screen (they stay until deployed).

**Implementation note — tracker clip shader:** Trackers use `tracker_clip.gdshader` for a progressive reveal effect controlled by `move_offset_x`, `move_offset_y`, `clip_enabled`, `clip_at_dest`, and `dest_offset_x`/`dest_offset_y` shader parameters. The same shader is used for the garage roof clip.

## Turret Item Pickup

- Collectible dropped by destroyed turrets (sheds drop nothing).
- **Fades in** over 0.3s, then tracks the source turret's position as long as it's still scrolling on screen.
- Once the source turret is gone, drifts downward at **60 px/s** until collected or off-screen.
- Collected when the player overlaps the item.
- The item crossfades back and forth between two textures (`turret_item1.png` / `turret_item2.png`) with a 0.25s hold and 0.25s crossfade.

## EnterHere Portal (`enterhere`)

- A stationary worldmap object (no firing, no damage, cannot be destroyed) placed via `data/positions.json` with `"sprite": "enterhere"`.
- Blinks asymmetrically between two textures (`enterhere1.png` ↔ `enterhere2.png`): texture 1 shows for 0.6s, texture 2 for 0.3s.
- Not an enemy — no hit handling, no tint, no damage, no destruction. Collision layer 0, mask 1 (detects player only).
- When the player overlaps its center hitbox (circle covering 60% of the sprite's smaller dimension, centered on the sprite):
  - Shows `InfoLabel.show_info("ENTERING LEVEL...")`.
  - Plays `level_leave.wav` via `Sfx`.
  - Game continues normally (no pause).

**Implementation note:** The portal does not actually transition levels yet — it only signals intent via the info label and sound effect. Level loading is a future feature.

