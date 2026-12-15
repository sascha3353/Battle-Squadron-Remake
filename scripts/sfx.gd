extends Node

const BUS_NAME := "SFX"
const POOL_SIZE := 16
const MASTER_VOLUME := 0.25


var _players: Array[AudioStreamPlayer] = []
var _cache: Dictionary = {}
var _muted := false


func _ready() -> void:
	# Create the SFX bus if it doesn't exist
	if AudioServer.get_bus_index(BUS_NAME) == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS_NAME)
		AudioServer.set_bus_send(idx, "Master")

	set_volume(MASTER_VOLUME)

	# Honor start_muted from project settings (project.godot or user settings.cfg) on startup.
	# Setting lives under [game] section, so lookup both "start_muted" and "game/start_muted".
	var start_muted: Variant = ProjectSettings.get_setting("start_muted")
	if start_muted == null:
		start_muted = ProjectSettings.get_setting("game/start_muted")
	if start_muted != null:
		var muted_bool: bool = false
		if start_muted is bool:
			muted_bool = start_muted
		elif start_muted is String:
			muted_bool = start_muted == "true"
		elif start_muted is int:
			muted_bool = start_muted != 0
		if muted_bool:
			set_muted(true)

	# Pool of players so sounds can overlap
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = BUS_NAME
		add_child(p)
		_players.append(p)


func play(target: Variant, volume_db := 0.0, pitch := 1.0) -> void:
	var stream: AudioStream
	if target is String:
		var path: String = target
		stream = _cache.get(path)
		if stream == null:
			stream = load(path)
			_cache[path] = stream
	else:
		stream = target

	# Prefer a player that is already playing this same stream (restart it),
	# so each sound has at most one playing instance.
	var target_player: AudioStreamPlayer = null
	for p in _players:
		if p.playing and p.stream == stream:
			target_player = p
			break
	if target_player == null:
		for p in _players:
			if not p.playing:
				target_player = p
				break
	if target_player == null:
		return
	if target_player.playing:
		target_player.stop()
	target_player.stream = stream
	target_player.volume_db = volume_db
	target_player.pitch_scale = pitch
	target_player.play()


func play_random_pitch(path: String, spread := 0.1) -> void:
	play(path, 0.0, randf_range(1.0 - spread, 1.0 + spread))


func set_volume(linear: float) -> void:
	var idx := AudioServer.get_bus_index(BUS_NAME)
	AudioServer.set_bus_volume_db(idx, linear_to_db(linear))


func is_muted() -> bool:
	return _muted


func set_muted(muted: bool) -> void:
	_muted = muted
	var idx := AudioServer.get_bus_index(BUS_NAME)
	AudioServer.set_bus_mute(idx, muted)
	if not muted:
		set_volume(MASTER_VOLUME)
