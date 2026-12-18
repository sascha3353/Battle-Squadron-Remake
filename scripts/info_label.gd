extends Control
class_name InfoLabel

## General-purpose HUD info label with gold gradient effect.
## Call InfoLabel.show_info(text) from anywhere.

const HOLD_DURATION := 2.0   # seconds at full opacity before fading
const FADE_DURATION := 0.3   # seconds to fade out
const GOLD_GRADIENT := preload("res://resources/gold_gradient.tres")
const GOLD_GRADIENT_SHADER := preload("res://shaders/gold_gradient.gdshader")
const GAME_FONT := preload("res://fonts/zain.ttf")
const RIGHT_PADDING := 20
const BOTTOM_PADDING := 8
const VIEWPORT_EXTRA := 4

static var instance: InfoLabel = null

var _viewport_container: SubViewportContainer
var _sub_viewport: SubViewport
var _label: Label
var _hold_timer: float = 0.0
var _fade_timer: float = 0.0
var _active := false


func _ready() -> void:
	# Create SubViewportContainer (Control that holds the rendered viewport)
	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "ViewportContainer"
	_viewport_container.mouse_filter = MOUSE_FILTER_IGNORE
	_viewport_container.anchors_preset = Control.PRESET_FULL_RECT
	add_child(_viewport_container)

	# Create SubViewport
	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "SubViewport"
	_sub_viewport.transparent_bg = true
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_sub_viewport)

	# Create the inner Label
	_label = Label.new()
	_label.name = "Label"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color(0.25, 0.05, 0.03))
	_label.add_theme_constant_override("outline_size", 12)
	_label.add_theme_font_size_override("font_size", 42)
	_label.add_theme_font_override("font", GAME_FONT)
	_sub_viewport.add_child(_label)

	# Set up the gold gradient shader on the ViewportContainer
	var mat := ShaderMaterial.new()
	mat.shader = GOLD_GRADIENT_SHADER
	mat.set_shader_parameter("gradient", GOLD_GRADIENT)
	_viewport_container.material = mat

	resized.connect(_update_size)
	_update_size()

	instance = self
	_label.self_modulate.a = 0.0


func _update_size() -> void:
	var s := size
	_viewport_container.size = s + Vector2(0, VIEWPORT_EXTRA)
	_sub_viewport.size = s + Vector2(0, VIEWPORT_EXTRA)
	_label.size = s - Vector2(RIGHT_PADDING, BOTTOM_PADDING)


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Show a message. Resets timer if already visible.
static func show_info(msg: String) -> void:
	if instance:
		instance._label.text = msg
		instance._label.self_modulate.a = 1.0
		instance._label.add_theme_constant_override("outline_size", 12)
		instance._hold_timer = HOLD_DURATION
		instance._fade_timer = FADE_DURATION
		instance._active = true


## Show a message with no hold delay — starts fading immediately.
static func show_info_no_delay(msg: String) -> void:
	if instance:
		instance._label.text = msg
		instance._label.self_modulate.a = 1.0
		instance._label.add_theme_constant_override("outline_size", 12)
		instance._hold_timer = 0.0
		instance._fade_timer = FADE_DURATION
		instance._active = true


## Hide the info label immediately.
static func hide_info() -> void:
	if instance:
		instance._label.self_modulate.a = 0.0
		instance._active = false


func _process(delta: float) -> void:
	if not _active:
		return

	if _hold_timer > 0.0:
		_hold_timer -= delta
	else:
		_fade_timer -= delta
		var fade_progress := maxf(0.0, _fade_timer / FADE_DURATION)
		_label.self_modulate.a = fade_progress
		_label.add_theme_constant_override("outline_size", int(12.0 * fade_progress))
		if _fade_timer <= 0.0:
			_active = false