![titlepic.png](images/titlepic.png)

# Battle Squadron Remake

Honoring one of the best Amiga shooters ever made, this is an attempt to re-create the orignal arcade feeling on a modern platform with hi-res graphics. Built with **Godot 4.7**.

The original is the classic Amiga game **Battle Squadron** (1989 by Cope-Com / Innerprise). Made by Martin Pedersen, Torben Bakager Larsen and Ron Klaren.

Some of this work is also based on these projects:

- https://amiga.lychesis.net/games/BattleSquadron.html
- https://github.com/olivierh59500/battlesquadron

## Features

- **Weapons** — Orange Magma Wave, Red Magnetic Torps, Blue Anti-Matter Particle Beam, Green Emerald Laser. Each one upgradeable in multiple strengths.
- **Enemies** — Bombers, fighters, gunships, tanks, strykers, turrets, mutants, and many others.
- **Levels** - Surface Overworld and 3 Inner Cores (tdb)
- **Boss Enemies** - (tbd)

## Controls

| Key         | Action                         |
|-------------|--------------------------------|
| Cursor keys | Move left/right/up/down        |
| Space       | Shoot                          |
| P           | Pause / Resume                 |
| Q           | Quit                           |
| E           | Toggle enemy spawning on/off (debug) |
| V           | Spawn vault at x=1400 (debug)  |
| F           | Spawn enemy4 (debug)           |
| C           | Toggle enemy collision explosion on/off (debug) |
| M           | Toggle mute/unmute of all game audio (debug) |
| S           | Save screenshot to ~/Downloads (debug) |
| X           | Player death (debug)   |
| F3          | Toggle DevHUD visibility (debug)             |
| + / −       | Adjust worldmap scroll speed ±100 px/s (debug) |
| 1–4         | Cycle weapon / upgrade (debug) |

## Requirements & Running

- **Godot 4.7** (or any compatible 4.x release). This project uses Godot 4-specific APIs and will not work in Godot 3.
- **Running:** Open the project in the Godot editor and press Play, or run `godot --path .` from the project root.

## Project Structure

```
BattleSquadron/
├── project.godot            # Godot 4 project configuration
├── export_presets.cfg       # Export presets (Web)
├── scenes/                  # All game scenes (main.tscn is the entry point)
├── scripts/                 # GDScript sources (entities, autoloads, bullet/weapon config, validators, helpers)
├── shaders/                 # Godot shaders (camouflage, tracker_clip, crossfade, gold gradient)
├── sprites/                 # Sprite sheets & textures (bullets, enemies, buildings, …)
├── data/                    # spawnlist.json + positions.json (game content)
├── worldmap/                # Scrolling tiles tile_00–tile_11 (+ input/ source map)
├── audio/                   # Sound effects & music
├── resources/               # Preloaded resources (gold_gradient.tres)
├── images/                  # Other images
├── tests/                   # Headless data validators (spawnlist/positions/weapons)
├── docs/                    # Detailed technical documentation (see below)
└── web/                     # Web export build output (git-ignored; rebuild via Export…)
```

## Documentation

Detailed technical documentation lives in [`docs/`](docs/):

| Document | Contents |
|----------|----------|
| [docs/enemies.md](docs/enemies.md) | Enemy behaviors (1–4, vault, MCapsule), spawn list schema, hit points |
| [docs/worldmap.md](docs/worldmap.md) | Scrolling worldmap, buildings (garage/turret/shed/sphere/tracker), `positions.json` schema |
| [docs/weapons.md](docs/weapons.md) | Weapon types & grades, volley specs, `BulletConfig`/`BulletData` reference, double damage |
| [docs/architecture.md](docs/architecture.md) | Autoloads, class inheritance, collision layers, z-index, shaders, display config |
| [docs/development.md](docs/development.md) | Dev workflow, debug features, HUD systems, performance notes |
