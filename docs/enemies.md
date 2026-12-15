# Enemies & Spawning

Behavior and tuning reference for every enemy. Waves are data-driven — the spawner
reads `data/spawnlist.json`; there are no random waves.

## Spawn List (`data/spawnlist.json`)

Spawn entries are defined in a JSON file rather than random waves. The file structure:

```json
{
  "initial_delay": 2.0,
  "start_at": 0,
  "entries": [
    {"index": 0, "time": 0.0, "type": "enemy1", "count": 3, "delay_each": 2.0, "xpos": [100, 2300, 800]},
    {"index": 1, "time": 6.0, "type": "enemy2", "count": 4, "delay_each": 0.15, "direction": "right"},
    ...
  ]
}
```

- **`initial_delay`** — seconds before the first spawn entry becomes active.
- **`start_at`** — index of the entry to start from (for debugging). When set > 0, the elapsed time jumps to that entry's `time` value after the initial delay.
- **`entries`** — array of spawn groups. Each entry has:
  - **`time`** — seconds after the initial delay when this group should start spawning (ignored if `tile`+`ypos` are set).
  - **`tile`** — tile index whose scroll drives this group (optional; requires `ypos`).
  - **`ypos`** — px that tile must scroll down before the group starts (optional; requires `tile`).
  - **`type`** — `"enemy1"`, `"enemy2"`, `"enemy3"`, `"enemy4"`, or `"vault"`.
  - **`count`** — how many enemies to spawn (default 1). Not used for vaults.
  - **`delay_each`** — seconds between each spawn within the group.
  - **`direction`** — for enemy2: `"left"` or `"right"` (entry side).
  - **`xpos`** — array of exact x-positions for each spawned enemy (overrides random positioning). Popped from the queue in order. If omitted or exhausted, the enemy falls back to its normal random placement.

### Position-driven spawning (`tile` + `ypos`)
An entry that defines `tile` and `ypos` starts when the worldmap scroll
position reaches `(tile - 1) * tile_height + ypos` — i.e. once the tile
that corresponds to your JSON `tile` value has scrolled down by `ypos`
pixels (tiles are 2800px tall). `time` is ignored for such entries.

**Internal offset:** the JSON `tile` value is decremented by 1 internally
before the trigger calculation. So `"tile": 1` triggers off tile index 0
(`tile_00.png`), `"tile": 2` triggers off tile index 1 (`tile_01.png`),
and so on. This aligns the trigger with the tile you see entering at the
top of the screen.

**Only entries that define both `tile` and `ypos` are spawned.** Entries
that omit either field (timer-only entries) are skipped entirely — they
never trigger, regardless of `time`.

The first enemy of the group spawns immediately when the position is
reached; the remaining enemies still follow the entry's `delay_each`
timer. `ypos` does not set the sprite's on-screen position — enemies keep
their normal entry point (mostly from the top of the screen).

## Enemy 1 (`enemy1`)

- Spawns at a specified x-position (via `xpos` array in the spawn list, or random if omitted) just above the top of the screen and descends at **320 px/s**.
- Tracks the player's X position horizontally — accelerates toward the player's column up to a max horizontal speed of **360 px/s**, decelerating smoothly with `move_toward`.
- The sprite uses **2D crossfade tilt animation** with 3 left / 3 right preloaded tilt frames. Two sprite layers (`Sprite2D` + `Sprite2DFront`) crossfade between frames based on horizontal movement duration thresholds (0.04s, 0.12s).
- Fires **one aimed bullet** (directed at the player's position at fire time) after a short random delay (0.1–0.7s) once it enters the screen.
- Once its X position is within 2px of the player's and the player isn't moving, switches to a **sway state**: oscillates horizontally around the player's column using a sine wave (amplitude 100px, cycle ~2.5Hz). Exits sway if the player moves again.
- **3 hits** to destroy; flashes green (double flash via `HitFlashHelper`) on each hit — the sprite keeps using the 7-frame tilt sheet.

**Implementation note — 2D crossfade tilt animation:** Enemy1 renders its tilt animation using two 2D sprite layers (`Sprite2D` and `Sprite2DFront`) with a crossfade blend. When horizontal movement direction is sustained past time thresholds (0.04s, 0.12s), progressively more tilted frames are shown. The front sprite crossfades over the back sprite (0.025s crossfade duration). A signed tilt accumulator sweeps continuously toward the target depth (TILT_SWEEP_RATE 1.6/s), so reversals roll through all intermediate stages instead of jumping across the sheet. Tilt frames are preloaded: 3 left variants, 3 right variants. The separate `enemy1_tilt.gd` / `enemy1_tilt.tscn` is a debug SubViewport-based test scene that is **not used in gameplay**.

## Enemy 2 (`enemy2`)

- Spawns from the left or right edge of the screen in a **horizontal line formation** (4 ships per wave, spaced 180px apart), all entering at the same Y position (~200px from the top).
- Flies horizontally at **360 px/s** through a 5-state flight path:
  1. **Entering** — flies straight across toward the opposite side.
  2. **Rotating** — smoothly rotates 90° to face downward (45°/s) while continuing to move forward.
  3. **Straight Down** — flies straight down for 100px.
  4. **Rotating Again** — rotates another 90° back toward the entry side.
  5. **Exiting** — flies diagonally off-screen.
- Does **not** fire bullets.
- Destroyed by **1 hit**; no flash.
- When the **last enemy2 in a group is destroyed**, it drops a collectible **MCapsule** pickup (Nova Smart Bomb Missile). The group check accounts for simultaneous kills (multiple enemies destroyed in the same frame) by removing the dying node from the group before checking remaining count.

## Enemy 3 (`enemy3`)

- Spawns at a specified x-position (via `xpos` array, or random within left/right screen half if omitted), just above the top.
- Follows a 5-state flight path at **400 px/s**:
  1. **Descending** — flies straight down with a sine-wave horizontal sway (amplitude 100px, ~2.5Hz). Clamps to screen edges.
  2. **Rotating** — once it reaches the player's Y minus a look-ahead distance, rotates 90° left or right (away from the side it spawned on) at 45°/s, continuing forward throughout.
  3. **Flying** — flies horizontally. If there is more screen space ahead than behind ("far side"), crosses toward the center.
  4. **Rotating Again** — rotates an additional 45° in the same direction.
  5. **Diagonal** — flies diagonally off-screen.
- If spawned on the "short side" (less space ahead after the 90° turn), skips the horizontal crossing and goes straight to the extra 45° rotation.
- Fires **one aimed bullet** at the player shortly after passing Y=50.
- **3 hits** to destroy; flashes green (double flash via `HitFlashHelper`) on each hit — the sprite keeps using the 7-frame tilt sheet. (The old `enemy3_hit.png` overlay texture was removed in the cleanup — it was never wired up.)

## Enemy 4 (`enemy4`)

- A single enemy (no formation) that uses the **enemy2 sprite** (`enemy2.png`) with a **camouflage shader** for stealth effects.
- Spawns at a specified x-position (via `xpos` array, or random within left/right third of the visible screen, never the middle third).
- **Tracks the player** and moves along a **45° diagonal path** toward them: down-left if player is to the left, down-right if player is to the right.
- Smoothly rotates at **180°/s** between diagonal angles if the player moves to the other side — faster than previous versions.
- **Never moves straight down** — always maintains a diagonal trajectory (except briefly during rotation transitions).
- Moves at **400 px/s**.
- After **10 seconds**, stops tracking the player and continues on its current diagonal until off-screen.
- **Entry flash** — 4 rapid visibility blinks on spawn (camouflage shader visibility parameter, managed via `HitFlashHelper`).
- **Hit flash** — 1 blink per damage point (does not use the base class green tint; uses shader visibility blinks instead).
- **Proximity flash** — 4 rapid visibility blinks when the player is within ~245px.
- **3 hits** to destroy. Does NOT explode on player collision.

**Implementation note — camouflage shader:** Enemy4 uses `camouflage.gdshader` to control visibility via a `visibility` shader parameter. The shader renders the enemy invisible by default, with blinks triggered on entry, hits, and proximity to the player. This replaces the base class green modulate flash entirely. Blink effects are managed via `HitFlashHelper`.

## EnterHere (`enterhere`)

- A stationary worldmap object placed via `data/positions.json` (like shed/sphere). Does not move, fire, or explode.
- Blinks between **enterhere1.png** and **enterhere2.png** once at least 1/3 of its height is visible on screen.
- **5 hits** to destroy.
- On death: does **not** spawn an explosion — simply removes itself from the tree and marks its slot as killed (never respawns).
- Collision: layer 4 (enemy), mask 3 (player + player bullets).
- Vulnerability: becomes hittable once 1/3 of its height is visible (same as shed/sphere).
- Hit feedback: brief visibility blink via `HitFlashHelper`.

## Vault (`vault`)

- A rare, heavily armored enemy that spawns only via the scripted spawn list (not on a random timer). Only one vault may be active at a time. Prevents a second vault from spawning if a vault_item from a previous vault is still active. Press **V** to spawn one at x=1400 for debugging.
- Descends slowly at **130 px/s** with **step-based sideways drift**: every ~0.7s it picks a new horizontal target (±120px from current position), randomly reversing direction or continuing — but forced to reverse after 4 consecutive steps in the same direction. Horizontal movement accelerates smoothly toward the target at 200 px/s max.
- Fires bullets in a repeating cycle with 0.5s between each shot and 1.5s pause between cycles:
  - Shots use a random direction chosen from three: diagonal down-left, straight down, or diagonal down-right.
  - No direction is repeated more than twice in a row (tracked via `_last_directions` array).
  - Each bullet originates from a random valid start point (left/center/right of the vault) appropriate to the chosen direction.
- **28 hits** to destroy. On each hit, plays a rapid damage flash through vault textures (`vault_hit1`→`vault_hit2`×2→`vault_hit3`→`vault_hit4`×2) before reverting to `vault.png`.
- On death: spawns an explosion, pauses movement, displays "VAULT DESTROYED" in the info label, then drops a **vault item** pickup after the explosion finishes.
- The item fades in over 0.5s showing the **default frame**, then holds it for a visible reveal beat (~0.3s) before it starts crossfading between colored frames from the `vaultitem_sheet.png` sprite-sheet color pairs. Blinking and movement start together when the reveal ends, so the transition is one clean launch (no frozen mid-blink gap):
  - Cycle order: **yellow/white** → **red/orange** → **darkblue/lightblue** → **darkgreen/lightgreen** → repeat
  - Starting pair is random each spawn.
  - Within each pair the two textures crossfade back and forth rapidly (0.06s hold, 0.08s crossfade).
  - The pair advances each time the item bounces off a screen edge (triggered at the velocity zero-crossing — the physical peak of the bounce).
- Supports per-spawn `xpos` override via the spawn list.
- Vault item now includes a **velocity trail** (up to 8 points) drawn as a yellow line.
- The vault is **invulnerable to player contact** — `_on_player_collision` is overridden as a no-op.

**Implementation notes**

- **Damage animation**: On each hit, the vault plays a timed sequence of damage frames from the `vault_sheet.png` sprite sheet (hit1→hit2×2→hit3→hit4×2) before reverting to the neutral frame. The frame duration (`DAMAGE_FRAME_DURATION` = 0.04s) can be adjusted globally to speed up or slow down the animation.
- **Bullet system**: The vault chooses a random fire direction from three options (down-left, straight down, down-right) with the constraint that no direction repeats more than twice consecutively. Each bullet originates from a random valid start point (left/center/right of the vault) appropriate to the chosen direction. Combined with random fire direction selection, this creates varied bullet patterns.
- **Vault item visuals**: Crossfades between colored texture pairs at a set interval. The color pair cycles each time the item bounces off a screen edge. Includes a velocity trail (8-point yellow line).

## MCapsule Pickup (`mcapsule`)

- Dropped by the last enemy2 in a formation when destroyed.
- A collectible item that bounces left/right within the screen while slowly descending at **30 px/s**.
- Alternates between two textures (`mcapsule1.png` / `mcapsule2.png`) with a crossfade transition every 0.1s.
- On collection: displays "NOVA SMART BOMB MISSILE" in the info label and emits `mcapsule_collected` on the `GameBus` signal bus.
- Up to **8 collected capsules** are displayed as blue icons at the bottom-left of the screen. Capsules beyond 8 can still be collected — they just aren't shown or tracked further.
- Hitbox enlarged from 80×80 to 140×140 for easier collection.
- Uses the same crossfade-based texture switching as the vault item. The group check for "last enemy2" uses `remove_from_group` before checking the group size, correctly handling the race condition where multiple enemy2 die in the same frame (since `queue_free` does not remove nodes from groups until end of frame).

## Capsule HUD (`capsule_hud`)

- A `Control` positioned at the bottom-left of the screen showing collected MCapsule icons.
- **Starts with 3 icons pre-seeded** (intended starting loadout, like the original's smart bombs) — real pickups then add icons up to the 8 cap.
- Each collected capsule adds a blue capsule icon (`mcapsule3.png`) to a horizontal row.
- Hard-capped at **8 icons maximum** — once the row is full, further collections do not add icons.
- Uses `HBoxContainer` with constant spacing.

## Health Summary

| Enemy    | Hits to Kill | Notes                                    |
|----------|--------------|------------------------------------------|
| enemy1   | 3            | Green double flash on each hit (HitFlashHelper) |
| enemy2   | 1            | Fragile — destroyed in one hit               |
| enemy3   | 3            | Green double flash on each hit (HitFlashHelper) |
| enemy4   | 3            | Camouflage shader visibility blinks on hit |
| vault    | 28           | Cycles through 5 damage textures per hit     |
| garage   | 8 total      | Lower zone: 4 hits, upper zone: 4 hits (sequential) |
| turret   | 5            | Hit texture flash, crossfades to permanent wreck |
| shed     | 5            | Hit texture flash, crossfades to permanent wreck |
| sphere   | 5            | Blinks (sphere1/sphere2) once vulnerable, hit overlay |
| tank     | 5            | Animated treads, double-hit flash            |
| tracker  | 5            | Clip shader reveal, bullet immunity pre-vulnerability |


