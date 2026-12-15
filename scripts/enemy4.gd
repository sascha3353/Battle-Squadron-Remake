extends "res://scripts/enemy_base.gd"

const SPEED := 400.0
const HITS_TO_KILL := 3
const ROTATION_SPEED := 180.0  # Degrees per second — faster to switch diagonals
const HIT_4 := preload("res://audio/enemy_hit_4.wav")
const LIFE_TIME := 8.0  # Seconds before enemy stops tracking player and leaves screen

static var _shared_shape: RectangleShape2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

## If set to a positive value, overrides the random spawn x-position.
var xpos: float = -1.0

var _target_rotation: float = 0.0
var _hit_flash_timer: float = 0.0
var _is_hit_flashing: bool = false
var _hit_flash_blinks: int = 0
var _entry_flash_timer: float = 0.0
var _is_entering: bool = false
var _proximity_flash_timer: float = 0.0
var _is_proximity_flashing: bool = false
var _proximity_cooldown: float = 0.0
var _life_time: float = 0.0
var _is_leaving: bool = false

# Track flash instances
var _hit_flash_instance: HitFlashHelper.FlashInstance = null
var _entry_flash_instance: HitFlashHelper.FlashInstance = null
var _proximity_flash_instance: HitFlashHelper.FlashInstance = null

func _ready() -> void:
	super._ready()
	hits_remaining = HITS_TO_KILL
	add_to_group("enemy4")
	
	# Set up sprite - use enemy2's sprite
	sprite.texture = preload("res://sprites/enemies/enemy2.png")
	
	# Apply camouflage shader material
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = preload("res://shaders/camouflage.gdshader")
	sprite.material = shader_mat
	
	# Create collision shape (same as enemy2)
	if not _shared_shape:
		_shared_shape = RectangleShape2D.new()
		var sprite_size := sprite.texture.get_size() * sprite.scale
		_shared_shape.size = Vector2(sprite_size.x * 0.8, sprite_size.y * 0.8)
	collision_shape.shape = _shared_shape
	
	# Determine spawn x-position
	var spawn_x_pos: float
	if xpos >= 0.0:
		spawn_x_pos = xpos
	else:
		# Spawn side (left third or right third of VISIBLE screen, never middle)
		var visible_width := ScreenBounds.visible_right() - ScreenBounds.visible_left()
		var third_width := visible_width / 3.0
		var spawn_left_side := randi() % 2 == 0
		if spawn_left_side:
			spawn_x_pos = ScreenBounds.visible_left() + randf() * third_width
		else:
			spawn_x_pos = ScreenBounds.visible_left() + third_width * 2.0 + randf() * third_width
	
	position = Vector2(spawn_x_pos, -50)
	
	# Set initial direction toward player (45° diagonal)
	_update_direction_toward_player()
	
	# Start entry flash effect: 4 rapid visibility blinks
	_is_entering = true
	_entry_flash_timer = 0.0
	


func _on_player_collision() -> void:
	# Override base behavior: enemy4 does NOT explode on player collision
	pass


func _on_bullet_hit(bullet: Area2D) -> void:
	# Override base: show un-camouflaged texture with visibility blink
	var damage := 2 if bullet.get("_double_damage") == true else 1
	ObjectPool.release_player_bullet(bullet)
	hits_remaining -= damage
	Sfx.play(HIT_4)
	
	# Use centralized helper for hit flash (visibility blink to reveal un-camouflaged texture)
	if sprite:
		# Blink visibility 4 times to show the enemy2 texture
		_hit_flash_instance = HitFlashHelper.start_visibility_blink(sprite, 4, 0.06, "visibility")
		_is_hit_flashing = true  # Keep flag for compatibility with proximity check
	
	if hits_remaining <= 0:
		_on_killed()


func _update_direction_toward_player() -> void:
	# Pick the 45° diagonal that best heads toward the player.
	# Available diagonals: 45° (down-right), -45° (down-left), 135° (up-left), -135° (up-right)
	var player := Player.instance
	if not player:
		return
	
	var dx := player.position.x - position.x
	var dy := player.position.y - position.y
	
	# Determine which quadrant the player is in relative to us
	# and pick the closest 45° diagonal toward them
	var angles: Array[float] = []
	if dy >= 0:
		# Player is below — use down diagonals
		if dx >= 0:
			angles = [deg_to_rad(-45.0), deg_to_rad(45.0)]  # down-right first, then down-left
		else:
			angles = [deg_to_rad(45.0), deg_to_rad(-45.0)]   # down-left first, then down-right
	else:
		# Player is above — use up diagonals
		if dx >= 0:
			angles = [deg_to_rad(-135.0), deg_to_rad(135.0)]  # up-right first, then up-left
		else:
			angles = [deg_to_rad(135.0), deg_to_rad(-135.0)]  # up-left first, then up-right
	
	# Pick the angle that best aligns with the direction to the player
	var best_angle := angles[0]
	var best_dot := -INF
	var dir_to_player := Vector2(dx, dy).normalized()
	for a in angles:
		var dir := Vector2(0, 1).rotated(a)
		var d := dir.dot(dir_to_player)
		if d > best_dot:
			best_dot = d
			best_angle = a
	
	_target_rotation = best_angle


func _process(delta: float) -> void:
	# Track lifetime
	_life_time += delta
	if _life_time >= LIFE_TIME and not _is_leaving:
		_is_leaving = true  # stop tracking player, leave toward bottom of screen
		# Preserve current diagonal but ensure it points downward (not up)
		var forward := Vector2(0, 1).rotated(_target_rotation)
		if forward.y < 0.0:
			# Currently pointing up — flip Y while preserving X direction
			_target_rotation = PI - _target_rotation
	
	# Only update direction toward player while pursuing
	if not _is_leaving:
		_update_direction_toward_player()
	
	# Smoothly rotate toward target angle
	var current_rot := rotation
	var angle_diff := _target_rotation - current_rot
	
	# Normalize angle difference to [-PI, PI]
	while angle_diff > PI:
		angle_diff -= 2.0 * PI
	while angle_diff < -PI:
		angle_diff += 2.0 * PI
	
	# Rotate toward target
	if abs(angle_diff) > 0.01:
		var rotate_step: float = sign(angle_diff) * deg_to_rad(ROTATION_SPEED) * delta
		rotation += clamp(rotate_step, -abs(angle_diff), abs(angle_diff))
	
	# Move in the current facing direction
	var forward := Vector2(0, 1).rotated(rotation)
	position += forward * SPEED * delta
	
	# Handle proximity flash: 4 rapid blinks when enemy is close to player
	if _proximity_cooldown > 0.0:
		_proximity_cooldown -= delta
	if _is_proximity_flashing:
		# Use centralized helper
		if _proximity_flash_instance == null:
			_proximity_flash_instance = HitFlashHelper.start_visibility_blink(sprite, 4, 0.06, "visibility")
		# Check if flash completed
		if _proximity_flash_instance and not HitFlashHelper._active_flashes.has(_proximity_flash_instance.get_id()):
			_is_proximity_flashing = false
			_proximity_flash_instance = null
	elif _proximity_cooldown <= 0.0 and not _is_entering and not _is_hit_flashing:
		var player := Player.instance
		if player and position.distance_squared_to(player.position) < 60000.0:  # ~245px
			_is_proximity_flashing = true
			_proximity_cooldown = 1.0
	
	# Handle entry flash: 4 rapid visibility blinks
	if _is_entering:
		# Use centralized helper
		if _entry_flash_instance == null:
			_entry_flash_instance = HitFlashHelper.start_visibility_blink(sprite, 4, 0.06, "visibility")
		# Check if flash completed
		if _entry_flash_instance and not HitFlashHelper._active_flashes.has(_entry_flash_instance.get_id()):
			_is_entering = false
			_entry_flash_instance = null
	
	# Handle hit flash: 1 blink per damage point (managed by helper)
	if _is_hit_flashing:
		# Check if flash completed
		if _hit_flash_instance and not HitFlashHelper._active_flashes.has(_hit_flash_instance.get_id()):
			_is_hit_flashing = false
			_hit_flash_instance = null
	
	# Keep on screen while pursuing; when leaving, just go until off-screen
	if _is_leaving:
		var screen_size := ScreenBounds.size
		var margin := 100.0
		if position.y > screen_size.y + margin or position.y < -margin or \
		   position.x > screen_size.x + margin or position.x < -margin:
			# Stop all flashes before dying
			if _hit_flash_instance:
				HitFlashHelper.stop_flash(_hit_flash_instance)
			if _entry_flash_instance:
				HitFlashHelper.stop_flash(_entry_flash_instance)
			if _proximity_flash_instance:
				HitFlashHelper.stop_flash(_proximity_flash_instance)
			queue_free()
	else:
		# Keep on screen: if we'd go off an edge, pick a diagonal that heads back in
		var screen_size := ScreenBounds.size
		var margin := 100.0
		if position.x < -margin:
			_target_rotation = deg_to_rad(-45.0)  # go down-right
		elif position.x > screen_size.x + margin:
			_target_rotation = deg_to_rad(45.0)   # go down-left
		if position.y < -margin:
			_target_rotation = deg_to_rad(45.0) if _target_rotation < 0 else deg_to_rad(-45.0)  # go down
		elif position.y > screen_size.y + margin:
			_target_rotation = deg_to_rad(135.0) if _target_rotation < 0 else deg_to_rad(-135.0)  # go up
