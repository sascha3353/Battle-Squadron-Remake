extends "res://scripts/enemy_base.gd"

const SPEED := 320.0
const X_SPEED_BASE := 150.0
const X_SPEED_MAX := 360.0
const HITS_TO_KILL := 3

# Tilt animation — sprite sheet regions (enemy1_sheet.png, 235×187 per frame)
# Layout: [neutral][left1][left2][left3][right1][right2][right3]
const FRAME_SIZE := Vector2(235, 187)
const REGION_NEUTRAL := Rect2(0, 0, 235, 187)
const REGION_LEFT: Array[Rect2] = [
	Rect2(235, 0, 235, 187),
	Rect2(470, 0, 235, 187),
	Rect2(705, 0, 235, 187),
]
const REGION_RIGHT: Array[Rect2] = [
	Rect2(940, 0, 235, 187),
	Rect2(1175, 0, 235, 187),
	Rect2(1410, 0, 235, 187),
]
const TILT_TIME_1 := 0.04
const TILT_TIME_2 := 0.12
const CROSSFADE_DURATION := 0.03
const SHEET := preload("res://sprites/enemies/enemy1_sheet.png")

## Debug: print every tilt-stage change to the Output panel (F6 gameplay, not the tilt tester).
const DEBUG_TILT := false
const DEBUG_TILT_NAMES := ["NEUTRAL", "L1", "L2", "L3", "R1", "R2", "R3"]
const HIT_1 := preload("res://audio/enemy_hit_1.wav")
const EnemyFiring := preload("res://scripts/enemy_firing.gd")

## If set to a positive value, overrides the random spawn x-position.
var xpos: float = -1.0

var _has_entered := false
var _has_fired := false
var _half_width: float = 0.0
var _horizontal_direction: float = 0.0
var _velocity_x: float = 0.0

var enemy_firing: EnemyFiring

var _is_swaying := false
var _sway_phase: float = 0.0
var _sway_center_x: float = 0.0
const SWAY_AMPLITUDE := 100.0
const SWAY_SPEED := 2.5

var _tilt_time: float = 0.0
var _current_region: Rect2 = REGION_NEUTRAL
var _crossfade: CrossfadeEngine

static var _shared_shape: RectangleShape2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var sprite_front: Sprite2D = $Sprite2DFront
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	add_to_group("enemy1")

	_current_region = REGION_NEUTRAL
	sprite.region_rect = _current_region
	sprite_front.region_rect = _current_region
	_crossfade = CrossfadeEngine.new(sprite, sprite_front, CROSSFADE_DURATION)
	sprite_front.modulate.a = 0.0

	var tex_size := FRAME_SIZE * sprite.scale

	if not _shared_shape:
		_shared_shape = RectangleShape2D.new()
		_shared_shape.size = Vector2(tex_size.x * 0.6, tex_size.y * 0.6)

	collision_shape.shape = _shared_shape
	collision_shape.position = Vector2.ZERO

	_half_width = tex_size.x / 2.0
	var spawn_pos_x: float = xpos if xpos >= 0.0 else ScreenBounds.random_visible_x(_half_width)
	position = Vector2(
		spawn_pos_x,
		-50
	)

	# Centralized firing helper
	enemy_firing = EnemyFiring.new()
	enemy_firing.name = "EnemyFiring"
	enemy_firing.interval = 0.0  # single-shot mode
	add_child(enemy_firing)


func _process(delta: float) -> void:
	var player := Player.instance
	var screen_size := ScreenBounds.size

	position.y += SPEED * delta

	if player:
		var player_moved := player.last_input_x != 0.0

		if _is_swaying:
			if player_moved:
				_is_swaying = false
			else:
				_sway_phase += SWAY_SPEED * delta
				var sway_offset := sin(_sway_phase) * SWAY_AMPLITUDE
				position.x = _sway_center_x + sway_offset
				position.x = clamp(position.x, _half_width, ScreenBounds.size.x - _half_width)
				_horizontal_direction = sign(cos(_sway_phase))

		if not _is_swaying:
			var x_difference := player.position.x - position.x
			var target_velocity_x: float = clampf(x_difference * 5.0, -X_SPEED_MAX, X_SPEED_MAX)
			_velocity_x = move_toward(_velocity_x, target_velocity_x, 800.0 * delta)

			if abs(x_difference) < 2.0 and not player_moved:
				_is_swaying = true
				_sway_center_x = player.position.x
				_sway_phase = 0.0
				_horizontal_direction = sign(_velocity_x) if abs(_velocity_x) > 1.0 else 1.0
			else:
				position.x += _velocity_x * delta

			_horizontal_direction = sign(_velocity_x) if abs(_velocity_x) > 1.0 else 0.0
			position.x = clamp(position.x, _half_width, ScreenBounds.size.x - _half_width)

	# Tilt animation based on horizontal movement direction
	_update_tilt_sprite(delta)

	if not _has_entered and position.y > 0:
		_has_entered = true
		enemy_firing.timer = randf_range(0.1, 0.7)
		enemy_firing.armed = true

	if _has_entered and not _has_fired:
		enemy_firing.tick(delta)

		if enemy_firing.consume():
			_has_fired = true
			enemy_firing.fire_at_player(position + Vector2(0, 50), get_parent())

	if position.y > screen_size.y + 100:
		# Stop flashes on both tilt layers before dying
		HitFlashHelper.stop_all_flashes_on(sprite)
		HitFlashHelper.stop_all_flashes_on(sprite_front)
		queue_free()


func _update_tilt_sprite(delta: float) -> void:
	# Signed tilt accumulator sweeps toward the target depth (rate 1.6/s — the
	# original thresholds' pace but ~1.6× snappier). Reversals unwind through
	# the intermediate stages instead of jumping across the sheet.
	const TILT_SWEEP_RATE := 1.6
	var target_tilt := _horizontal_direction * TILT_TIME_2
	_tilt_time = move_toward(_tilt_time, target_tilt, TILT_SWEEP_RATE * delta)
	var abs_tilt := absf(_tilt_time)

	var target_region: Rect2 = REGION_NEUTRAL
	if abs_tilt > TILT_TIME_2 - 0.005:
		target_region = (REGION_LEFT if _tilt_time < 0.0 else REGION_RIGHT)[2]
	elif abs_tilt > TILT_TIME_1:
		target_region = (REGION_LEFT if _tilt_time < 0.0 else REGION_RIGHT)[1]
	elif abs_tilt > 0.005:
		target_region = (REGION_LEFT if _tilt_time < 0.0 else REGION_RIGHT)[0]

	if target_region != _current_region:
		if DEBUG_TILT:
			var all_regions: Array[Rect2] = [REGION_NEUTRAL]
			all_regions.append_array(REGION_LEFT)
			all_regions.append_array(REGION_RIGHT)
			var idx := all_regions.find(target_region)
			print("[tilt %.2fs] %s -> %s (tilt %.3f)" % [Time.get_ticks_msec() / 1000.0,
				DEBUG_TILT_NAMES[all_regions.find(_current_region)], DEBUG_TILT_NAMES[idx], _tilt_time])
		_crossfade.show_region(SHEET, target_region)
		_current_region = target_region


func _apply_hit_feedback() -> void:
	super._apply_hit_feedback()
	Sfx.play(HIT_1)


