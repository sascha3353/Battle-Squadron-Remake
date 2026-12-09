extends Control
class_name DevHUD

## Development-only HUD showing performance metrics and game state.
## Toggle with F3 key. Only visible in debug builds.
##
## Uses Performance.get_monitor() for engine metrics and
## Performance.get_custom_monitor() for game-specific metrics
## registered by subsystems (ObjectPool, WorldmapBackground, etc.).

const FONT_SIZE := 14
const LINE_HEIGHT := 18
const PADDING := 8
const BG_COLOR := Color(0.0, 0.0, 0.0, 0.6)
const TEXT_COLOR := Color(0.8, 0.9, 1.0, 1.0)
const WARN_COLOR := Color(1.0, 0.8, 0.2, 1.0)
const BAD_COLOR := Color(1.0, 0.3, 0.3, 1.0)

static var instance: DevHUD = null

var _visible_hud: bool = false
var _bg: ColorRect
var _labels: Array[Label] = []

# Frame-time tracking for instantaneous measurement.
# _frame_times stores the last 90 samples (~1.5 s at 60 FPS) for P99.
var _frame_times: Array[float] = []
const FT_HISTORY_SIZE := 90

# Metric indices — aligned with the order of label_texts in _ready()
enum Metric {
	FPS,
	FRAMETIME,
	VIDEO_MEM,
	NODES,
	DRAW_CALLS,
	RENDER_OBJS,
	PLAYER_BULLETS,
	ENEMY_BULLETS,
	EXPLOSIONS,
	TURRETS,
	SHEDS,
	SPHERES,
	GARAGES,
	PENDING_TILES,
	RESIDENT_TILES,
	TILE_CACHE_SIZE,
	COUNT
}


func _ready() -> void:
	instance = self
	mouse_filter = MOUSE_FILTER_IGNORE

	# Background panel
	_bg = ColorRect.new()
	_bg.color = BG_COLOR
	_bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_bg)

	# Create labels
	var label_texts := [
		"FPS:",
		"Frame time:",
		"Video mem:",
		"Nodes:",
		"Draw calls:",
		"Render objs:",
		"Player bullets:",
		"Enemy bullets:",
		"Explosions:",
		"Turrets:",
		"Sheds:",
		"Spheres:",
		"Garages:",
		"Pending tiles:",
		"Resident tiles:",
		"Cache size:",
	]

	var font := ThemeDB.fallback_font
	for text in label_texts:
		var lbl := Label.new()
		lbl.text = text
		lbl.add_theme_font_override("font", font)
		lbl.add_theme_font_size_override("font_size", FONT_SIZE)
		lbl.add_theme_color_override("font_color", TEXT_COLOR)
		lbl.add_theme_constant_override("line_spacing", 0)
		lbl.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(lbl)
		_labels.append(lbl)

	# Start hidden — toggle with F3
	_visible_hud = false
	hide()
	set_process(false)
	_update_layout()


func _update_layout() -> void:
	var total_height := Metric.COUNT * LINE_HEIGHT + PADDING * 2
	var total_width := 240
	size = Vector2(total_width, total_height)
	_bg.size = size

	for i in range(Metric.COUNT):
		_labels[i].position = Vector2(PADDING, PADDING + i * LINE_HEIGHT)
		_labels[i].size = Vector2(total_width - PADDING * 2, LINE_HEIGHT)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			_visible_hud = not _visible_hud
			visible = _visible_hud
			set_process(_visible_hud)


func _process(delta: float) -> void:
	var fps := Engine.get_frames_per_second()

	# --- Engine metrics via Performance singleton ---

	_set_label(Metric.FPS, "FPS: %d" % fps, _color_for_fps(fps))

	# Instantaneous frame time from the actual _delta, not derived from averaged FPS.
	var frame_time_ms := delta * 1000.0
	_frame_times.append(frame_time_ms)
	if _frame_times.size() > FT_HISTORY_SIZE:
		_frame_times.remove_at(0)

	var ft_color := TEXT_COLOR
	if frame_time_ms > 33.0:
		ft_color = BAD_COLOR
	elif frame_time_ms > 16.67:
		ft_color = WARN_COLOR

	# Compute P99 from recent history.
	var sorted := _frame_times.duplicate()
	sorted.sort()
	var p99_idx: int = max(0, ceil(sorted.size() * 0.99) - 1)
	var p99: float = sorted[p99_idx] if sorted.size() > 0 else frame_time_ms
	_set_label(Metric.FRAMETIME, "Frame time: %.2f ms (P99 %.2f)" % [frame_time_ms, p99], ft_color)

	var vmem_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) as float / (1024.0 * 1024.0)
	_set_label(Metric.VIDEO_MEM, "Video mem: %.1f MiB" % vmem_mb, TEXT_COLOR)

	_set_label(Metric.NODES, "Nodes: %d" % get_tree().get_node_count(), TEXT_COLOR)
	_set_label(Metric.DRAW_CALLS, "Draw calls: %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), TEXT_COLOR)
	_set_label(Metric.RENDER_OBJS, "Render objs: %d" % Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), TEXT_COLOR)

	# --- Game-specific metrics via custom monitors (registered by subsystems) ---

	_set_label(Metric.PLAYER_BULLETS, "Player bullets: %s" % _custom_or("player_bullets_active"), TEXT_COLOR)
	_set_label(Metric.ENEMY_BULLETS, "Enemy bullets: %s" % _custom_or("enemy_bullets_active"), TEXT_COLOR)
	_set_label(Metric.EXPLOSIONS, "Explosions: %s" % _custom_or("explosions_active"), TEXT_COLOR)
	_set_label(Metric.TURRETS, "Turrets: %s" % _custom_or("turrets_active"), TEXT_COLOR)
	_set_label(Metric.SHEDS, "Sheds: %s" % _custom_or("sheds_active"), TEXT_COLOR)
	_set_label(Metric.SPHERES, "Spheres: %s" % _custom_or("spheres_active"), TEXT_COLOR)
	_set_label(Metric.GARAGES, "Garages: %s" % _custom_or("garages_active"), TEXT_COLOR)
	_set_label(Metric.PENDING_TILES, "Pending tiles: %s" % _custom_or("pending_tiles"), TEXT_COLOR)

	_set_label(Metric.TILE_CACHE_SIZE, "Cache size: %s" % _custom_or("tile_cache_size"), TEXT_COLOR)

	var resident_str := "Resident tiles: [?]"
	var wmap = get_node_or_null("/root/Main/WorldmapBackground")
	if wmap != null and wmap.has_method("get_resident_tile_indices"):
		var indices = wmap.get_resident_tile_indices()
		if indices.size() > 10:
			resident_str = "Resident tiles: [%d..%d (%d)]" % [indices[0], indices[-1], indices.size()]
		else:
			resident_str = "Resident tiles: [%s]" % ", ".join(indices.map(func(x): return str(x)))
	_set_label(Metric.RESIDENT_TILES, resident_str, TEXT_COLOR)


func _custom_or(name: String) -> String:
	if not Performance.has_custom_monitor(name):
		return "?"
	var val: Variant = Performance.get_custom_monitor(name)
	if val == null:
		return "?"
	return str(int(val))


func _custom_or_raw(name: String) -> Variant:
	return Performance.get_custom_monitor(name)


func _set_label(idx: int, text: String, color: Color) -> void:
	if idx < _labels.size():
		_labels[idx].text = text
		_labels[idx].add_theme_color_override("font_color", color)


func _color_for_fps(fps: int) -> Color:
	if fps >= 55:
		return TEXT_COLOR
	elif fps >= 30:
		return WARN_COLOR
	else:
		return BAD_COLOR