extends Area2D

const DEFAULT_SPEED := 2000.0
const CYCLE_INTERVAL := 0.08

# Swerve fallback ranges (used when BulletConfig doesn't specify)
const SWERVE_AMPLITUDES := [40.0, 80.0]
const SWERVE_FREQUENCIES := [30.0, 35.0, 40.0]
const SWERVE_START_OFFSETS := [1.0, PI - 1.0]

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _shape := RectangleShape2D.new()

var _direction: Vector2 = Vector2.UP
var _speed: float = DEFAULT_SPEED
var _frame_size: Vector2 = Vector2(68, 136)
var _region_x_cycle: Array[int] = []
var _cycle_index: int = 0
var _cycle_timer: float = 0.0
var _is_swerve: bool = false
var _double_damage: bool = false
var _is_active: bool = false
var _life_time: float = 0.0
var _origin_x: float = 0.0
var _swerve_phase: float = 0.0
var _swerve_amplitude: float = 0.0
var _swerve_frequency: float = 0.0


func _ready() -> void:
	add_to_group("bullet")
	collision_shape.shape = _shape
	deactivate()


func activate(pos: Vector2, cfg: BulletConfig.BulletData) -> void:
	position = pos
	_direction = cfg.direction.normalized()
	_speed = cfg.speed
	sprite.scale = cfg.scale
	_double_damage = cfg.double_damage
	_origin_x = pos.x

	# Sprite-sheet cycle
	var sheet: Texture2D = cfg.sheet
	if sheet != null:
		_frame_size = cfg.frame_size
		_region_x_cycle = cfg.region_x_cycle
		sprite.texture = sheet
		if _region_x_cycle.size() > 0:
			_cycle_index = cfg.cycle_start if cfg.cycle_start >= 0 else (randi() % _region_x_cycle.size())
			_cycle_timer = cfg.cycle_time_offset
			sprite.region_rect = _region_rect_for(_cycle_index)
		else:
			sprite.region_rect = Rect2(0, 0, _frame_size.x, _frame_size.y)

	# Collision shape sized to the displayed frame × scale
	var shape_size := _frame_size * cfg.scale.abs()
	_shape.size = shape_size
	# Defer the enable so it runs AFTER _ready()'s deactivate() deferred disable
	# (deferred calls execute in FIFO order), otherwise the first bullet's shape
	# ends up disabled and flies through enemies.
	collision_shape.set_deferred("disabled", false)

	# Swerve (orange grade 2+)
	_is_swerve = cfg.swerve_phase != 0.0
	if _is_swerve:
		_swerve_phase = cfg.swerve_phase
		_swerve_amplitude = cfg.swerve_amplitude if cfg.swerve_amplitude > 0.0 \
			else SWERVE_AMPLITUDES[randi() % SWERVE_AMPLITUDES.size()]
		_swerve_frequency = cfg.swerve_frequency if cfg.swerve_frequency > 0.0 \
			else SWERVE_FREQUENCIES[randi() % SWERVE_FREQUENCIES.size()]
		var offset_rad: float = cfg.swerve_start_offset if cfg.swerve_start_offset >= 0.0 \
			else SWERVE_START_OFFSETS[randi() % SWERVE_START_OFFSETS.size()]
		_life_time = offset_rad / _swerve_frequency
	else:
		_life_time = 0.0

	_is_active = true
	show()
	set_process(true)
	set_deferred("monitoring", false)
	set_deferred("monitorable", true)


func is_active() -> bool:
	return _is_active


func deactivate() -> void:
	_is_active = false
	_region_x_cycle = []
	_is_swerve = false
	_double_damage = false
	# Defer physics-state changes: deactivate() can be called from a physics
	# callback (area_entered), where direct changes trigger "flushing queries".
	collision_shape.set_deferred("disabled", true)
	hide()
	set_process(false)
	set_deferred("monitorable", false)


func _process(delta: float) -> void:
	position += _direction * _speed * delta

	if _region_x_cycle.size() > 0:
		_cycle_timer += delta
		if _cycle_timer >= CYCLE_INTERVAL:
			_cycle_timer -= CYCLE_INTERVAL
			_cycle_index = (_cycle_index + 1) % _region_x_cycle.size()
			sprite.region_rect = _region_rect_for(_cycle_index)

	if _is_swerve:
		_life_time += delta
		var curve_factor := (1.0 - cos(_life_time * _swerve_frequency)) / 2.0
		# Swerve around the angled trajectory, not the initial spawn position
		var base_x := _origin_x + _direction.x * _speed * _life_time
		position.x = base_x + sign(_swerve_phase) * curve_factor * _swerve_amplitude

	if position.y < -50 or position.y > ScreenBounds.size.y + 50 or \
	   position.x < ScreenBounds.visible_left() - 50 or position.x > ScreenBounds.visible_right() + 50:
		ObjectPool.release_player_bullet(self)


func _region_rect_for(index: int) -> Rect2:
	var x := int(_region_x_cycle[index])
	return Rect2(x, 0, _frame_size.x, _frame_size.y)