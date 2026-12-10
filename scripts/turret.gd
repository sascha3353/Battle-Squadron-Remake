extends "res://scripts/enemy_base.gd"

const HITS_TO_KILL := 5

const MAX_ROTATION_SPEED := deg_to_rad(100.0)  # radians per second; prevents overshooting
const FIRE_INTERVAL := 2.0
const DESTROYED_TEXTURE := preload("res://sprites/turret/turret_destroyed.png")
const TURRET_ITEM_SCENE := preload("res://scenes/turret_item.tscn")
const CROSSFADE_SHADER := preload("res://shaders/crossfade.gdshader")
const EXPLOSION_2 := preload("res://audio/explosion_2.wav")
const HIT_1 := preload("res://audio/enemy_hit_1.wav")

@onready var sprite: Sprite2D = $Sprite2D
@onready var inner_sprite: Sprite2D = $Sprite2D/InnerSprite
@onready var fire_sprite: Sprite2D = $Sprite2D/TurretFire
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _sprite_height: float = 0.0

# Shared collision shape to avoid allocating a new RectangleShape2D per turret
# (every turret uses the same sprite + scale, so the shape is identical).
static var _shared_shape: RectangleShape2D = null

var _fire_timer: float = 0.0
var _has_entered_screen: bool = false
var _destroyed: bool = false
var _fire_flash_tween: Tween = null


func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	_flat_damage_per_hit = 1  # every bullet counts as exactly one hit
	# Damage is gated on scroll visibility: bullets pass through until 1/3 of
	# the sprite is visible (latched manually in _process via the shared ratio).
	_visibility_gated = true
	add_to_group("turret")


	var sprite_size := sprite.texture.get_size() * sprite.scale
	_sprite_height = sprite_size.y
	if _shared_shape == null:
		_shared_shape = RectangleShape2D.new()
		_shared_shape.size = Vector2(sprite_size.x * 0.7, sprite_size.y * 0.7)
	collision_shape.shape = _shared_shape
	collision_shape.position = Vector2(sprite_size.x * 0.5, sprite_size.y * 0.5)

	if is_instance_valid(fire_sprite):
		fire_sprite.self_modulate.a = 0.0


func _process(delta: float) -> void:
	if _destroyed:
		return

	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 200 or position.y < -200:
		# Don't self-free if controlled by the worldmap scrolling system
		if not has_meta("worldmap_turret"):
			queue_free()

	# Only aim and fire when the turret is on screen
	var player := Player.instance
	if is_instance_valid(player):
		# Calculate direction from the inner turret's actual position (the
		# rotation center), not the turret's top-left origin, so the angle
		# is a true direct line to the player.
		var pivot_pos := inner_sprite.global_position
		var dir_to_player := player.global_position - pivot_pos
		var target_rot := Vector2(0.0, 1.0).angle_to(dir_to_player)
		var angle_diff := wrapf(target_rot - inner_sprite.rotation, -PI, PI)
		var max_step := MAX_ROTATION_SPEED * delta
		inner_sprite.rotation += clamp(angle_diff, -max_step, max_step)

	# The turret becomes vulnerable once a third of its height is visible, and
	# fires as soon as any part of it is on screen.
	var visibility_ratio := visible_height_ratio(global_position.y, _sprite_height, screen_size.y)
	var on_screen := visibility_ratio > 0.0
	if visibility_ratio >= VISIBILITY_VULNERABLE_RATIO and not _is_vulnerable:
		_is_vulnerable = true

	# Fire as soon as the turret is visibly on screen (its top edge enters the
	# viewport), then at most once every FIRE_INTERVAL seconds. The sprite is
	# centered=false at the turret's origin, so it becomes visible once
	# position.y + sprite_height >= 0.
	# When enemy spawning is off, fixed targets stop firing.
	if on_screen and is_instance_valid(player) and GameBus.enemy_spawning_enabled:
		if not _has_entered_screen:
			_has_entered_screen = true
			_fire_timer = FIRE_INTERVAL
			_fire()

		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_fire_timer = FIRE_INTERVAL
			_fire()


func _fire() -> void:
	var player := Player.instance
	if not is_instance_valid(player):
		return
	# Fire from the inner turret's position (the rotation center) directly
	# toward the player.
	var pivot_pos := inner_sprite.global_position
	var bullet_dir := (player.global_position - pivot_pos).normalized()
	ObjectPool.spawn_enemy_bullet(get_parent(), pivot_pos, bullet_dir)


func _trigger_muzzle_flash() -> void:
	if not is_instance_valid(fire_sprite):
		return
	if _fire_flash_tween:
		_fire_flash_tween.kill()
	fire_sprite.self_modulate.a = 0.0
	_fire_flash_tween = create_tween()
	_fire_flash_tween.tween_property(fire_sprite, "self_modulate:a", 1.0, 0.08)
	_fire_flash_tween.tween_property(fire_sprite, "self_modulate:a", 0.0, 0.08)
	_fire_flash_tween.tween_property(fire_sprite, "self_modulate:a", 1.0, 0.08)
	_fire_flash_tween.tween_property(fire_sprite, "self_modulate:a", 0.0, 0.08)


func _apply_hit_feedback() -> void:
	# Standard green double flash on the rotating inner part (parity with the
	# old hand-rolled state machine: 4 phases x 0.06s); keep the outer sprite
	# untinted.
	HitFlashHelper.flash_sprite(inner_sprite, 2)
	sprite.modulate = Color.WHITE
	sprite.self_modulate = Color.WHITE
	_trigger_muzzle_flash()
	Sfx.play(HIT_1)


func _on_killed() -> void:
	# Turrets become a permanent destroyed wreck instead of disappearing:
	# explode, stop respawning, and crossfade the turret into the destroyed
	# sprite during the explosion. The rotating inner turret fades out together
	# with the main turret, and the node is kept alive (collision disabled so
	# it no longer takes damage).
	_destroyed = true
	# Parity with the old state machine: it stopped when _process early-returned
	# on _destroyed, leaving the inner sprite at its current tint state.
	HitFlashHelper.stop_all_flashes_on(inner_sprite)

	var worldmap := get_parent()
	if worldmap != null and worldmap.has_method("mark_turret_slot_killed"):
		worldmap.mark_turret_slot_killed(get_meta("slot_key", ""))

	Sfx.play(EXPLOSION_2)
	ObjectPool.spawn_explosion(self, Vector2(188.0, 188.0), 0.9)

	set_deferred("monitorable", false)
	set_deferred("monitoring", false)

	if DESTROYED_TEXTURE == null:
		inner_sprite.hide()
		return

	# Crossfade to destroyed texture using a single-sprite shader.
	# The shader linearly mixes the sprite's own TEXTURE (the "from" texture)
	# with a second texture_to (the destroyed texture) based on blend_weight.
	# This avoids the alpha-compositing shadow doubling that occurs when two
	# overlapping sprites fade simultaneously. The rotating inner turret fades
	# out in parallel (it is a child of sprite, so the shader doesn't affect it).
	#
	# Sequencing is one tween chain bound to this node: it dies with the
	# turret, so no is_instance_valid guards are needed (unlike the
	# SceneTreeTimer + await style, which requires them).
	sprite.modulate = Color.WHITE
	sprite.self_modulate.a = 1.0
	if is_instance_valid(inner_sprite):
		inner_sprite.modulate = Color.WHITE
	var crossfade_mat := ShaderMaterial.new()
	crossfade_mat.shader = CROSSFADE_SHADER
	crossfade_mat.set_shader_parameter("texture_to", DESTROYED_TEXTURE)
	crossfade_mat.set_shader_parameter("blend_weight", 0.0)
	sprite.material = crossfade_mat

	var destroy_tween := create_tween()
	destroy_tween.tween_interval(0.1)
	destroy_tween.tween_property(crossfade_mat, "shader_parameter/blend_weight", 1.0, 0.5)
	if is_instance_valid(inner_sprite):
		destroy_tween.parallel().tween_property(inner_sprite, "self_modulate:a", 0.0, 0.5)
	destroy_tween.tween_callback(_finish_destroyed)


func _finish_destroyed() -> void:
	sprite.texture = DESTROYED_TEXTURE
	sprite.material = null
	if is_instance_valid(inner_sprite):
		inner_sprite.hide()
	_spawn_turret_item()


func _spawn_turret_item() -> void:
	# Drop a standalone collectible at the turret's center. It is a real
	# pickup (Area2D) added as a sibling under the same parent, so it is not
	# tied to the turret node and the player can collect it independently.
	# It tracks the turret's center so it scrolls along with the wreck.
	var item := TURRET_ITEM_SCENE.instantiate()
	item.source_turret = self
	item._turret_offset = Vector2(178.0, 164.0)
	get_parent().add_child(item)


func is_destroyed() -> bool:
	return _destroyed

