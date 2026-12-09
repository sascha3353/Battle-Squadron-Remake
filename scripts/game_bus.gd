extends Node

## Event bus for decoupled cross-node communication.
##
## Currently carries:
##  - mcapsule_collected: emitted by mcapsule.gd on pickup, consumed by
##    capsule_hud.gd to update the HUD icons.
##  - enemy_spawning_enabled: global fire-gate for fixed targets (turret,
##    tracker, tank). Toggled by enemy_spawner.gd with the E debug key.
##
## Ground rule: add a GameBus signal ONLY when a second, unrelated consumer
## appears (e.g. a stats tracker also listening for pickups). Direct
## references are intentional for 1-to-1 relationships — Player.instance /
## InfoLabel.* statics, and worldmap mark_*_slot_killed callbacks from
## worldmap children — do not signal-ify them preemptively.

signal mcapsule_collected

## When false, fixed targets (turrets, garage tanks) should stop firing.
## Set by enemy_spawner.gd when enemy spawning is toggled with the E key.
static var enemy_spawning_enabled: bool = true
