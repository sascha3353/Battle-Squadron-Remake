extends Control
class_name InnerCoreLabel

## Centered overlay shown when the player enters the inner core.
## Each line of text gets its own SubViewport so the gold gradient
## applies fully per line. Fades out slowly.

const HOLD_DURATION := 1.0
const FADE_DURATION := 1.0
const OVERLAY_W := 1400.0
const OVERLAY_H := 800.0
const LINE_H := 140.0   # height of each line's viewport (font 80 + padding)
const LINE_GAP := 20.0  # gap between the two lines
const FONT_SIZE := 70
const GAME_FONT := preload("res://fonts/zain.ttf")
const GOLD_GRADIENT := preload("res://resources/gold_gradient.tres")
const GOLD_GRADIENT_SHADER := preload("res://shaders/gold_gradient.gdshader")
const BG_COLOR := Color(0.0, 0.0, 0.0, 0.66)
const BORDER_COLOR := Color(1.0, 1.0, 0.533, 1.0)  # #ff8

static var instance: InnerCoreLabel = null

var _container: Control
var _bg: Panel
var _labels: Array[Label] = []
var _hold_timer: float = 0.0
var _fade_timer: float = 0.0
var _active := false


func _ready() -> void:
	instance = self
	mouse_filter = MOUSE_FILTER_IGNORE

	_container = Control.new()
	_container.name = "Container"
	_container.size = Vector2(OVERLAY_W, OVERLAY_H)
	_container.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_container)

	# Background panel with border
	var style := StyleBoxFlat.new()
	style.bg_color = BG_COLOR
	style.border_width_left = 4
	style.border_width_right = 4
	style.border_width_top = 4
	style.border_width_bottom = 4
	style.border_color = BORDER_COLOR

	_bg = Panel.new()
	_bg.name = "Background"
	_bg.size = Vector2(OVERLAY_W, OVERLAY_H)
	_bg.mouse_filter = MOUSE_FILTER_IGNORE
	_bg.add_theme_stylebox_override("panel", style)
	_bg.modulate.a = 0.0
	_container.add_child(_bg)

	# Two lines stacked vertically, centered in the overlay
	var lines := ["ENTERING THE", "INNER CORE..."]
	var total_h := LINE_H * lines.size() + LINE_GAP * (lines.size() - 1)
	var start_y := (OVERLAY_H - total_h) * 0.5

	var font_variation := FontVariation.new()
	font_variation.base_font = GAME_FONT
	font_variation.spacing_glyph = 4

	for i in lines.size():
		var line_y := start_y + i * (LINE_H + LINE_GAP)

		var viewport_container := SubViewportContainer.new()
		viewport_container.name = "ViewportContainer%d" % i
		viewport_container.mouse_filter = MOUSE_FILTER_IGNORE
		viewport_container.position = Vector2(0.0, line_y)
		viewport_container.size = Vector2(OVERLAY_W, LINE_H)

		var mat := ShaderMaterial.new()
		mat.shader = GOLD_GRADIENT_SHADER
		mat.set_shader_parameter("gradient", GOLD_GRADIENT)
		viewport_container.material = mat
		_container.add_child(viewport_container)

		var sub_viewport := SubViewport.new()
		sub_viewport.name = "SubViewport%d" % i
		sub_viewport.transparent_bg = true
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sub_viewport.size = Vector2i(int(OVERLAY_W), int(LINE_H))
		viewport_container.add_child(sub_viewport)

		var label := Label.new()
		label.name = "Label%d" % i
		label.text = lines[i]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.size = Vector2(OVERLAY_W, LINE_H)
		label.add_theme_font_override("font", font_variation)
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_outline_color", Color(0.25, 0.05, 0.03))
		label.add_theme_constant_override("outline_size", 16)
		label.self_modulate.a = 0.0
		sub_viewport.add_child(label)
		_labels.append(label)

	resized.connect(_update_position)
	_update_position()


func _update_position() -> void:
	var screen := ScreenBounds.size
	_container.position = Vector2(
		(screen.x - OVERLAY_W) * 0.5,
		(screen.y - OVERLAY_H) * 0.5
	)


func _exit_tree() -> void:
	if instance == self:
		instance = null


static func show_overlay() -> void:
	if instance:
		instance._bg.modulate.a = 1.0
		for label: Label in instance._labels:
			label.self_modulate.a = 1.0
		instance._hold_timer = HOLD_DURATION
		instance._fade_timer = FADE_DURATION
		instance._active = true


func _process(delta: float) -> void:
	if not _active:
		return
	if _hold_timer > 0.0:
		_hold_timer -= delta
	else:
		_fade_timer -= delta
		var a := maxf(0.0, _fade_timer / FADE_DURATION)
		_bg.modulate.a = a
		for label: Label in _labels:
			label.self_modulate.a = a
		if _fade_timer <= 0.0:
			_active = false
