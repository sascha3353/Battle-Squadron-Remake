extends "res://scripts/enemy_base.gd"

## The garage tank: rises from behind the roof once garage.gd finishes the
## roof slide, animates its treads while rising, then fires aimed bullets at
## the player. Deployed via deploy() by garage.gd; owns its own hitbox,
## damage accounting and death effects.

const TANK_TEX_1 := preload("res://sprites/garage/garage_tank1.png")
const TANK_TEX_2 := preload("res://sprites/garage/garage_tank2.png")
const TANK_RISE_SPEED := 200.0
const TANK_HITS_TO_KILL := 5
const TANK_FIRE_DELAY := 0.5  # seconds before first shot after rising
const TANK_FIRE_INTERVAL := 2.0  # seconds between subsequent shots
const TANK_ANIM_INTERVAL := 0.15
const TANK_CROSSFADE_DURATION := 0.15
const TANK_VISUAL_WIDTH := 179.0    # Width of the tank texture (scaled)
const TANK_CENTER_OFFSET := 89.5    # Center of the tank within the 179px texture
const HIT_1 := preload("res://audio/enemy_hit_1.wav")

@onready var sprite_back: Sprite2D = $Sprite2D
@onready var sprite_front: Sprite2D = $SpriteFront
var _crossfade: CrossfadeEngine
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _sprite_scale := Vector2(1.0, 1.0)
var _spawn_parent: Node = null
var _rising := false
var _can_fire := false
var _destroyed := false
var _fire_timer := 0.0
var _anim_timer := 0.0
var _use_tex_2 := false
var _hits_remaining := TANK_HITS_TO_KILL
var _rise_tween: Tween = null


func _ready() -> void:
	super._ready()
	hits_remaining = TANK_HITS_TO_KILL
	_flat_damage_per_hit = 1  # every bullet counts as exactly one hit
	add_to_group("tank")
	_sprite_2d = sprite_back
	sprite_back.modulate = Color(1.0, 1.0, 1.0, 1.0)
	sprite_front.modulate = Color(1.0, 1.0, 1.0, 0.0)
	sprite_front.visible = false
	sprite_back.texture = TANK_TEX_1
	sprite_front.texture = TANK_TEX_1
	_crossfade = CrossfadeEngine.new(sprite_back, sprite_front, TANK_CROSSFADE_DURATION)


func _process(delta: float) -> void:
	if _destroyed:
		return

	# Animate treads while the rise tween is moving the tank.
	if _rising:
		_anim_timer += delta
		if _anim_timer >= TANK_ANIM_INTERVAL:
			_anim_timer -= TANK_ANIM_INTERVAL
			_use_tex_2 = not _use_tex_2
			_crossfade.show_texture(TANK_TEX_2 if _use_tex_2 else TANK_TEX_1)

	# Fire at the player once vulnerable and enemy spawning is on.
	if _can_fire and GameBus.enemy_spawning_enabled:
		_fire_timer -= delta
		if _fire_timer <= 0.0:
			_fire_timer = TANK_FIRE_INTERVAL
			_fire()


## Called by garage.gd after the roof slide: rises from the current position
## (the garage body's top edge) until stop_y (px below the way's top edge),
## becomes hittable immediately (even while rising), and opens fire after
## TANK_FIRE_DELAY. spawn_parent receives the enemy bullets (the worldmap).
func deploy(stop_y: float, sprite_scale: Vector2, spawn_parent: Node) -> void:
	_sprite_scale = sprite_scale
	_spawn_parent = spawn_parent
	_is_vulnerable = true
	_rising = true

	var tex_size := TANK_TEX_1.get_size() * _sprite_scale
	collision_shape.shape = RectangleShape2D.new()
	collision_shape.shape.size = Vector2(TANK_VISUAL_WIDTH * _sprite_scale.x, tex_size.y * 0.8)
	collision_shape.position = Vector2(TANK_CENTER_OFFSET * _sprite_scale.x, tex_size.y * 0.5)
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)

	_rise_tween = create_tween()
	_rise_tween.tween_property(self, "position:y", stop_y, (position.y - stop_y) / TANK_RISE_SPEED)
	_rise_tween.finished.connect(_on_rise_finished)

	_fire_timer = TANK_FIRE_DELAY
	_can_fire = true


func _on_rise_finished() -> void:
	_rising = false
	_anim_timer = 0.0
	_use_tex_2 = false
	_crossfade.show_texture(TANK_TEX_1)


func _fire() -> void:
	var player := Player.instance
	if player == null or _spawn_parent == null:
		return
	# Fire from the center of the tank texture toward the player.
	var fire_offset := TANK_TEX_1.get_size() * _sprite_scale * 0.5
	var fire_global := global_position + fire_offset
	var dir := (player.position - fire_global).normalized()
	ObjectPool.spawn_enemy_bullet(_spawn_parent, fire_global, dir)


func _apply_hit_feedback() -> void:
	# Parity with the garage-era tank: every bullet hit counts as exactly one
	# damage (no double-damage bonus), flashing the sprite directly.
	HitFlashHelper.flash(sprite_back, 2)
	Sfx.play(HIT_1)


func _on_killed() -> void:
	_destroyed = true
	_can_fire = false
	_rising = false
	if _rise_tween != null and _rise_tween.is_valid():
		_rise_tween.kill()

	set_deferred("monitoring", false)
	set_deferred("monitorable", false)

	HitFlashHelper.stop_all_flashes_on(sprite_back)

	# Spawn the explosion centered on the tank texture, then hide the tank
	# (it stays part of the garage structure — no queue_free).
	var explosion_center := TANK_TEX_1.get_size() * _sprite_scale * 0.5
	Sfx.play(EXPLOSION_1)
	ObjectPool.spawn_explosion(self, explosion_center, 0.7)
	sprite_back.visible = false
	sprite_front.visible = false


func is_destroyed() -> bool:
	return _destroyed