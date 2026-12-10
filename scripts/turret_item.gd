extends Area2D

## Collectible dropped by a destroyed turret. Fades in, drifts downward, and is
## picked up when the player touches it. While the turret it belongs to is still
## scrolling, the item tracks the turret's center so it moves along with it.
## The sprite crossfades back and forth between two textures.

const FADE_IN_DELAY := 0.3
const DESCENT_SPEED := 60.0
const FLASH_INTERVAL := 0.25
const CROSSFADE_DURATION := 0.25

const TEXTURE_1 := preload("res://sprites/turret/turret_item1.png")
const TEXTURE_2 := preload("res://sprites/turret/turret_item2.png")
const HIT_2 := preload("res://audio/enemy_hit_2.wav")

@onready var sprite_back: Sprite2D = $SpriteBack
@onready var sprite_front: Sprite2D = $SpriteFront
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _fade_timer: float = FADE_IN_DELAY
var _fading_in := true

var _alt := false
var _hold_timer: float = FLASH_INTERVAL
var _crossfade: CrossfadeEngine

# When set, the item follows this turret's center each frame (so it scrolls
# together with the still-moving destroyed turret) instead of drifting freely.
var source_turret: Node2D = null
var _turret_offset := Vector2.ZERO

static var _shared_shape: RectangleShape2D


func _ready() -> void:
	add_to_group("turret_item")
	sprite_back.modulate.a = 0.0
	sprite_front.modulate.a = 0.0
	sprite_back.texture = TEXTURE_1
	sprite_front.texture = TEXTURE_1
	_crossfade = CrossfadeEngine.new(sprite_back, sprite_front, CROSSFADE_DURATION)
	_crossfade.fade_completed.connect(_on_crossfade_completed)

	if not _shared_shape:
		_shared_shape = RectangleShape2D.new()
		_shared_shape.size = sprite_back.texture.get_size() * sprite_back.scale
	collision_shape.shape = _shared_shape

	area_entered.connect(_on_area_entered)


func _on_area_entered(_area: Area2D) -> void:
	Sfx.play(HIT_2)
	queue_free()


func _process(delta: float) -> void:
	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 100 or position.y < -200:
		queue_free()
		return

	if source_turret != null and is_instance_valid(source_turret):
		# Scroll together with the turret until it is gone.
		global_position = source_turret.global_position + _turret_offset
		_fade_in(delta)
		_update_visual(delta)
		return

	_fade_in(delta)
	_update_visual(delta)
	position.y += DESCENT_SPEED * delta


func _fade_in(delta: float) -> void:
	if not _fading_in:
		return
	_fade_timer -= delta
	var progress := 1.0 - (_fade_timer / FADE_IN_DELAY)
	sprite_back.modulate.a = progress
	sprite_front.modulate.a = progress
	if _fade_timer <= 0.0:
		_fading_in = false
		sprite_back.modulate.a = 1.0
		sprite_front.modulate.a = 1.0


func _update_visual(delta: float) -> void:
	if _fading_in:
		return

	if not _crossfade.is_fading():
		_hold_timer -= delta
		if _hold_timer <= 0.0:
			_alt = not _alt
			_crossfade.show_texture(TEXTURE_2 if _alt else TEXTURE_1)


func _on_crossfade_completed() -> void:
	_hold_timer = FLASH_INTERVAL
