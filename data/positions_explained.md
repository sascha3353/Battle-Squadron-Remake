# positions_explained.md

Additional human-readable explanations for `data/positions.json`.

This file is **not read by the game** — it exists only for documentation.
Edit freely; changes here have no effect on gameplay.

## File format

`data/positions.json` defines object placements on the worldmap. Each entry
in the top-level `objects` array represents one worldmap object (turret,
shed, sphere, tracker, garage, or enterhere).

## Property reference

| Property | Type | Meaning |
|----------|------|---------|
| `tile` | int | Tile index (0–11) that this object belongs to |
| `sprite` | string | Object type: `turret`, `shed`, `sphere`, `tracker`, `enterhere`, or `garage0`–`garage5` |
| `x` | number | X position in pixels within the tile |
| `y` | number | Y position in pixels within the tile |
| `actionpos` | number | Pixels scrolled (screen height = 1684px) before the action starts: garage roof slide, or tracker move start |
| `transition` | bool | Optional; the spawn window starts one tile earlier than normal |
| `disty` | number | Tracker vertical travel in px (positive = down, negative = up) |
| `distx` | number | Tracker horizontal travel in px (positive = right, negative = left) |
| `stopat` | number | Optional fraction of the path (0–1) at which the tracker pauses for 1 second |
| `hide_at_start` | bool | Optional (default true); tracker starts hidden at entry |
| `hide_at_dest` | bool | Optional (default true); tracker hides at its destination |
| `return` | bool | Optional; tracker moves back to its origin after reaching the destination |

## File-level properties

| Property | Type | Meaning |
|----------|------|---------|
| `start_offset` | number | Pre-scrolled pixels at start; the map begins scrolled by this amount |
| `objects` | array | Top-level array of object placements |

## Notes

- `garage0` is decorative only: body sprite, no roof, tank, or hitboxes.
- Garages 1–5 have a roof slide triggered at `actionpos` pixels scrolled.
- Trackers require at least one of `disty`/`distx` to be non-zero.
- Tracker `actionpos` must be in (0–1] fraction of screen height.
- Destroyed objects are tracked by slot key and never respawn.
