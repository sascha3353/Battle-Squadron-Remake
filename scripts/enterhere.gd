extends "res://scripts/enemy_base.gd"

## Stationary worldmap object. Does not move, fire, or explode. Blinks between
## two textures (enterhere1.png / enterhere2.png) once visible >= 1/3.
## Can be destroyed by player bullets but leaves no explosion.

const HITS_TO_KILL := 5

const BLINK_INTERVAL := 0.35
const BLINK_INTERVAL_RANDOM := 0.05

const HIT_1 := preload("res://audio/enemy_hit_1.wav")

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _sprite_height: float = 0.0

var _texture_a: Texture2D = null
var _texture_b: Texture2D = null
var _normal_texture: Texture2D = null

var _destroyed: bool = false

var _blink_timer: float = 0.0
var _blinking: bool = false


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	add_to_group("enterhere")

	_texture_a = preload("res://sprites/enterhere/enterhere1.png")
	_texture_b = preload("res://sprites/enterhere/enterhere2.png")
	_normal_texture = sprite.texture

	_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)

	var sprite_size := sprite.texture.get_size() * sprite.scale
	_sprite_height = sprite_size.y
	collision_shape.shape = RectangleShape2D.new()
	# Hit box covers the upper portion of the sprite
	var hit_w := sprite_size.x * 0.7
	var hit_h := sprite_size.y * 0.35
	collision_shape.shape.size = Vector2(hit_w, hit_h)
	# Position it at the center of the upper half
	collision_shape.position = Vector2(sprite_size.x * 0.5, hit_h * 0.5)


func _process(delta: float) -> void:
	if _destroyed:
		return

	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 200 or position.y < -200:
		if not has_meta("worldmap_enterhere"):
			queue_free()

	# Vulnerability: becomes vulnerable once a third of its height is visible
	if update_visibility_vulnerability(global_position.y, _sprite_height, screen_size.y):
		_blinking = true

	# Blink between the two textures while alive
	if _blinking:
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)
			if sprite.texture == _texture_a:
				sprite.texture = _texture_b
			else:
				sprite.texture = _texture_a


func _apply_hit_feedback() -> void:
	# Blink visibility on hit
	HitFlashHelper.flash(sprite, 2)
	Sfx.play(HIT_1)


func _on_killed() -> void:
	_destroyed = true
	HitFlashHelper.stop_all_flashes_on(sprite)

	var worldmap := get_parent()
	if worldmap != null and worldmap.has_method("mark_enterhere_slot_killed"):
		worldmap.mark_enterhere_slot_killed(get_meta("slot_key", ""))

	set_deferred("monitorable", false)
	set_deferred("monitoring", false)

	# No explosion — just remove from the tree
	queue_free()


func is_destroyed() -> bool:
	return _destroyed
