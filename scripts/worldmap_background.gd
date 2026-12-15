extends Node2D

## The worldmap orchestrator: owns the scroll position and wires together
## TileStream (tile discovery/cache/threaded loading) and WorldmapSpawner
## (building/enemy slot lifecycle). Rendering of the two visible tile sprites
## also lives here.

@export var scroll_speed := 181.0
@export var min_scroll_speed := 0.0
@export var scroll_speed_step := 100.0
@export var tile_folder := "res://worldmap/"
@export var initial_offset_y := 100.0

const POSITIONS_PATH := "res://data/positions.json"
const PositionsValidator := preload("res://scripts/positions_validator.gd")

var _tiles: TileStream
var _spawner: WorldmapSpawner

var _scroll_y: float = 0.0

# The two visible sprites.
var _sprite_a: Sprite2D = null
var _sprite_b: Sprite2D = null

# Track whether monitors have been registered to avoid double-registration
# on scene reload.
var _monitors_registered: bool = false


func _ready() -> void:
	_tiles = TileStream.new()
	add_child(_tiles)
	_spawner = WorldmapSpawner.new()
	add_child(_spawner)
	_spawner.setup(_tiles)

	# Discover tiles first so _load_positions can bounds-check tile indices.
	if not _tiles.discover(tile_folder):
		push_warning("WorldmapBackground: no tiles found in %s" % tile_folder)
		set_process(false)
		return

	_load_positions(_tiles.tile_count)

	if not _monitors_registered:
		_register_custom_monitors()
		_monitors_registered = true

	_sprite_a = Sprite2D.new()
	_sprite_b = Sprite2D.new()
	_sprite_a.centered = false
	_sprite_b.centered = false
	add_child(_sprite_a)
	add_child(_sprite_b)

	# Load the first tile synchronously to bootstrap the cache.
	var first_tex := _tiles.bootstrap()
	if first_tex == null:
		push_warning("WorldmapBackground: no tiles loaded")
		set_process(false)
		return
	_sprite_a.texture = first_tex

	# Let _process handle the rest: pending tiles will complete, sprites will
	# be updated, and stale evictions will run.  Prime the first frame now so
	# the map is positioned before the first _process tick.
	var window := _tiles.update(_scroll_y)
	_update_sprites(window["base"], window["offset"])
	_spawner.update_all(window["base"], window["offset"], _tiles.tile_height(), self)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode
		var chr: int = event.unicode
		if chr == ord("+") or code == KEY_KP_ADD:
			scroll_speed += scroll_speed_step
			InfoLabel.show_info("SCROLL SPEED: %d" % scroll_speed)
		elif chr == ord("-") or code == KEY_KP_SUBTRACT or code == KEY_MINUS:
			scroll_speed = maxf(scroll_speed - scroll_speed_step, min_scroll_speed)
			InfoLabel.show_info("SCROLL SPEED: %d" % scroll_speed)


func _exit_tree() -> void:
	_spawner.clear_all()

	# Remove custom monitors on exit so scene reload does not double-register.
	if _monitors_registered:
		_remove_custom_monitors()
		_monitors_registered = false


func _process(delta: float) -> void:
	_scroll_y += scroll_speed * delta

	var window := _tiles.update(_scroll_y)
	_update_sprites(window["base"], window["offset"])
	_spawner.update_all(window["base"], window["offset"], _tiles.tile_height(), self)


func _update_sprites(base: int, offset: float) -> void:
	if _sprite_a == null or _sprite_b == null or _tiles.tile_height() <= 0.0 or _tiles.tile_count <= 0:
		return

	var texture_a := _tiles.get_tile_from_cache(base)
	var texture_b := _tiles.get_tile_from_cache(_tiles.normalize_index(base + 1))

	if texture_a != null and _sprite_a.texture != texture_a:
		_sprite_a.texture = texture_a
	if texture_b != null and _sprite_b.texture != texture_b:
		_sprite_b.texture = texture_b

	# Fallback: if the next tile is not ready yet, show the current tile as a placeholder.
	if _sprite_b.texture == null and texture_a != null:
		_sprite_b.texture = texture_a

	_sprite_a.position.y = offset
	_sprite_b.position.y = offset - _tiles.tile_height()


func _load_positions(tile_count: int) -> void:
	var file := FileAccess.open(POSITIONS_PATH, FileAccess.READ)
	if file == null:
		push_error("WorldmapBackground: could not open %s" % POSITIONS_PATH)
		return

	var json_text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(json_text) != OK:
		push_error("WorldmapBackground: failed to parse %s: %s" % [POSITIONS_PATH, json.get_error_message()])
		return

	var data: Dictionary = json.data as Dictionary
	if data == null:
		push_error("WorldmapBackground: %s is not a JSON object" % POSITIONS_PATH)
		return

	# initial_offset applies regardless of entry problems — it controls scroll.
	var offset_from_json: Variant = data.get("initial_offset", 0.0)
	if offset_from_json is float or offset_from_json is int:
		_scroll_y = float(offset_from_json)
	else:
		push_error("WorldmapBackground: 'initial_offset' must be a number")

	# Validate + normalize. Entry-level problems skip just those entries (loudly);
	# the remaining objects still spawn.
	var objects: Array = []
	var problems: Array = PositionsValidator.validate_and_normalize(data, tile_count, objects)
	for problem in problems:
		push_error("WorldmapBackground: %s" % problem)
	if problems.size() > 0:
		push_error("WorldmapBackground: %s — %d problem(s), affected entries were skipped" % [POSITIONS_PATH, problems.size()])

	_spawner.load_objects(objects)


# ---------------------------------------------------------------------------
# Kill marking — thin forwards so the spawned objects' get_parent() calls
# (explosion parent, slot killing) keep working unchanged.
# ---------------------------------------------------------------------------
func mark_turret_slot_killed(slot_key: String) -> void:
	_spawner.mark_slot_killed("turret", slot_key)


func mark_shed_slot_killed(slot_key: String) -> void:
	_spawner.mark_slot_killed("shed", slot_key)


func mark_sphere_slot_killed(slot_key: String) -> void:
	_spawner.mark_slot_killed("sphere", slot_key)


func mark_enterhere_slot_killed(slot_key: String) -> void:
	_spawner.mark_slot_killed("enterhere", slot_key)


func mark_garage_slot_killed(slot_key: String) -> void:
	_spawner.mark_slot_killed("garage", slot_key)


func mark_tracker_slot_killed(slot_key: String) -> void:
	_spawner.mark_slot_killed("tracker", slot_key)


# ---------------------------------------------------------------------------
# Custom performance monitors for DevHUD
# ---------------------------------------------------------------------------
func _register_custom_monitors() -> void:
	# NOTE: Custom monitors must return a non-negative number (Array is
	# not valid).  "resident_tile_indices" is exposed via a normal method
	# that DevHUD calls directly instead.
	Performance.add_custom_monitor("turrets_active", func(): return _spawner.get_count("turret"))
	Performance.add_custom_monitor("sheds_active", func(): return _spawner.get_count("shed"))
	Performance.add_custom_monitor("spheres_active", func(): return _spawner.get_count("sphere"))
	Performance.add_custom_monitor("garages_active", func(): return _spawner.get_count("garage"))
	Performance.add_custom_monitor("pending_tiles", func(): return _tiles.pending_count())
	Performance.add_custom_monitor("tile_cache_size", func(): return _tiles.cache_size())


func _remove_custom_monitors() -> void:
	var names := [
		"turrets_active",
		"sheds_active",
		"spheres_active",
		"garages_active",
		"pending_tiles",
		"tile_cache_size",
	]
	for monitor_name in names:
		if Performance.has_custom_monitor(monitor_name):
			Performance.remove_custom_monitor(monitor_name)


# ---------------------------------------------------------------------------
# DevHUD query methods — called directly, not via Performance monitors.
# ---------------------------------------------------------------------------
func get_turret_count() -> int:
	return _spawner.get_count("turret")


func get_shed_count() -> int:
	return _spawner.get_count("shed")


func get_sphere_count() -> int:
	return _spawner.get_count("sphere")


func get_garage_count() -> int:
	return _spawner.get_count("garage")


## Current absolute worldmap scroll position (px). Increases as the map scrolls.
func get_scroll_y() -> float:
	return _scroll_y


## Height of one worldmap tile in px (0 until TileStream has bootstrapped).
func get_tile_height() -> float:
	if _tiles == null:
		return 0.0
	return _tiles.tile_height()


func get_pending_tile_count() -> int:
	return _tiles.pending_count()


func get_resident_tile_indices() -> Array[int]:
	return _tiles.resident_tile_indices()