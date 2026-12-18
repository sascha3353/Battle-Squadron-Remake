# Architecture

Technical overview: autoloads, class layout, rendering order, and collision setup.

## Autoloads

Registered in `project.godot`:

| Name | File | Purpose |
|------|------|---------|
| `ScreenBounds` | `scripts/screen_bounds.gd` | Cached viewport dimensions (`size`, `play_size`) plus helpers (`visible_left/right`, `clamp_visible_x`, `random_visible_x`). With the fixed view, `play_size == size`. |
| `ObjectPool` | `scripts/object_pool.gd` | Bullet/explosion pooling: `spawn_player_bullet()` / `spawn_enemy_bullet()` / `spawn_explosion()` plus matching `release_*()` calls. Pools grow on demand. |
| `GameBus` | `scripts/game_bus.gd` | Signal bus: `mcapsule_collected` signal + `enemy_spawning_enabled` static bool. |
| `BulletConfig` | `scripts/bullet_config.gd` | Bullet sprite sheets, frame sizes, and the `BulletData` class — see [Weapons](weapons.md). |
| `HitFlashHelper` | `scripts/hit_flash_helper.gd` | Centralized flash effect management. |
| `Settings` | `scripts/settings.gd` | Persistent game settings read from `project.godot`'s `[game]` section via `ProjectSettings` (`master_volume`, `start_muted`, `start_collisoncheck_off`). Applied on startup; changes persist immediately. |

### GameBus (`game_bus`)

- An autoload singleton (`GameBus`) providing a signal and a static property:
  - `mcapsule_collected` — emitted when the player collects an MCapsule pickup.
  - `enemy_spawning_enabled` — static bool checked by enemy spawner and worldmap trackers.
- Used by `capsule_hud` to listen for collections and update the display.
- **Design rule (documented in `game_bus.gd`):** add a GameBus signal only when a *second, unrelated consumer* appears. Direct references are intentional for 1-to-1 relationships — `Player.instance` / `InfoLabel.*` statics and worldmap `mark_*_slot_killed` callbacks — do not signal-ify them preemptively.

### HitFlashHelper (`hit_flash_helper`)

- An autoload singleton providing centralized flash effect management for sprites.
- Two flash types supported:
  - **Color flash**: Modulates a sprite's `modulate` and `self_modulate` properties with configurable colors, duration, fade duration, alpha preservation, and flash count (single, double, etc.).
  - **Visibility blink**: Controls a shader parameter (default `"visibility"`) to toggle sprite visibility on/off for a configurable number of blinks.
- **Toggle-style flashes** (Tween-driven, no per-frame state, pause with the tree):
  - `flash_visible(overlay, toggles, interval)` — blinks visibility N times, ending hidden (garage zone hit overlays).
  - `flash_texture(sprite, hit_texture, normal_texture, toggles, interval)` — swaps hit/normal texture N times, ending normal (shed).
  - `flash_sprite(sprite, count)` — the standard green flash on one specific sprite (unlike `flash()`, which tints every direct Sprite2D child of a node; used for the turret's rotating inner part).
  - `stop_toggle_flash(sprite)` — cancels a running toggle flash.
- Flash instances are tracked by unique ID and can be stopped individually or per-sprite.
- Enemy base class and enemy4 use this for their flash effects. The player also uses it for hit flashes.
- Convenience wrappers: `flash(node, count)` and `stop_all_flashes_on(sprite)`.

### Hit-flash reference (all entities)

The standard green flash = **2 on/off cycles × 0.06 s per phase = 0.24 s total** (on-phase color `Color(0.15, 1.0, 0.2)` + `self_modulate` boost `(1.8, 2.6, 1.2, 1.0)`, off-phase 0.06 s hard-coded, fade 0 s). Nearly every entity lands on that 0.24 s rhythm — the two outliers are sphere (0.25 s overlay fade) and enemy4 (0.48 s reveal, double length by design). Three feedback families exist, depending on what the art can express: **tint** (single-layer sprites), **texture swap** (art has dedicated hit frames), and **overlay/visibility** (art that must not be tinted).

| Entity | Mechanism | Target | Count | Per-phase | Total | End state |
|---|---|---|---|---|---|---|
| enemy1 | green flash (base) | both tilt layers (all direct Sprite2D children; front layer's blend alpha preserved via the "front" name rule) | 2 cycles | 0.06 s | 0.24 s | normal, both layers |
| enemy2 | green flash (base, no override) | main sprite | 2 cycles | 0.06 s | 0.24 s | normal |
| enemy3 | green flash (base, no override) | main sprite | 2 cycles | 0.06 s | 0.24 s | normal |
| enemy4 | **visibility blink** via `camouflage.gdshader` (`visibility` param) — no tint; reveals un-camouflaged texture | whole sprite | **4 blinks** (8 phases) | 0.06 s | **0.48 s** | invisible (camouflage restored) |
| vault | **texture damage sequence**, tint suppressed (`_apply_flash_color` no-op): hit1 → hit2 ×2 → hit3 → hit4 ×2 | main sprite region | 6 frames | 0.04 s | 0.24 s | neutral frame |
| tracker | green flash (base via `super._on_bullet_hit`) **plus muzzle flash** (`TrackerFire` overlay alpha pulse) on every hit | full sprite (works because `tracker_clip.gdshader` preserves modulate via `v_modulate`) | 2 cycles | 0.06 s | 0.24 s | normal |
| turret | green flash on the **inner rotating part only** (`flash_sprite`) — outer hull untinted; **plus muzzle flash** (`TurretFire` overlay alpha pulse) on every hit | inner sprite | 2 cycles | 0.06 s | 0.24 s | inner restored |
| shed | **texture swap** `shed_hit.png` ↔ normal (`flash_texture`) | main sprite texture | 4 toggles (2 cycles) | 0.06 s | 0.24 s | normal texture |
| sphere | **no tint/swap** — hit **overlay** (`sphere_hit.png`, offset +34/+80) fades out; alive blink (sphere1↔sphere2 @ 0.35 s ±0.05) pauses while the overlay runs | separate overlay sprite | 1 fade | — | **0.25 s** (EASE_OUT) | overlay transparent, blink resumes |
| garage (per zone) | **overlay visibility toggle** (`garage_hit1/2.png` via `flash_visible`) | per-zone overlay sprite | 4 toggles (2 cycles) | 0.06 s | 0.24 s | overlay hidden |
| tank | green flash (direct `HitFlashHelper.flash(sprite_back, 2)` in its own `_on_bullet_hit`; deliberately 1 damage per hit, no double-damage bonus) | full sprite | 2 cycles | 0.06 s | 0.24 s | normal |
| player | green flash (self, same helper — `trigger_hit_flash()`) | own sprite | 2 cycles | 0.06 s | 0.24 s | normal |

Notes:

- **Rapid hits** restart cleanly everywhere (tween kill/restart); sphere's blink-resume callback is the only deferred side effect.
- **Suppression happens three ways** for the same outcome (no green tint): vault overrides `_apply_flash_color` with a no-op; enemy4 and sphere override `_on_bullet_hit` without calling super; turret/shed/garage use their own flash calls instead.
- **Custom shaders must preserve modulate** or tints vanish: `tracker_clip.gdshader` does this via `v_modulate` (vertex COLOR captured, re-applied in fragment); `crossfade.gdshader` users reset modulate before the fade instead.
- **Damage accounting correlates with flash choice**: entities with custom `_on_bullet_hit` (turret, shed, sphere, tank, tracker-partial) also own their feedback; enemies 1–3 and the tracker use the shared base path (2 dmg for `double_damage` bullets; tank and sphere apply flat 1 per hit by design).

### Object pooling

- Player bullets, enemy bullets, and explosions are pooled via the `ObjectPool` autoload to reduce instantiate/free churn.
- All pooled bullets live under a single container node owned by the autoload (never reparented on reuse); explosions are spawned as children of the requesting parent (reparented if reused across spawners).

## Class Inheritance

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
  └── tank.gd (extends enemy_base, animated treads)

bullet.gd (extends Area2D) — uses BulletData for config
enemy_bullet.gd (extends Area2D) — 5-frame sheet, 7-step cycle
(default→green1→green2→default→white1→white2→default), hidden for the first 100px of travel
```

- **Enemy base class**: Shared hit detection, flash, and explosion logic lives in `enemy_base.gd`. Enemies 1–3 use the base class green double flash (`HitFlashHelper.flash()`); enemy4 overrides `_apply_flash_color` with shader visibility blinks and the vault overrides it with a no-op (it uses its own damage texture progression). Turret, shed, and sphere override `_on_bullet_hit` entirely with their own hit/destroy overlay systems. EnemyBase also provides a `collision_explosions_disabled` static flag (toggled with the C key) that suppresses explosions on player collision — defaults to `true` (off) for testing, plus the shared "vulnerable once 1/3 visible" rule (`VISIBILITY_VULNERABLE_RATIO`, static `visible_height_ratio()`, instance `update_visibility_vulnerability()`) used by turret, shed, sphere, tracker and the garage zones.
- **State machines**: Enemy2 and enemy3 both use enum-based state machines (`State` enum) for their flight paths, making them straightforward to extend with new states or behaviors.

## Collision Layers

| Layer | Bit | What                        |
|-------|-----|-----------------------------|
| 1     | 0   | Player                      |
| 2     | 1   | Player bullets              |
| 3     | 2   | Enemies (enemy1/2/3/4, vault, garage, turret, shed, sphere, tank, tracker) |
| 4     | 3   | Enemy bullets               |
| 5     | 4   | Pickups (mcapsule, vault_item, turret_item) |

Collision masks:
- **Player** (layer 1): masks enemies (3) + enemy bullets (4) → collision bits 2+3
- **Player bullets** (layer 2): no mask (collision handled by enemy `area_entered`)
- **Enemies** (layer 3): mask player (1) + player bullets (2) → collision bits 0+1
- **Enemy bullets** (layer 4): mask 0 (the player detects them via its own mask)
- **Pickups** (layer 5): mask player (1) → collision bit 1
- **Garage zones** (no layer): mask player bullets (2) → collision bit 1

Physics layers filter collisions (player, player bullets, enemies, enemy bullets, pickups) instead of relying on group checks in signal handlers.

### Collision shapes (hitboxes) — current state & future boss plan

**Current (all entities): axis-aligned `RectangleShape2D`**, sized as a fraction of the texture, mostly shared statics. Measured against the art (headless pixel analysis of all 16 key sprites): art fills its frames **97–100%** (no transparent-padding problem) and **every silhouette is round/organic** (transparent bbox corners everywhere). Fractions per entity: player/enemy1–3/vault/mcapsule/vault_item 0.6×0.6 · enemy4 0.8 · turret/tracker 0.7×0.7 · shed/sphere 0.7w × 0.35h (upper band) · tank 179w × 0.8h · garage zones = hit-overlay sized. Bullets: frame × scale (enemy bullets = full frame).

**Decision (kept):** rects stay for the current roster — they're honest, cheapest to reason about, and performance is identical (circle overlap is no cheaper at these counts). Movement is `_process`-based with max ~53 px/tick vs. hitboxes ≥100 px, so shape choice has no tunneling implications.

**Future end-bosses with big irregular silhouettes** — the playbook, in preference order:

1. **Composite shapes (recommended default):** approximate the silhouette with a handful of rects/circles positioned over the boss's "zones" (e.g. core + wings + turrets). Cheap, tunable, works with the existing shared-static pattern, and doubles as a *damage-zone* design hook (different hit points per zone — the garage's two-zone system is the in-repo precedent). Keep the shapes shared statics.
2. **`ConvexPolygonShape2D` for a close fit:** generate offline from the sprite's alpha bitmap (threshold alpha → `BitMap.opaque_to_polygons` → simplify → `ConvexPolygonShape2D`s) in an editor tool script, store the polygon(s) in the boss `.tscn`. Concave silhouettes = union of 2–4 convex shapes on the same `Area2D`. Do this only if zone-approximation visibly misses.
3. **Never pixel-perfect at runtime:** no runtime bitmap→collision pipeline, wasteful for a chunky arcade style.

Practical notes for bosses:
- Keep the shared-static pattern (one static per boss class; bosses are singletons anyway — a plain member shape is also fine).
- Verify anchor math: current rects anchor at sprite center (flying enemies) or texture-corner-based offsets (turret/tracker/tank/garage) — bosses with pivot points should follow the garage pattern (explicit offsets from a documented anchor).
- No tunneling risk: collision is `Area2D` overlap with `_process` movement; boss hitboxes will be large relative to per-tick motion.
- Reminder: overlapping multiple shapes on one `Area2D` fires `area_entered` once per pair — ensure the damage handler is idempotent per hit (the current base path releases the bullet first, so multi-shape overlap on one frame could double-count; use a per-bullet "already consumed" check if a boss uses several shapes).

## Z-Index Layers

| z_index | What                              |
|---------|-----------------------------------|
| 0       | Worldmap tiles                    |
| 3       | Worldmap buildings (garage, turret, shed, sphere, tracker, enterhere). All garage sub-sprites (body, way, roof, tank, hit/destroy overlays) are z-0 children of the garage root, ordered by scene-tree order |
| 4       | Turret item                       |
| 5       | Enemies (enemy1/2/3/4), MCapsule  |
| 7       | Vault                             |
| 8       | Vault item                        |
| 9       | Explosions, player bullets        |
| 10      | Player, enemy bullets             |

## Shaders

| Shader | Purpose |
|--------|---------|
| `camouflage.gdshader` | Enemy4 visibility control via `visibility` uniform |
| `tracker_clip.gdshader` | Progressive sprite reveal from top (also used for the garage roof clip) |
| `crossfade.gdshader` | Linear mix crossfade to a target texture (turret/shed destroyed state) |
| `gold_gradient.gdshader` | Info/pause label text effect |

## Display Configuration

- **Window size:** 2800 × 1684 pixels
- **Play area:** the full window (2800 × 1684) — fixed view, no camera scrolling (`ScreenBounds.play_size == ScreenBounds.size`)
- **Resizable:** No (fixed window)
- **Rendering:** `gl_compatibility` rendering method with 2D transform snapping to pixels enabled.

## Starfield Background (removed)

A procedurally generated starfield (`starfield.tscn` / `starfield.gd`, 200 colored stars drawn via `_draw()`) existed as an optional background but was **removed** in the cleanup — it was never instanced in `main.tscn`. It can be recovered from git history if a starfield is ever wanted again.

