extends Node

const BUS_NAME := "SFX"
const POOL_SIZE := 16
const MASTER_VOLUME := 0.25

# All SFX are preloaded at startup to avoid main-thread hitches on first
# playback during gameplay. Audio files are short sound effects (not music),
# so the upfront memory cost is negligible.
const ALERT_04 := preload("res://audio/_alert_04.wav")
const EXTRA_LIFE := preload("res://audio/_extra_life_?.wav")
const SFX_10 := preload("res://audio/_sfx_10.wav")
const BULLET_BLUE := preload("res://audio/bullet_blue.wav")
const BULLET_GREEN := preload("res://audio/bullet_green.wav")
const BULLET_ORANGE := preload("res://audio/bullet_orange.wav")
const BULLET_RED := preload("res://audio/bullet_red.wav")
const ENEMY_HIT_1 := preload("res://audio/enemy_hit_1.wav")
const ENEMY_HIT_2 := preload("res://audio/enemy_hit_2.wav")
const ENEMY_HIT_3 := preload("res://audio/enemy_hit_3.wav")
const ENEMY_HIT_4 := preload("res://audio/enemy_hit_4.wav")
const ENEMY_HIT_5 := preload("res://audio/enemy_hit_5.wav")
const ENEMY_ROCKET := preload("res://audio/enemy_rocket.wav")
const ENEMY_SOUND_1 := preload("res://audio/enemy_sound_1.wav")
const ENEMY_SOUND_2 := preload("res://audio/enemy_sound_2.wav")
const EXPLOSION_1 := preload("res://audio/explosion_1.wav")
const EXPLOSION_2 := preload("res://audio/explosion_2.wav")
const EXPLOSION_3 := preload("res://audio/explosion_3.wav")
const GAME_OVER := preload("res://audio/game_over.wav")
const LEVEL_ENTER := preload("res://audio/level_enter.wav")
const LEVEL_LEAVE := preload("res://audio/level_leave.wav")
const MCAPSULE := preload("res://audio/mcapsule.wav")
const NOVA_BOMB := preload("res://audio/nova_bomb.wav")
const PLAYER_DEATH := preload("res://audio/player_death.wav")
const VAULT_ITEM := preload("res://audio/vault_item.wav")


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

	# Honor master_volume and start_muted from Settings autoload.
	var settings := Settings
	if settings != null:
		set_volume(settings.master_volume)
		if settings.start_muted:
			set_muted(true)
	else:
		set_volume(MASTER_VOLUME)

	# Pool of players so sounds can overlap
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = BUS_NAME
		add_child(p)
		_players.append(p)

	# Pre-populate the cache so string-path play() calls never hit disk.
	_cache["res://audio/_alert_04.wav"] = ALERT_04
	_cache["res://audio/_extra_life_?.wav"] = EXTRA_LIFE
	_cache["res://audio/_sfx_10.wav"] = SFX_10
	_cache["res://audio/bullet_blue.wav"] = BULLET_BLUE
	_cache["res://audio/bullet_green.wav"] = BULLET_GREEN
	_cache["res://audio/bullet_orange.wav"] = BULLET_ORANGE
	_cache["res://audio/bullet_red.wav"] = BULLET_RED
	_cache["res://audio/enemy_hit_1.wav"] = ENEMY_HIT_1
	_cache["res://audio/enemy_hit_2.wav"] = ENEMY_HIT_2
	_cache["res://audio/enemy_hit_3.wav"] = ENEMY_HIT_3
	_cache["res://audio/enemy_hit_4.wav"] = ENEMY_HIT_4
	_cache["res://audio/enemy_hit_5.wav"] = ENEMY_HIT_5
	_cache["res://audio/enemy_rocket.wav"] = ENEMY_ROCKET
	_cache["res://audio/enemy_sound_1.wav"] = ENEMY_SOUND_1
	_cache["res://audio/enemy_sound_2.wav"] = ENEMY_SOUND_2
	_cache["res://audio/explosion_1.wav"] = EXPLOSION_1
	_cache["res://audio/explosion_2.wav"] = EXPLOSION_2
	_cache["res://audio/explosion_3.wav"] = EXPLOSION_3
	_cache["res://audio/game_over.wav"] = GAME_OVER
	_cache["res://audio/level_enter.wav"] = LEVEL_ENTER
	_cache["res://audio/level_leave.wav"] = LEVEL_LEAVE
	_cache["res://audio/mcapsule.wav"] = MCAPSULE
	_cache["res://audio/nova_bomb.wav"] = NOVA_BOMB
	_cache["res://audio/player_death.wav"] = PLAYER_DEATH
	_cache["res://audio/vault_item.wav"] = VAULT_ITEM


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
