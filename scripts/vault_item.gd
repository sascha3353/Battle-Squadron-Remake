extends Area2D

const SPEED := 500.0
const ACCEL := 2500.0
const FADE_IN_DELAY := 0.2
const DEFAULT_HOLD_AFTER_FADEIN := 0.3  # reveal beat: default frame held this long after full visibility
const FLASH_INTERVAL := 0.06   # time each texture is shown at full alpha before crossfading
const CROSSFADE_DURATION := 0.08  # how long the crossfade between textures takes
const DESCENT_SPEED := 30.0   # slow downward drift
const TRAIL_MAX_POINTS := 8

# Sprite sheet (vaultitem_sheet.png, 102×102 per frame)
# Layout: [default][yellow][white][red][orange][blue][lightblue][green][lightgreen]
const FRAME_SIZE := Vector2(102, 102)
const REGION_DEFAULT := Rect2(0, 0, 102, 102)
const VAULT_SHEET := preload("res://sprites/vault/vaultitem_sheet.png")
const VAULTITEM := preload("res://audio/vault_item.wav")
# Region x-offsets per color-pair index (matches COLOR_PAIRS order)
const REGION_X_PAIRS: Array = [
	[102, 204],   # pair 0: yellow, white
	[306, 408],   # pair 1: red, orange
	[510, 612],   # pair 2: blue, lightblue
	[714, 816],   # pair 3: green, lightgreen
]

var _direction: int = 0
var _velocity: float = 0.0
var _half_width: float = 0.0
var _fade_timer: float = 0.0
var _fading_in := true

var _default_hold_timer: float = 0.0
var _showing_default := true

var _pair_index: int = 0
var _displayed_pair_index: int = 0  # only updated when crossfade completes — reflects what player sees
var _flash_alt := false         # which texture in the pair is currently the target
var _hold_timer: float = 0.0    # time remaining showing current texture before next crossfade
var _crossfade: CrossfadeEngine
var _bounce_triggered := false
var _trail_points: Array[Vector2] = []
var _movement_paused := false

static var _shared_shape: RectangleShape2D

@onready var sprite_back: Sprite2D = $SpriteBack
@onready var sprite_front: Sprite2D = $SpriteFront
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	process_priority = 20
	add_to_group("vault_item")
	sprite_back.modulate.a = 0.0
	sprite_front.modulate.a = 0.0
	sprite_front.visible = false
	sprite_back.region_rect = REGION_DEFAULT
	sprite_front.region_rect = REGION_DEFAULT
	_crossfade = CrossfadeEngine.new(sprite_back, sprite_front, CROSSFADE_DURATION)
	_crossfade.fade_completed.connect(_on_crossfade_completed)

	_half_width = FRAME_SIZE.x * sprite_back.scale.x / 2.0

	if not _shared_shape:
		_shared_shape = RectangleShape2D.new()
		_shared_shape.size = FRAME_SIZE * sprite_back.scale * 0.6

	collision_shape.shape = _shared_shape
	collision_shape.set_deferred(&"disabled", true)  # enabled after the fade-in (see _on_fade_in_finished)

	position.x = ScreenBounds.clamp_visible_x(position.x, _half_width)
	var dist_left := position.x - ScreenBounds.visible_left() - _half_width
	var dist_right := ScreenBounds.visible_right() - position.x - _half_width
	_direction = 1 if dist_right > dist_left else -1

	_pair_index = randi() % REGION_X_PAIRS.size()
	_displayed_pair_index = _pair_index
	_hold_timer = FLASH_INTERVAL

	_fade_timer = FADE_IN_DELAY
	_add_trail_point()
	area_entered.connect(_on_area_entered)


func _on_area_entered(_area: Area2D) -> void:
	# Not collectable while still fading in or paused at the vault's death
	# spot — the player would otherwise pick up a fully invisible item.
	if _fading_in or _movement_paused:
		return
	if Player.instance:
		Player.instance.apply_bullet_color(_displayed_pair_index)
	Sfx.play(VAULTITEM)
	queue_free()


func resume() -> void:
	_movement_paused = false


func _process(delta: float) -> void:
	var screen_size := ScreenBounds.size

	# Initial fade-in of the whole item
	if _fading_in:
		_fade_timer -= delta
		var fade_progress := 1.0 - (_fade_timer / FADE_IN_DELAY)
		sprite_back.modulate.a = fade_progress
		if _fade_timer <= 0.0:
			_fading_in = false
			sprite_back.modulate.a = 1.0
			sprite_front.visible = false
			# Fully visible — start the default reveal beat, enable collection.
			_default_hold_timer = DEFAULT_HOLD_AFTER_FADEIN
			collision_shape.set_deferred(&"disabled", false)

	# Default reveal: after the fade-in, hold the default texture for a
	# visible beat, then hand over to the color cycle. Blinking and movement
	# start together when the reveal ends — no mid-blink stutter.
	if _default_hold_timer > 0.0:
		_default_hold_timer -= delta
		if _default_hold_timer <= 0.0:
			_showing_default = false
			_start_crossfade_to(_current_target_region())
	elif not _showing_default and not _crossfade.is_fading():
		# Holding current texture — count down to next flip
		_hold_timer -= delta
		if _hold_timer <= 0.0:
			_flash_alt = not _flash_alt
			_start_crossfade_to(_current_target_region())

	if not _movement_paused:
		var dist_left := position.x - ScreenBounds.visible_left() - _half_width
		var dist_right := ScreenBounds.visible_right() - position.x - _half_width
		var hitting_edge := dist_right < 45.0 or dist_left < 45.0

		if dist_right < 45.0:
			_direction = -1
		elif dist_left < 45.0:
			_direction = 1

		var prev_velocity := _velocity
		var target_velocity: float = _direction * SPEED
		_velocity = move_toward(_velocity, target_velocity, ACCEL * delta)

		if hitting_edge and not _bounce_triggered \
				and not _showing_default \
				and prev_velocity != 0.0 \
				and sign(_velocity) != sign(prev_velocity):
			_bounce_triggered = true
			_pair_index = (_pair_index + 1) % REGION_X_PAIRS.size()
			_flash_alt = false
			_start_crossfade_to(_current_target_region())

		if not hitting_edge:
			_bounce_triggered = false

		position.x += _velocity * delta
		position.x = ScreenBounds.clamp_visible_x(position.x, _half_width)

		position.y += DESCENT_SPEED * delta
		_add_trail_point()
		queue_redraw()
		if position.y > screen_size.y + 100:
			queue_free()


func _current_target_region() -> Rect2:
	var x: int = int(REGION_X_PAIRS[_pair_index][1 if _flash_alt else 0])
	return Rect2(x, 0, FRAME_SIZE.x, FRAME_SIZE.y)


func _start_crossfade_to(region: Rect2) -> void:
	_crossfade.show_region(VAULT_SHEET, region)


func _on_crossfade_completed() -> void:
	_displayed_pair_index = _pair_index
	_hold_timer = FLASH_INTERVAL


func _add_trail_point() -> void:
	_trail_points.append(position)
	if _trail_points.size() > TRAIL_MAX_POINTS:
		_trail_points.pop_front()


func _draw() -> void:
	var count := _trail_points.size()
	if count < 2:
		return
	for i in range(count - 1):
		var alpha := float(i + 1) / float(count) * 0.35
		var from_point := _trail_points[i] - position
		var to_point := _trail_points[i + 1] - position
		draw_line(from_point, to_point, Color(1.0, 0.95, 0.25, alpha), 8.0, true)