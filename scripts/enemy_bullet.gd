extends Area2D

const SPEED := 500.0
const TEXTURE_CYCLE_INTERVAL := 0.16

# Sprite sheet frame layout (enemy_bullet_sheet.png, 255×51):
# [default][green1][green2][white1][white2] — 51×51 per frame
const FRAME_SIZE := Vector2(51, 51)
const CYCLE_REGION_X: Array[int] = [0, 51, 102, 0, 153, 204, 0]  # default→green1→green2→default→white1→white2→default

const HIDE_DISTANCE_DEFAULT := 100.0

var _velocity: Vector2 = Vector2.DOWN
var _travel_distance: float = 0.0
var _is_active: bool = false

static var _shared_shape: RectangleShape2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _hide_distance: float = HIDE_DISTANCE_DEFAULT

var _texture_timer: float = 0.0
var _texture_index: int = 0


func _ready() -> void:
	add_to_group("enemy_bullet")
	sprite.material = null

	if not _shared_shape:
		_shared_shape = RectangleShape2D.new()
		_shared_shape.size = FRAME_SIZE * sprite.scale

	collision_shape.shape = _shared_shape
	deactivate()


func activate(pos: Vector2, dir: Vector2, hide_distance: float = HIDE_DISTANCE_DEFAULT) -> void:
	position = pos
	_velocity = dir
	_travel_distance = 0.0
	_hide_distance = hide_distance
	_texture_timer = 0.0
	_texture_index = 0
	sprite.region_rect = Rect2(CYCLE_REGION_X[0], 0, 51, 51)
	_is_active = true
	show()
	set_process(true)
	set_deferred("monitoring", false)
	set_deferred("monitorable", true)
	# Hide visually until the bullet has traveled HIDE_DISTANCE
	sprite.visible = false


func is_active() -> bool:
	return _is_active


func deactivate() -> void:
	_is_active = false
	hide()
	set_process(false)
	set_deferred("monitorable", false)


func _process(delta: float) -> void:
	var step := _velocity * SPEED * delta
	position += step
	_travel_distance += step.length()

	# Reveal the sprite after traveling _hide_distance
	if not sprite.visible and _travel_distance >= _hide_distance:
		sprite.visible = true
		set_deferred("monitoring", true)

	_texture_timer += delta
	if _texture_timer >= TEXTURE_CYCLE_INTERVAL:
		_texture_timer = fmod(_texture_timer, TEXTURE_CYCLE_INTERVAL)
		_texture_index = (_texture_index + 1) % CYCLE_REGION_X.size()
		sprite.region_rect = Rect2(CYCLE_REGION_X[_texture_index], 0, 51, 51)

	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 100 or position.y < -100 \
			or position.x > ScreenBounds.size.x + 100 \
			or position.x < -100:
		ObjectPool.release_enemy_bullet(self)