extends Area2D

## Portal to another level. Blinks between two textures.
## Not an enemy — cannot be destroyed, damaged, or tinted.
## When the player touches its center, shows "ENTERING LEVEL..." and plays level_leave.wav.

const TEXTURE_1 := preload("res://sprites/enterhere/enterhere1.png")
const TEXTURE_2 := preload("res://sprites/enterhere/enterhere2.png")
const BLINK_INTERVAL := 0.5  # seconds between texture swaps

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _blink_timer: float = 0.0
var _showing_texture_1: bool = true
var _triggered: bool = false


func _ready() -> void:
	add_to_group("enterhere")
	sprite.texture = TEXTURE_1
	area_entered.connect(_on_area_entered)

	# Centered circular hitbox covering the sprite's center point.
	var sprite_size := sprite.texture.get_size() * sprite.scale
	var hit_size: float = min(sprite_size.x, sprite_size.y) * 0.6
	collision_shape.shape = CircleShape2D.new()
	collision_shape.shape.radius = hit_size / 2.0
	collision_shape.position = Vector2(sprite_size.x * 0.5, sprite_size.y * 0.5)


func _process(delta: float) -> void:
	if _triggered:
		return
	_blink_timer += delta
	if _blink_timer >= BLINK_INTERVAL:
		_blink_timer = 0.0
		_showing_texture_1 = not _showing_texture_1
		sprite.texture = TEXTURE_1 if _showing_texture_1 else TEXTURE_2


func _on_area_entered(area: Area2D) -> void:
	if _triggered:
		return
	if not area.is_in_group("player"):
		return
	_triggered = true
	InfoLabel.show_info("ENTERING LEVEL...")
	var sfx := Sfx
	if sfx != null:
		sfx.play("res://audio/level_leave.wav")

	# Pause the game for 1 second while the leave sound plays.
	get_tree().paused = true
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 1.0
	timer.pause_mode = 2  # Node.PAUSE_MODE_ALLOW — keeps running while paused
	timer.timeout.connect(func() -> void:
		get_tree().paused = false
		timer.queue_free()
	)
	add_child(timer)
	timer.start()
