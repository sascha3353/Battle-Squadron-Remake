# Weapons & Bullets

> **Data source:** all volley patterns below are defined in `data/weapons.json`
> (loaded by `scripts/weapon_library.gd`, fired by `scripts/weapon_firing.gd`).
> Edit the JSON — not `player.gd` — when tuning weapons. Validate after editing:
> `godot --headless -s tests/validate_weapons.gd`

## Player Bullets

- **Player bullets** are pooled for reuse via `ObjectPool`. Each bullet can have its own texture, speed, direction, scale, texture cycling, and swerve behavior.
- The active weapon changes when the player picks up a vault item. Collecting a **second vault item of the same color** upgrades that weapon to the next grade (up to **Grade 6**, internally grades 0–5). The weapon name and grade are shown briefly via the info label.
- Default weapon on game start is **ORANGE MAGMA WAVE (Grade 1)** (internally grade 0).
- All weapon sprite sheets and frame sizes are defined in the `BulletConfig` autoload; texture cycling (0.08s per frame, normal → dark → light → normal) and the random starting frame (`cycle_start`) are handled by `bullet.gd`. Volleys within one shot share colors via `cycle_time_offset`.
- Fire interval scales with weapon grade: 0.1s → 0.15s → 0.2s → 0.25s → 0.3s → 0.35s (grades 0→5).

## Weapon Types and Bullet Grades

**ORANGE MAGMA WAVE** (yellow / white vault item)
- Bullet grade 1 (base): Uses `bullet_orange_sheet.png` with dark/light texture cycling. Fires 2 parallel bullets 40px apart, straight up at 2400 px/s (full frame scale). Cycle: normal→dark→light→normal every 0.08s.
- Bullet grade 2: Uses `bullet_orange_big_sheet.png` at 71% of the big frame. Same 2-bullet pattern at 2800 px/s. Adds a swerve effect: bullets follow a sinusoidal `(1-cos(t))/2` outward curve that never crosses the vertical center axis. Amplitude randomly 40 or 80px, frequency randomly 30/35/40 rad/s, with a random start offset in the cycle (0.6 or 1.0). Left/right bullets mirror each other.
- Bullet grade 3: Same as grade 1, but the big bullets now deal **double damage** + a second volley at 80ms: 2 small `bullet_orange_sheet.png` bullets straight up, 110px apart. Color flashes synced between volleys.
- Bullet grade 4: Uses `bullet_orange_orb_sheet.png` sprites with the dedicated orb texture cycle. Fires 2 volleys of 2 orb bullets each, 100ms apart. Volley 1: bullets swerve outward with a 6° angle. Volley 2 (+100ms): bullets fly straight at 6° outward angle (no swerve). Both volleys deal **double damage**.
- Bullet grade 5: 3 volleys, 90ms and 170ms delays. Volley 1: 2 big `bullet_orange_big_sheet.png` bullets (full scale) swerving with 6° angle, **double damage**. Volley 2 (+90ms): 2 orb bullets at 12° angle. Volley 3 (+170ms): 2 orb bullets straight up. All orb bullets deal **double damage**.
- Bullet grade 6 (max): 3 volleys, 90ms and 170ms delays. All volleys fire 2 big `bullet_orange_big_sheet.png` bullets (full scale), **double damage**. Volley 1: bullets swerve outward with 6° angle. Volley 2 (+90ms): bullets fly at 16° angle (no swerve). Volley 3 (+170ms): bullets fly straight at 6° outward angle (no swerve).

**RED MAGNETIC TORPS** (red / orange vault item)
- Bullet grade 1: Fires 2 bullets at ±10° angle, x-offset ±30, straight up at 2400 px/s.
- Bullet grade 2 (base): Uses `bullet_red_sheet.png` with dark/light texture cycling (normal frame is pre-scaled to 68% of the big frame). Fires 4 bullets in 2 staggered volleys at 2400 px/s. Volley 1 (instant): 2 bullets at ±10° angle, x-offset ±30. Volley 2 (+45ms): 2 bullets at ±30° angle, x-offset ±80. Cycle: normal→dark→light→normal every 0.08s.
- Bullet grade 3: 6 bullets in 3 volleys at 2600 px/s. Volley 1 (instant): 2 bullets at ±8° angle, x-offset ±30. Volley 2 (+20ms): 2 bullets at ±25° angle, x-offset ±55. Volley 3 (+50ms): 2 bullets at ±40° angle, x-offset ±80.
- Bullet grade 4: Same 3 volleys, but volley 1 uses big bullets (full big-frame scale) — **double damage**. Volleys 2 and 3 remain normal scale. All color flashes synced. Speed 2800 px/s.
- Bullet grade 5: Same 3 volleys, but volleys 1 AND 2 use big bullets — **double damage** on 4 bullets. Volley 3 remains normal scale. Speed 3000 px/s.
- Bullet grade 6 (max): All 3 volleys use big bullets — **double damage** on all 6 bullets. Speed increased to 3200 px/s.

**BLUE ANTI-MATTER PARTICLE BEAM** (darkblue / lightblue vault item)
- Bullet grade 1: Uses `bullet_blue_sheet.png` with dark/light texture cycling. Fires 2 bullets straight up at x-offset ±50 at 2400 px/s — bullets at scale [0.6, 0.7]. Cycle: normal→dark→light→normal every 0.08s.
- Bullet grade 2 (base): Uses `bullet_blue_sheet.png` with dark/light texture cycling. Fires 2 bullets at 2400 px/s (full frame scale). Bullets have a slight outward angle spread: left at -6° (x-offset -50), right at +6° (x-offset +50). Cycle: normal→dark→light→normal every 0.08s.
- Bullet grade 3: Uses `bullet_blue_big_sheet.png`. Fires 2 larger bullets straight up with no angle at 2600 px/s. Spawned 70px apart and 195px above the player. **Double damage**. Same texture cycling.
- Bullet grade 4: Same 2 big bullets forward (grade 2 style, double damage) + 2 small `bullet_blue_sheet.png` bullets backward (spawned below the player at +160px Y), direction reversed (moves downward), sprite vertically mirrored via negative Y scale, same ±6° outward drift as grade 1.
- Bullet grade 5: 2 big `bullet_blue_big_sheet.png` bullets forward at ±6° angle (double damage) + 2 small `bullet_blue_sheet.png` bullets backward at ±6° angle (vertically mirrored) + 1 small forward bullet delayed by 100ms.
- Bullet grade 6 (max): 2 big forward at ±6° (double damage) + 1 small forward delayed by 100ms + 2 big backward at ±6° (double damage, vertically mirrored) + 1 small backward delayed by 100ms.

**GREEN EMERALD LASER** (darkgreen / lightgreen vault item)
- Bullet grade 1 (base): Uses `bullet_green_left_sheet.png` / `bullet_green_right_sheet.png`. Fires 2 bullets left+right at 65ms. Full frame scale. Speed 2800 px/s.
- Bullet grade 2 (base): Uses `bullet_green_middle_sheet.png` for the center bullet, `bullet_green_left_sheet.png` and `bullet_green_right_sheet.png` for the sides. Fires 3 bullets: middle instantly, then left+right at 65ms. Full frame scale. Speed 2800 px/s. Color flash cycles via dark/light variants (left, middle, right each have their own cycle).
- Bullet grade 3: Middle `bullet_green_middle_sheet.png` instantly, then again at 70ms, then left+right `bullet_green_left_sheet.png` / `bullet_green_right_sheet.png` at 135ms. Color flashes synced across all 3 volleys.
- Bullet grade 4: 3 volleys. Volley 1 (instant): 2 big `bullet_green_big_sheet.png` bullets at ±6° outward angle, **double damage**. Volley 2 (+72ms): 1 middle `bullet_green_middle_sheet.png`. Volley 3 (+141ms): left+right `bullet_green_left_sheet.png` / `bullet_green_right_sheet.png`. All color flashes synced.
- Bullet grade 5: 3 volleys of 2 big `bullet_green_big_sheet.png` bullets each, all straight up, 70ms and 140ms delays. Angles increase per volley: 0°, 5°, 10° outward spread. **Double damage**.
- Bullet grade 6 (max): 3 volleys straight up, 90ms and 160ms delays. Volley 1: 2 bigger `bullet_green_bigger_sheet.png` bullets, **double damage**. Volley 2: 2 big `bullet_green_big_sheet.png` bullets. Volley 3: 2 big `bullet_green_big_sheet.png` bullets.

## Double Damage

Big bullets across several weapons deal **2 hits** per shot instead of 1. The `double_damage` flag is set per bullet and checked by `enemy_base.gd` when applying damage:
- Orange big bullets (grade 2+), orange orb bullets (grade 3+)
- Red big bullets (grade 3+, first volleys)
- Blue big bullets (grade 3+ forward volley)
- Green big bullets (grade 4+ volleys)

## Enemy Bullets

- **Enemy bullets** travel in a set direction at fire time. They cycle through a 5-frame sheet in a 7-step sequence (default→green1→green2→default→white1→white2→default) with a 160ms interval for a pulsing visual effect. Bullets stay invisible for the first **100px** of travel (monitoring is also disabled until then).

## Explosions

- Enemies (and the vault) spawn a brief 8-frame explosion animation when destroyed. Explosion instances are pooled for reuse.

## BulletConfig Reference

- An autoload singleton providing centralized bullet sprite-sheet constants and a `BulletData` parameter object class.
- Every weapon variant has a **3-frame sprite-sheet strip** (normal → dark → light) plus a matching frame-size constant: `ORANGE_SHEET`/`ORANGE_BIG_SHEET`/`ORANGE_ORB_SHEET`, `RED_SHEET`, `BLUE_SHEET`/`BLUE_BIG_SHEET`, `GREEN_MID_SHEET`/`GREEN_LEFT_SHEET`/`GREEN_RIGHT_SHEET`/`GREEN_BIG_SHEET`/`GREEN_BIGGER_SHEET` (with `*_FRAME` sizes). The sheets are pre-scaled, so per-bullet `scale` stays at ~1.0 (big orange at grades 2–3 uses 0.71).
- The cycle order is `region_x_cycle = [0, w, 2w, 0]` (normal → dark → light → normal), cycled every 0.08s by `bullet.gd`.
- `BulletData` is a `RefCounted` class with per-bullet parameters: `sheet`, `frame_size`, `region_x_cycle`, `direction`, `speed`, `scale`, `cycle_start`, `cycle_time_offset`, `double_damage`, and swerve properties (`swerve_phase`, `swerve_start_offset`, `swerve_amplitude`, `swerve_frequency`).
- Use `BulletConfig.make_cycle(sheet, frame_size)` for a pre-configured `BulletData`, or `BulletConfig.BulletData.new()` from any script.

### Implementation notes

- **Bullet direction & speed**: Bullets support per-instance direction and speed via the `activate()` method, enabling spread patterns and variable-speed weapons.
- **Red weapon spread**: The RED MAGNETIC TORPS weapon fires 4–6 bullets in staggered volleys with increasing spread angles.
- **Orange swerve**: Orange grade 2+ bullets use a `(1 - cos(t)) / 2` curve for a smooth outward motion that never crosses the vertical center axis. Random amplitude per bullet (40px or 80px), mirroring between left and right bullets.
- **Weapon upgrades**: Collecting a vault item of the same color as the current weapon upgrades it (up to Grade 6, internally grades 0–5). The `_weapon_grades` array tracks the grade per weapon type (0-indexed). Fire rate decreases as grade increases (0.1s→0.35s). Debug keys (1–4) cycle through grades on repeated presses.
