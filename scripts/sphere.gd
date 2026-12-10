extends "res://scripts/enemy_base.gd"

## Stationary sphere placed on the worldmap. Does not move or fire, but can be
## destroyed by the player. Has no rotating inner parts.

const HITS_TO_KILL := 5

const DESTROYED_TEXTURE := preload("res://sprites/sphere/sphere1.png")
const HIT_TEXTURE := preload("res://sprites/sphere/sphere2.png")
const BLINK_TEXTURE := preload("res://sprites/sphere/sphere2.png")

const BLINK_INTERVAL := 0.35
const BLINK_INTERVAL_RANDOM := 0.05

const HIT_OVERLAY_TEXTURE := preload("res://sprites/sphere/sphere_hit.png")
const HIT_OVERLAY_DURATION := 0.25
const HIT_OVERLAY_OFFSET := Vector2(34.0, 80.0)  # right-bottom offset in pixels

const DESTROY_OVERLAY_TEXTURE := preload("res://sprites/sphere/sphere_destroy.png")
const EXPLOSION_2 := preload("res://audio/explosion_2.wav")
const HIT_3 := preload("res://audio/enemy_hit_3.wav")
const DESTROY_OVERLAY_DURATION := 1.0  # unused, kept for clarity
const DESTROY_OVERLAY_OFFSET := Vector2(-34.0, -28.0)  # left-up offset
const DESTROY_FADE_DURATION := 0.5  # seconds to fade in the destroy overlay

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _sprite_height: float = 0.0

var _normal_texture: Texture2D = null

var _destroyed: bool = false

var _blink_timer: float = 0.0
var _blinking: bool = false

var _hit_overlay: Sprite2D = null
var _hit_overlay_tween: Tween = null

var _destroy_overlay: Sprite2D = null


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	add_to_group("sphere")

	_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)

	_normal_texture = sprite.texture

	var sprite_size := sprite.texture.get_size() * sprite.scale
	_sprite_height = sprite_size.y
	collision_shape.shape = RectangleShape2D.new()
	# Hit box covers the upper portion of the sprite
	var hit_w := sprite_size.x * 0.7
	var hit_h := sprite_size.y * 0.35
	collision_shape.shape.size = Vector2(hit_w, hit_h)
	# Position it at the center of the upper half
	collision_shape.position = Vector2(sprite_size.x * 0.5, hit_h * 0.5)

	# Pre-create the hit overlay sprite, hidden by default
	_hit_overlay = Sprite2D.new()
	_hit_overlay.texture = HIT_OVERLAY_TEXTURE
	_hit_overlay.centered = false
	# The hit overlay is now 124x126 and used at scale 1.0.
	_hit_overlay.scale = Vector2(1.0, 1.0)
	_hit_overlay.modulate.a = 0.0  # start hidden
	_hit_overlay.position = sprite.position + HIT_OVERLAY_OFFSET
	sprite.add_sibling(_hit_overlay)

	# Pre-create the destroy overlay sprite, hidden by default (slightly smaller, permanent)
	_destroy_overlay = Sprite2D.new()
	_destroy_overlay.texture = DESTROY_OVERLAY_TEXTURE
	_destroy_overlay.centered = false
	# The destroy overlay is now 237x223 and used at scale 1.0.
	_destroy_overlay.scale = Vector2(1.0, 1.0)
	_destroy_overlay.modulate.a = 0.0  # start hidden
	_destroy_overlay.position = sprite.position + DESTROY_OVERLAY_OFFSET
	sprite.add_sibling(_destroy_overlay)


func _process(delta: float) -> void:
	if _destroyed:
		return

	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 200 or position.y < -200:
		if not has_meta("worldmap_sphere"):
			queue_free()

	# Vulnerability: becomes vulnerable once a third of its height is visible
	if update_visibility_vulnerability(global_position.y, _sprite_height, screen_size.y):
		_blinking = true

	# Blink between green and red textures while alive
	if _blinking:
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)
			sprite.texture = BLINK_TEXTURE if sprite.texture == _normal_texture else _normal_texture



func _apply_hit_feedback() -> void:
	# Hit feedback: sphere_hit.png overlay fading out instead of a tint —
	# also pauses the alive blink while the overlay is visible.
	if _hit_overlay != null:
		_hit_overlay.modulate.a = 1.0
		_hit_overlay.position = sprite.position + HIT_OVERLAY_OFFSET
		# Kill any previous tween so rapid hits restart the fade
		if _hit_overlay_tween != null and _hit_overlay_tween.is_valid():
			_hit_overlay_tween.kill()
		_hit_overlay_tween = create_tween()
		_hit_overlay_tween.tween_property(_hit_overlay, "modulate:a", 0.0, HIT_OVERLAY_DURATION).set_ease(Tween.EASE_OUT)
		_hit_overlay_tween.tween_callback(func() -> void:
			if not _destroyed:
				_blinking = true
				_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)
		)

	_blinking = false
	_blink_timer = 0.0
	Sfx.play(HIT_3)


func _on_killed() -> void:
	_destroyed = true

	var worldmap := get_parent()
	if worldmap != null and worldmap.has_method("mark_sphere_slot_killed"):
		worldmap.mark_sphere_slot_killed(get_meta("slot_key", ""))

	var explosion_center := Vector2(
		sprite.texture.get_size().x * sprite.scale.x * 0.5,
		sprite.texture.get_size().y * sprite.scale.y * 0.5
	)
	Sfx.play(EXPLOSION_2)
	ObjectPool.spawn_explosion(self, explosion_center, 0.6)

	set_deferred("monitorable", false)
	set_deferred("monitoring", false)

	# Show destroy overlay (sphere_destroy.png) — fades in, stays permanently visible
	if _destroy_overlay != null:
		_destroy_overlay.modulate.a = 0.0
		_destroy_overlay.position = sprite.position + DESTROY_OVERLAY_OFFSET
		var destroy_tween := create_tween()
		destroy_tween.tween_property(_destroy_overlay, "modulate:a", 1.0, DESTROY_FADE_DURATION)

	# Crossfade the main sprite to destroyed texture.
	# Sequencing is one tween chain bound to this node (interval → fade →
	# finish): it dies with the sphere, so no is_instance_valid guards needed.
	if DESTROYED_TEXTURE != null:
		sprite.modulate = Color.WHITE
		var destroy_tween := create_tween()
		destroy_tween.tween_interval(0.1)
		destroy_tween.tween_property(sprite, "self_modulate:a", 0.0, 0.5)
		destroy_tween.tween_callback(func() -> void:
			sprite.texture = DESTROYED_TEXTURE
			sprite.self_modulate.a = 1.0
		)

func is_destroyed() -> bool:
	return _destroyed