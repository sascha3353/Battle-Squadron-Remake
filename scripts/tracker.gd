extends "res://scripts/enemy_base.gd"

const HITS_TO_KILL := 5

# Constant travel speed regardless of path length (px/s).
const MOVE_SPEED := 200.0

const TRACKER_TEX_1 := preload("res://sprites/tracker/tracker1.png")
const TRACKER_TEX_2 := preload("res://sprites/tracker/tracker2.png")
const CLIP_SHADER := preload("res://shaders/tracker_clip.gdshader")
const HIT_3 := preload("res://audio/enemy_hit_3.wav")
const EnemyFiring := preload("res://scripts/enemy_firing.gd")

@onready var sprite: Sprite2D = $Sprite2D
@onready var fire_sprite: Sprite2D = $Sprite2D/TrackerFire
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _sprite_height: float = 0.0
var _sprite_width: float = 0.0
var _has_entered_screen: bool = false
var _clip_in_done: bool = false
var _destroyed: bool = false

var _alt_texture_timer: float = 0.0
var _prefire_triggered: bool = false

var enemy_firing: EnemyFiring

var _disty: float = 0.0
var _distx: float = 0.0
var _move_speed: float = 0.0
var _move_offset := Vector2.ZERO  # current displacement from the spawn footprint (x, y)
var _move_started: bool = false
var _actionpos: float = 0.0
var _at_destination: bool = false

var _return: bool = false
var _returning: bool = false
var _return_waiting: bool = false
var _return_wait_timer: float = 0.0
const RETURN_WAIT_DURATION := 1.5
var _hide_at_start := true
var _hide_at_dest := true
var _target_offset: Vector2 = Vector2.ZERO
var _stopat: float = 0.0
var _stopat_reached: bool = false
var _pausing: bool = false
var _pause_timer: float = 0.0
const PAUSE_DURATION := 1.0

var _clip_material: ShaderMaterial = null


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	# Damage is gated on scroll visibility: bullets pass through until 1/3 of
	# the sprite is visible (latched manually in _process via the shared ratio).
	_visibility_gated = true
	add_to_group("tracker")
	_disty = get_meta("disty", 0.0)
	_distx = get_meta("distx", 0.0)
	_actionpos = get_meta("actionpos", 0.0)
	_stopat = get_meta("stopat", 0.0)
	_hide_at_start = get_meta("hide_at_start", true)
	_hide_at_dest = get_meta("hide_at_dest", true)
	_return = get_meta("return", false)
	# _disty/_distx never change after _ready, so cache the derived constants
	# instead of recomputing them every frame while moving.
	# Travel speed: constant px/s regardless of path length. A longer path
	# simply takes longer to complete; distance only affects travel time.
	_move_speed = MOVE_SPEED
	_target_offset = Vector2(_distx, _disty)

	var sprite_size := sprite.texture.get_size() * sprite.scale
	_sprite_height = sprite_size.y
	_sprite_width = sprite_size.x
	collision_shape.shape = RectangleShape2D.new()
	collision_shape.shape.size = Vector2(sprite_size.x * 0.7, sprite_size.y * 0.7)
	_update_visual_offset()

	_clip_material = ShaderMaterial.new()
	_clip_material.shader = CLIP_SHADER
	_clip_material.set_shader_parameter("sprite_size", sprite_size)
	_clip_material.set_shader_parameter("move_offset_y", 0.0)
	_clip_material.set_shader_parameter("clip_enabled", _hide_at_start)
	_clip_material.set_shader_parameter("clip_at_dest", _hide_at_dest)
	_clip_material.set_shader_parameter("dest_offset_x", _distx)
	_clip_material.set_shader_parameter("dest_offset_y", _disty)
	sprite.material = _clip_material

	sprite.visible = true
	collision_shape.disabled = true
	if is_instance_valid(fire_sprite):
		fire_sprite.self_modulate.a = 0.0

	# Centralized firing helper
	enemy_firing = EnemyFiring.new()
	enemy_firing.name = "EnemyFiring"
	enemy_firing.interval = 2.0
	enemy_firing.hide_distance = 40.0
	add_child(enemy_firing)


func _process(delta: float) -> void:
	if _destroyed:
		return

	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 200 or position.y < -200:
		if not has_meta("worldmap_tracker"):
			queue_free()

	# The sprite slides out from under the fixed clip footprint, so measure
	# visibility against the sprite's global position. Fires only while the
	# sprite is at least partially on screen.
	var visibility_ratio := visible_height_ratio(sprite.global_position.y, _sprite_height, screen_size.y)
	if visibility_ratio >= VISIBILITY_VULNERABLE_RATIO and not _is_vulnerable:
		_is_vulnerable = true

	if not _move_started:
		# Trigger move when sprite top reaches actionpos screen Y coordinate
		# (object enters from screen top and travels down). When hidden at
		# start, subtract one sprite height so the clip reveal completes
		# right at actionpos instead of actionpos + reveal distance.
		var threshold := _actionpos - (_sprite_height if _hide_at_start else 0.0)
		if position.y >= threshold:
			_move_started = true
			set_meta("move_started", true)
			collision_shape.disabled = false

	var path_length := _target_offset.length()

	if _move_started and not _at_destination:
		if not is_equal_approx(_move_offset.distance_to(_target_offset), 0.0):
			var should_move := true
			if _stopat > 0.0 and not _stopat_reached:
				# Progress = distance already traveled from the spawn footprint
				# over the total path length (works for vertical, horizontal
				# and diagonal travel alike).
				var progress := _move_offset.length() / path_length if path_length > 0.0 else 1.0
				if progress >= _stopat and not _pausing:
					_pausing = true
					_pause_timer = PAUSE_DURATION

				if _pausing:
					_pause_timer -= delta
					if _pause_timer <= 0.0:
						_pausing = false
						_stopat_reached = true
					should_move = false

			if should_move:
				var step: float = _move_speed * delta
				_move_offset = _move_offset.move_toward(_target_offset, step)
				_update_visual_offset()
		else:
			# Reached the current target (destination or origin on return).
			if _return_waiting:
				_return_wait_timer -= delta
				if _return_wait_timer <= 0.0:
					_return_waiting = false
					_returning = true
					_target_offset = Vector2.ZERO  # head back to the spawn footprint
					# reappear for return journey: visible during travel,
					# origin-footprint clip will hide tracker at origin
					sprite.visible = true
					collision_shape.disabled = false
					_clip_material.set_shader_parameter("clip_enabled", _hide_at_start)
					_clip_material.set_shader_parameter("clip_at_dest", false)
			elif _return and not _returning:
				_return_waiting = true
				_return_wait_timer = RETURN_WAIT_DURATION
				# visibility at destination during wait is controlled by
				# hide_at_dest
				if _hide_at_dest:
					sprite.visible = false
					collision_shape.disabled = true
				_clip_material.set_shader_parameter("clip_enabled", false)
				_clip_material.set_shader_parameter("clip_at_dest", _hide_at_dest)
			elif _returning:
				# Arrived back at origin.
				_at_destination = true
				if _hide_at_start:
					sprite.visible = false
					collision_shape.disabled = true
				# origin-footprint clip hides tracker as it arrives at origin
				_clip_material.set_shader_parameter("clip_enabled", _hide_at_start)
				_clip_material.set_shader_parameter("clip_at_dest", false)
			else:
				# Arrived at destination.
				_at_destination = true
				if _hide_at_dest:
					sprite.visible = false
					collision_shape.disabled = true
				_clip_material.set_shader_parameter("clip_enabled", false)
				_clip_material.set_shader_parameter("clip_at_dest", _hide_at_dest)

	if _alt_texture_timer > 0.0:
		_alt_texture_timer -= delta
		if _alt_texture_timer <= 0.0:
			sprite.texture = TRACKER_TEX_1
			_alt_texture_timer = 0.0

	var player := Player.instance
	var remaining := _move_offset.distance_to(_target_offset)
	var is_deployed := _move_started and not _returning and not _at_destination and sprite.visible
	var is_clipping_out := _hide_at_dest and remaining < _sprite_height
	var is_clipping_in: bool = _hide_at_start and (
		(not is_equal_approx(_move_offset.y, 0.0) and abs(_move_offset.y) < _sprite_height) or
		(not is_equal_approx(_move_offset.x, 0.0) and abs(_move_offset.x) < _sprite_width) or
		is_equal_approx(_move_offset.length(), 0.0)
	)
	if is_deployed and not is_clipping_out and not is_clipping_in and visibility_ratio > 0.0 and is_instance_valid(player) and GameBus.enemy_spawning_enabled:
		if not _has_entered_screen:
			_has_entered_screen = true
			enemy_firing.armed = true

		if not _clip_in_done:
			_clip_in_done = true
			enemy_firing.fire_immediately()

		enemy_firing.tick(delta)

		# Prefire texture swap (happens just before the shot)
		if enemy_firing.time_left() <= 0.01 and not _prefire_triggered:
			_prefire_triggered = true
			sprite.texture = TRACKER_TEX_2

		if enemy_firing.consume():
			_prefire_triggered = false
			_alt_texture_timer = 0.4
			enemy_firing.fire_at_player(sprite.global_position + Vector2(119.0, 172.0), get_parent())


func _update_visual_offset() -> void:
	sprite.position = Vector2(_move_offset.x, _move_offset.y)
	collision_shape.position = Vector2(
		_sprite_width * 0.5 + _move_offset.x,
		_sprite_height * 0.5 + _move_offset.y
	)
	if _clip_material != null:
		_clip_material.set_shader_parameter("move_offset_x", _move_offset.x)
		_clip_material.set_shader_parameter("move_offset_y", _move_offset.y)


func _apply_hit_feedback() -> void:
	super._apply_hit_feedback()
	Sfx.play(HIT_3)


func _on_killed() -> void:
	_destroyed = true
	var worldmap := get_parent()
	if worldmap != null and worldmap.has_method("mark_tracker_slot_killed"):
		worldmap.mark_tracker_slot_killed(get_meta("sprite_type", "tracker"), get_meta("slot_key", ""))
	HitFlashHelper.stop_all_flashes_on(_sprite_2d)
	var explosion_center := position + Vector2(
		_sprite_width * 0.5 + _move_offset.x,
		_sprite_height * 0.5 + _move_offset.y
	)
	Sfx.play(EXPLOSION_1)
	ObjectPool.spawn_explosion(get_parent(), explosion_center, 0.8)
	queue_free()


func is_destroyed() -> bool:
	return _destroyed

