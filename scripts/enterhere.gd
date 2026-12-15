extends Area2D

## Portal to another level. Blinks between two textures.
## Not an enemy — cannot be destroyed, damaged, or tinted.
## When the player touches its center, shows "ENTERING LEVEL..." and plays level_leave.wav.

const TEXTURE_1 := preload("res://sprites/enterhere/enterhere1.png")
const TEXTURE_2 := preload("res://sprites/enterhere/enterhere2.png")
const BLINK_INTERVAL := 0.5  # seconds between texture swaps

@onready var sprite: Sprite2D = $Sprite2D

var _blink_timer: float = 0.0
var _showing_texture_1: bool = true
var _triggered: bool = false


func _ready() -> void:
	add_to_group("enterhere")
	sprite.texture = TEXTURE_1
	area_entered.connect(_on_area_entered)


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
