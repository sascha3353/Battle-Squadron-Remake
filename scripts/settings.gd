extends Node

## Section name in project.godot where settings live.
const SECTION := "game"

## Default master volume (linear 0..1).
const DEFAULT_MASTER_VOLUME := 0.25

## Default start muted state.
const DEFAULT_START_MUTED := false

## Default collision explosions disabled state.
const DEFAULT_COLLISION_EXPLOSIONS_DISABLED := true

## Default enemy spawning off state.
const DEFAULT_START_ENEMYSPAWNING_OFF := false

## Master volume as linear 0..1, applied to the master bus.
var master_volume: float:
	get:
		return float(ProjectSettings.get_setting("%s/master_volume" % SECTION, DEFAULT_MASTER_VOLUME))
	set(value):
		ProjectSettings.set_setting("%s/master_volume" % SECTION, value)
		_apply_master_volume()

## Whether audio starts muted.
var start_muted: bool:
	get:
		return bool(ProjectSettings.get_setting("%s/start_muted" % SECTION, DEFAULT_START_MUTED))
	set(value):
		ProjectSettings.set_setting("%s/start_muted" % SECTION, value)

## Whether enemy collision explosions are disabled.
var collision_explosions_disabled: bool:
	get:
		return bool(ProjectSettings.get_setting("%s/start_collisoncheck_off" % SECTION, DEFAULT_COLLISION_EXPLOSIONS_DISABLED))
	set(value):
		ProjectSettings.set_setting("%s/start_collisoncheck_off" % SECTION, value)

## Whether enemy spawning starts disabled.
var start_enemyspawning_off: bool:
	get:
		return bool(ProjectSettings.get_setting("%s/start_enemyspawning_off" % SECTION, DEFAULT_START_ENEMYSPAWNING_OFF))
	set(value):
		ProjectSettings.set_setting("%s/start_enemyspawning_off" % SECTION, value)

func _ready() -> void:
	# Apply settings on startup.
	_apply_master_volume()
	var sfx := Sfx
	if sfx != null and start_muted:
		sfx.set_muted(true)
	EnemyBase.collision_explosions_disabled = collision_explosions_disabled
	if start_enemyspawning_off:
		GameBus.enemy_spawning_enabled = false

func _apply_master_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))

func save() -> void:
	ProjectSettings.save()
