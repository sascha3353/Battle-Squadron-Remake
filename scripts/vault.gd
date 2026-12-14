extends "res://scripts/enemy_base.gd"

const SPEED := 140.0
const STEP_SIZE := 120.0
const STEP_INTERVAL := 0.7
const MAX_SAME_DIR := 4
const HITS_TO_KILL := 28
const DAMAGE_FRAME_DURATION := 0.04
const DAMAGE_SEQUENCE: Array[int] = [1, 2, 2, 3, 4, 4]
const DAMAGE_DURATION: float = DAMAGE_FRAME_DURATION
const X_SPEED := 80.0
const X_ACCEL := 200.0

## If set to a positive value, overrides the random spawn x-position.
var xpos: float = -1.0

const VAULT_ITEM_SCENE := preload("res://scenes/vault_item.tscn")
const HIT_1 := preload("res://audio/enemy_hit_1.wav")

const DIRECTIONS: Array[Vector2] = [
	Vector2(-0.70710678, 0.70710678),  # down-left (normalized)
	Vector2(0.0, 1.0),                 # straight down
	Vector2(0.70710678, 0.70710678),   # down-right (normalized)
]

# Start point offsets relative to vault center (fraction of half-width)
const START_OFFSETS: Array[float] = [-0.6, 0.0, 0.6]

# Valid start point indices per direction index:
#   0 (down-left)  -> left(0) or center(1)
#   1 (straight)   -> left(0), center(1), or right(2)
#   2 (down-right) -> center(1) or right(2)
const START_OPTIONS: Array[Array] = [
	[0, 1],
	[0, 1, 2],
	[1, 2],
]

var _half_width: float = 0.0
var _step_timer: float = 0.0
var _direction: int = 1
var _same_dir_count: int = 0
var _target_x: float = 0.0
var _x_velocity: float = 0.0

var _has_entered_screen := false
var _last_directions: Array[int] = [-1, -1]
var _shoot_timer: float = 0.0
var _shoot_step: int = 0

var _damage_active := false
var _damage_index: int = 0
var _damage_timer: float = 0.0

var _dying := false
var _fade_timer: float = 0.0
const FADE_DURATION := 0.5
var _fade_explosion: Node2D = null
var _vault_item: Node2D = null

# Sprite sheet regions (vault_sheet.png, 235×300 per frame)
# Layout: [vault][hit1][hit2][hit3][hit4]
const FRAME_SIZE := Vector2(235, 300)
const REGION_X: Array[int] = [0, 235, 470, 705, 940]

static var _shared_shape: RectangleShape2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	add_to_group("vault")

	if not _shared_shape:
		_shared_shape = RectangleShape2D.new()
		_shared_shape.size = Vector2(FRAME_SIZE.x * 0.6, FRAME_SIZE.y * 0.6)

	collision_shape.shape = _shared_shape
	collision_shape.position = Vector2.ZERO

	_half_width = FRAME_SIZE.x * sprite.scale.x / 2.0

	var screen_size := ScreenBounds.size
	var visible_left := ScreenBounds.visible_left()
	var visible_right := ScreenBounds.visible_right()
	var center_75_left := visible_left + screen_size.x * 0.125
	var center_75_right := visible_left + screen_size.x * 0.875
	if xpos >= 0.0:
		position.x = xpos
	else:
		position.x = randf_range(
			maxf(center_75_left, visible_left + _half_width),
			minf(center_75_right, visible_right - _half_width)
		)
	var sprite_height := FRAME_SIZE.y * sprite.scale.y
	position.y = -sprite_height / 2.0 + 10.0

	_direction = 1 if randi() % 2 == 0 else -1
	_same_dir_count = 0
	_step_timer = randf_range(0.0, STEP_INTERVAL)
	_target_x = position.x


func _process(delta: float) -> void:
	var screen_size := ScreenBounds.size

	position.y += SPEED * delta

	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = STEP_INTERVAL

		if _same_dir_count >= MAX_SAME_DIR:
			_direction = -_direction
			_same_dir_count = 0
		elif randi() % 2 == 0:
			_direction = -_direction
			_same_dir_count = 0
		else:
			_same_dir_count += 1

		_target_x = position.x + _direction * STEP_SIZE
		_target_x = clamp(_target_x, _half_width, ScreenBounds.size.x - _half_width)

	var diff: float = _target_x - position.x
	var target_velocity: float = clampf(diff * 2.0, -X_SPEED, X_SPEED)
	_x_velocity = move_toward(_x_velocity, target_velocity, X_ACCEL * delta)
	position.x += _x_velocity * delta
	# No pixel snap — smooth movement at all speeds

	if not _has_entered_screen:
		if position.y > 0:
			_has_entered_screen = true
			_shoot_timer = 1.0
	else:
		_shoot_timer -= delta
		if _shoot_timer <= 0.0:
			# Pick a random direction that differs from the last 2 fired
			var available: Array[int] = []
			for idx in 3:
				if idx != _last_directions[0] and idx != _last_directions[1]:
					available.append(idx)

			var chosen_idx := available[randi() % available.size()]
			var dir := DIRECTIONS[chosen_idx]

			# Pick a random valid start point for this direction
			var start_options := START_OPTIONS[chosen_idx]
			var start_offset := START_OFFSETS[start_options[randi() % start_options.size()]] * _half_width
			_fire_vault_bullet(dir, start_offset)

			_last_directions[0] = _last_directions[1]
			_last_directions[1] = chosen_idx

			match _shoot_step:
				0, 1:
					_shoot_timer = 0.5
					_shoot_step += 1
				2:
					_shoot_timer = 1.5
					_shoot_step = 0

	if _damage_active:
		_damage_timer -= delta
		if _damage_timer <= 0.0:
			_damage_index += 1
			if _damage_index < DAMAGE_SEQUENCE.size():
				sprite.region_rect = Rect2(REGION_X[DAMAGE_SEQUENCE[_damage_index]], 0, FRAME_SIZE.x, FRAME_SIZE.y)
				_damage_timer = DAMAGE_DURATION
			else:
				_damage_active = false
				sprite.region_rect = Rect2(REGION_X[0], 0, FRAME_SIZE.x, FRAME_SIZE.y)

	if _dying:
		_fade_timer -= delta
		var alpha := clampf(_fade_timer / FADE_DURATION, 0.0, 1.0)
		sprite.modulate.a = alpha
		if _fade_explosion:
			_fade_explosion.position = position
		if _vault_item:
			_vault_item.position = position
		if _fade_timer <= 0.0:
			queue_free()
		return

	if position.y > screen_size.y + 100:
		queue_free()


func _fire_vault_bullet(dir: Vector2, x_offset: float) -> void:
	ObjectPool.spawn_enemy_bullet(get_parent(), position + Vector2(x_offset, 140), dir)


func _apply_flash_color(_flash: bool) -> void:
	pass  # Vault uses its own damage texture progression instead of tint flash.


func _apply_hit_feedback() -> void:
	super._apply_hit_feedback()
	Sfx.play(HIT_1)


func _on_player_collision() -> void:
	pass  # Vault is intentionally invulnerable to player contact — suppress base class kill.


func _on_killed() -> void:
	if _dying:
		return
	_dying = true
	collision_shape.set_deferred(&"disabled", true)
	# Sequencing (parity with the original): the explosion + item spawn
	# immediately, the label + item resume after one full explosion animation.
	# NOTE: SceneTreeTimers are deliberately used here instead of a bound
	# tween chain — the vault queue_free()s itself at the end of its 0.5s
	# fade, BEFORE the label/resume timers fire (~0.571s). A tween bound to
	# the vault would die before those steps could run.
	# The vault's own explosion is a separate, faded copy that must not be
	# released by the pool (the pooled one would free it mid-fade). Position is
	# synced to the vault each frame so the explosion "rides along" while the
	# worldmap scrolls.
	_fade_timer = FADE_DURATION
	Sfx.play(EXPLOSION_1)
	_fade_explosion = ObjectPool.spawn_explosion(get_parent(), position, 0.8)
	var explosion_dur: float = _fade_explosion.animation_duration()
	var info_timer := get_tree().create_timer(explosion_dur, false)
	info_timer.timeout.connect(func():
		InfoLabel.show_info("VAULT DESTROYED")
	)
	var item := VAULT_ITEM_SCENE.instantiate()
	item.position = position
	item._movement_paused = true
	# Deferred: _on_killed runs inside a physics callback (area_entered →
	# bullet hit → kill). Adding an Area2D during physics flushing registers
	# its collision shapes and errors — the same reason enemy2 defers its
	# mcapsule drop. Deferred add moves the item's _ready (and its shape
	# assignment) into idle time.
	get_parent().call_deferred("add_child", item)
	_vault_item = item
	var resume_timer := get_tree().create_timer(explosion_dur, false)
	resume_timer.timeout.connect(func():
		if is_instance_valid(item):
			item.resume()
	)


func _on_damaged() -> void:
	if _dying:
		return  # Kill already processed — don't restart the damage animation during the fade.
	_damage_active = true
	_damage_index = 0
	sprite.region_rect = Rect2(REGION_X[DAMAGE_SEQUENCE[0]], 0, FRAME_SIZE.x, FRAME_SIZE.y)
	_damage_timer = DAMAGE_DURATION