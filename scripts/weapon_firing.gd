class_name WeaponFiring
extends Node

## Fires a parsed weapon level definition (from WeaponLibrary) on behalf of the
## player. Data-driven replacement for the old per-weapon _fire_* functions —
## see docs/weapons.md and data/weapons.json.
##
## Lives in the tree (added as a child of the player for the duration of one
## shot) so delayed volleys always resume; removes itself when done.


## Entry point. Spawns the level's volley sequence; delayed volleys run as
## fire-and-forget coroutines (same timing model as the old code: each volley's
## delay counts from the moment of the trigger pull).
static func fire(level_def: Dictionary, player: Node2D) -> void:
	var firer: WeaponFiring = WeaponFiring.new()
	player.add_child(firer)
	firer._fire(level_def, player)


var _remaining := 0

const BULLET_ORANGE := preload("res://audio/bullet_orange.wav")
const BULLET_RED := preload("res://audio/bullet_red.wav")
const BULLET_BLUE := preload("res://audio/bullet_blue.wav")
const BULLET_GREEN := preload("res://audio/bullet_green.wav")


func _fire(level_def: Dictionary, player: Node2D) -> void:
	var snd_path := _bullet_sound_path(_first_shot_sheet_key(level_def))
	if snd_path != null:
		Sfx.play(snd_path)
	var shared_cycle_start: bool = level_def.get("shared_cycle_start", true)
	# -1 means "draw per shot" (no weapon currently uses that).
	var shared_cs := randi() % 3 if shared_cycle_start else -1
	var volleys: Array = level_def.get("volleys", [])
	_remaining = volleys.size()
	if _remaining == 0:
		queue_free()
		return
	for volley in volleys:
		var delay_ms := int(volley.get("delay_ms", 0))
		if delay_ms <= 0:
			_fire_volley(volley, shared_cs, level_def, player)
			_on_volley_done()
		else:
			_fire_volley_later(volley, shared_cs, level_def, player, delay_ms / 1000.0)


func _fire_volley_later(volley: Dictionary, shared_cs: int, level_def: Dictionary, player: Node2D, delay_s: float) -> void:
	await get_tree().create_timer(delay_s, false).timeout
	if not is_instance_valid(player) or not is_inside_tree():
		return
	_fire_volley(volley, shared_cs, level_def, player)
	_on_volley_done()


func _on_volley_done() -> void:
	_remaining -= 1
	if _remaining <= 0:
		queue_free()


func _fire_volley(volley: Dictionary, shared_cs: int, level_def: Dictionary, player: Node2D) -> void:
	# Swerve randomness is drawn once per volley and shared by the mirrored
	# pair (matches the old per-volley draws).
	var swerve: Dictionary = volley.get("swerve", {})
	var amp := _pick(swerve, "amplitude_choices")
	var freq := _pick(swerve, "frequency_choices")
	var soff := _pick(swerve, "start_offset_choices")
	var cycle_offset := float(volley.get("cycle_time_offset_ms", volley.get("delay_ms", 0))) / 1000.0

	for shot in volley.get("shots", []):
		var mirror: bool = shot.get("mirror", false)
		for i in ([-1, 1] if mirror else [0]):
			var sheet_key: String = str(shot.get("sheet", ""))
			if i > 0 and shot.has("sheet_mirrored"):
				sheet_key = str(shot["sheet_mirrored"])
			var sheet: Array = WeaponLibrary.SHEETS.get(sheet_key, [])
			if sheet.is_empty():
				push_error("WeaponFiring: unknown sheet '%s'" % sheet_key)
				continue

			var cfg := BulletConfig.BulletData.new()
			cfg.sheet = sheet[0]
			cfg.frame_size = sheet[1]
			var w := int(sheet[1].x)
			cfg.region_x_cycle = [0, w, w * 2, 0]
			var sc: Array = shot.get("scale", [1.0, 1.0])
			cfg.scale = Vector2(float(sc[0]), float(sc[1]))
			cfg.speed = float(shot.get("speed", level_def.get("speed", 0.0)))
			cfg.cycle_start = shared_cs if shared_cs >= 0 else randi() % 3
			cfg.cycle_time_offset = cycle_offset
			if shot.has("double_damage"):
				cfg.double_damage = bool(shot["double_damage"])

			var angle := float(shot.get("angle_deg", 0.0))
			var r := angle * float(i) * PI / 180.0
			if str(shot.get("aim", "up")) == "down":
				# Downward with slight outward spread (vertical mirror).
				cfg.direction = Vector2(sin(r), cos(r)).normalized()
			elif shot.has("angle_deg"):
				cfg.direction = Vector2(sin(r), -cos(r)).normalized()

			if not swerve.is_empty():
				cfg.swerve_phase = float(i)
				cfg.swerve_amplitude = amp
				cfg.swerve_frequency = freq
				cfg.swerve_start_offset = soff

			var offset_x := float(shot.get("offset_x", 0.0))
			if mirror:
				offset_x *= float(i)
			var offset := Vector2(offset_x, float(shot.get("offset_y", -160.0)))
			ObjectPool.spawn_player_bullet(player.get_parent(), player.position + offset, cfg)


func _first_shot_sheet_key(level_def: Dictionary) -> String:
	var volleys: Array = level_def.get("volleys", [])
	if volleys.is_empty():
		return ""
	var shots: Array = volleys[0].get("shots", [])
	if shots.is_empty():
		return ""
	return str(shots[0].get("sheet", ""))


func _bullet_sound_path(sheet_key: String) -> AudioStream:
	var key := str(sheet_key)
	if key.begins_with("ORANGE"):
		return BULLET_ORANGE
	if key.begins_with("RED"):
		return BULLET_RED
	if key.begins_with("BLUE"):
		return BULLET_BLUE
	if key.begins_with("GREEN"):
		return BULLET_GREEN
	return null


static func _pick(choices: Dictionary, key: String) -> float:
	var arr: Variant = choices.get(key, [])
	if not (arr is Array) or arr.is_empty():
		return 0.0
	return float(arr[randi() % arr.size()])