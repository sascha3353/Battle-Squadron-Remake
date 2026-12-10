extends "res://scripts/enemy_base.gd"

## Stationary building placed on the worldmap. Does not move or fire, but can be
## destroyed by the player. Has no rotating inner parts.

const HITS_TO_KILL := 5

const DESTROYED_TEXTURE := preload("res://sprites/shed/shed_destroyed.png")
const HIT_TEXTURE := preload("res://sprites/shed/shed_hit.png")
const CROSSFADE_SHADER := preload("res://shaders/crossfade.gdshader")
const HIT_1 := preload("res://audio/enemy_hit_1.wav")
const EXPLOSION_2 := preload("res://audio/explosion_2.wav")

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _sprite_height: float = 0.0

var _normal_texture: Texture2D = null

var _destroyed: bool = false


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	add_to_group("shed")

	_normal_texture = sprite.texture

	var sprite_size := sprite.texture.get_size() * sprite.scale
	_sprite_height = sprite_size.y
	collision_shape.shape = RectangleShape2D.new()
	# Hit box covers the upper half of the sprite (0.7 width, 0.35 height relative to full size)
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
		if not has_meta("worldmap_shed"):
			queue_free()

	# Vulnerability: becomes vulnerable once a third of its height is visible
	update_visibility_vulnerability(global_position.y, _sprite_height, screen_size.y)



func _apply_hit_feedback() -> void:
	# Show hit texture instead of green flash (2 full cycles, matching turret behavior)
	HitFlashHelper.flash_texture(sprite, HIT_TEXTURE, _normal_texture, 4, 0.06)
	Sfx.play(HIT_1)


func _on_killed() -> void:
	_destroyed = true
	# Parity with the old counter version: the flash stopped immediately when
	# _process early-returned on _destroyed (texture left at its current state).
	HitFlashHelper.stop_toggle_flash(sprite)

	var worldmap := get_parent()
	if worldmap != null and worldmap.has_method("mark_shed_slot_killed"):
		worldmap.mark_shed_slot_killed(get_meta("slot_key", ""))

	var explosion_center := Vector2(
		sprite.texture.get_size().x * sprite.scale.x * 0.5,
		sprite.texture.get_size().y * sprite.scale.y * 0.25
	)
	Sfx.play(EXPLOSION_2)
	ObjectPool.spawn_explosion(self, explosion_center, 0.7)

	set_deferred("monitorable", false)
	set_deferred("monitoring", false)

	if DESTROYED_TEXTURE == null:
		return

	# Crossfade to destroyed texture using a single-sprite shader.
	# The shader linearly mixes the sprite's own TEXTURE (the "from" texture)
	# with a second texture_to (the destroyed texture) based on blend_weight.
	# This avoids the alpha-compositing shadow doubling that occurs when two
	# overlapping sprites fade simultaneously — for a 50% alpha shadow pixel in
	# both textures, mix() keeps it at 50% throughout (no doubling).
	#
	# Sequencing is one tween chain bound to this node (interval → fade →
	# finish): it dies with the shed, so no is_instance_valid guards needed.
	sprite.modulate = Color.WHITE
	sprite.self_modulate.a = 1.0
	var crossfade_mat := ShaderMaterial.new()
	crossfade_mat.shader = CROSSFADE_SHADER
	crossfade_mat.set_shader_parameter("texture_to", DESTROYED_TEXTURE)
	crossfade_mat.set_shader_parameter("blend_weight", 0.0)
	sprite.material = crossfade_mat

	var destroy_tween := create_tween()
	destroy_tween.tween_interval(0.1)
	destroy_tween.tween_property(crossfade_mat, "shader_parameter/blend_weight", 1.0, 0.5)
	destroy_tween.tween_callback(_finish_destroyed)


func _finish_destroyed() -> void:
	sprite.texture = DESTROYED_TEXTURE
	sprite.material = null

func is_destroyed() -> bool:
	return _destroyed