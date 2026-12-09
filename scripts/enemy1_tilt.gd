extends Control

const TILT_SPEED := 180.0
const TILT_AMOUNT := 25.0

const TILT_STEPS := [-100.0, -66.0, -33.0, 0.0, 33.0, 66.0, 100.0]

@onready var sprite: Sprite2D = $Sprite2D
@onready var sprite3d: Sprite3D = $SubViewport/Node3D/Sprite3D

var _current_step: int = 3  # start at 0%


func _ready() -> void:
	sprite.centered = true
	resized.connect(_center_sprite)
	_center_sprite()
	_apply_step()


func _center_sprite() -> void:
	sprite.position = size / 2.0


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_left"):
		_current_step = max(_current_step - 1, 0)
		_apply_step()
	elif Input.is_action_just_pressed("ui_right"):
		_current_step = min(_current_step + 1, TILT_STEPS.size() - 1)
		_apply_step()


func _apply_step() -> void:
	var target_rotation: float = TILT_STEPS[_current_step] / 100.0 * TILT_AMOUNT
	sprite3d.rotation_degrees.y = move_toward(sprite3d.rotation_degrees.y, target_rotation, TILT_SPEED * 10.0)
