extends Node2D

## Portal / level-transition marker placed on the worldmap.
## Does not move or fire. Blinks between enterhere1.png and enterhere2.png.
## Detects player touch via its DetectionArea child (layer 4, mask 1).

const BLINK_INTERVAL := 0.35
const BLINK_INTERVAL_RANDOM := 0.05

@onready var detection_area: Area2D = $DetectionArea
@onready var sprite: Sprite2D = $DetectionArea/Sprite2D

var _texture_a: Texture2D = null
var _texture_b: Texture2D = null

var _blink_timer: float = 0.0


func _ready() -> void:
	add_to_group("enterhere_portal")

	_texture_a = preload("res://sprites/enterhere/enterhere1.png")
	_texture_b = preload("res://sprites/enterhere/enterhere2.png")

	if sprite.texture == null:
		sprite.texture = _texture_a

	# Build a small circular collision shape at the sprite's center for player touch detection.
	var shape := CircleShape2D.new()
	shape.radius = 32.0
	detection_area.get_node("CollisionShape2D").shape = shape

	_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)


func _process(delta: float) -> void:
	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 200 or position.y < -200:
		queue_free()

	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_timer = BLINK_INTERVAL + randf_range(-BLINK_INTERVAL_RANDOM, BLINK_INTERVAL_RANDOM)
		if sprite.texture == _texture_a:
			sprite.texture = _texture_b
		else:
			sprite.texture = _texture_a
