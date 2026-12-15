extends Node2D

const Enemy1Scene := preload("res://scenes/enemy1.tscn")
const Enemy2Scene := preload("res://scenes/enemy2.tscn")
const Enemy3Scene := preload("res://scenes/enemy3.tscn")
const Enemy4Scene := preload("res://scenes/enemy4.tscn")
const VaultScene := preload("res://scenes/vault.tscn")
const JSON_PATH := "res://data/spawnlist.json"
const SpawnlistValidator := preload("res://scripts/spawnlist_validator.gd")

var _initial_delay: float = 7.0
var _start_at: int = 0
var _spawn_entries: Array = []
var _current_entry_index: int = 0
var _elapsed_time: float = 0.0
var _initial_delay_done: bool = false
var _load_ok: bool = false

var _entry_active: bool = false
var _active_entry: Dictionary = {}
var _entry_remaining_count: int = 0
var _entry_delay_each: float = 0.0
var _xpos_queue: Array[float] = []

var _spawn_timer: Timer

# Enemy2 formation state
var _enemy2_formation_y: float = 200.0
var _enemy2_formation_index: int = 0
var _enemy2_visible_left: float = 0.0

# Enemy3 side alternation
var _enemy3_side: int = 0
var _enemy_spawning_enabled: bool = true


# Sibling that owns the worldmap scroll position. Position-based spawn
# entries (tile/ypos) read scroll_y and tile height from it.
var _worldmap: Node2D = null


func _ready() -> void:
	_load_spawn_list()

	_worldmap = get_parent().get_node_or_null("WorldmapBackground")
	if _worldmap == null:
		push_warning("enemy_spawner: no 'WorldmapBackground' sibling — position-based spawn entries (tile/ypos) will never trigger")

	_spawn_timer = Timer.new()
	_spawn_timer.one_shot = true
	_spawn_timer.timeout.connect(_on_spawn_timeout)
	add_child(_spawn_timer)

	_prewarm_enemy1()


func _load_spawn_list() -> void:
	var file := FileAccess.open(JSON_PATH, FileAccess.READ)
	if file == null:
		push_error("enemy_spawner: could not open %s" % JSON_PATH)
		return

	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_error("enemy_spawner: failed to parse %s: %s" % [JSON_PATH, json.get_error_message()])
		return

	# Validate + normalize (strict: any problem disables the spawner).
	var problems: Array = SpawnlistValidator.validate_and_normalize(json.data, _spawn_entries)
	if problems.size() > 0:
		for problem in problems:
			push_error("enemy_spawner: %s" % problem)
		push_error("enemy_spawner: %s — spawner disabled (%d problems)" % [JSON_PATH, problems.size()])
		_spawn_entries = []
		return

	_initial_delay = float(json.data.get("initial_delay", 7.0))
	_start_at = int(json.data.get("start_at", 0))
	_load_ok = true


func _prewarm_enemy1() -> void:
	var dummy := Enemy1Scene.instantiate()
	add_child(dummy)
	dummy.position = Vector2(-9999, -9999)
	# Wait until after the first frame is actually drawn to the GPU,
	# ensuring the SubViewport's World3D, Camera3D, Sprite3D shader,
	# and render targets are fully initialized.
	# RenderingServer.frame_post_draw fires after GPU work completes.
	RenderingServer.frame_post_draw.connect(
		func() -> void:
			if is_instance_valid(dummy):
				dummy.queue_free(),
		CONNECT_ONE_SHOT
	)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E:
				_set_enemy_spawning_enabled(not _enemy_spawning_enabled)
			KEY_V:
				if _enemy_spawning_enabled:
					_spawn_vault(1400.0)
			KEY_F:
				if _enemy_spawning_enabled:
					_debug_spawn_enemy4()


func _set_enemy_spawning_enabled(enabled: bool) -> void:
	if _enemy_spawning_enabled == enabled:
		return

	_enemy_spawning_enabled = enabled
	GameBus.enemy_spawning_enabled = enabled
	if not enabled:
		if _spawn_timer and not _spawn_timer.is_stopped():
			_spawn_timer.stop()
		InfoLabel.show_info("ENEMY SPAWNING: OFF")
		return

	if _entry_active and _entry_remaining_count > 0:
		_spawn_timer.start(_entry_delay_each)
	InfoLabel.show_info("ENEMY SPAWNING: ON")


func _process(delta: float) -> void:
	if not _load_ok or not _enemy_spawning_enabled:
		return

	_elapsed_time += delta

	if not _initial_delay_done:
		if _elapsed_time >= _initial_delay:
			_initial_delay_done = true
			# start_at is bounds-checked by SpawnlistValidator.
			_elapsed_time = _spawn_entries[_start_at]["time"]
			_current_entry_index = _start_at
			# Skip position-driven entries whose spawn point is already behind
			# the current scroll position (e.g. when initial_offset in
			# positions.json starts the map scrolled past them).
			while _current_entry_index < _spawn_entries.size():
				var entry: Dictionary = _spawn_entries[_current_entry_index]
				if entry.has("ypos") and _worldmap != null:
					var tile_height: float = _worldmap.get_tile_height()
					if tile_height > 0.0:
						var internal_tile: int = int(entry.get("tile", 0)) - 1
						var trigger_y: float = internal_tile * tile_height + float(entry.get("ypos", 0.0))
						if _worldmap.get_scroll_y() >= trigger_y:
							_current_entry_index += 1
							continue
				break
		return

	if not _entry_active and _current_entry_index < _spawn_entries.size():
		var entry: Dictionary = _spawn_entries[_current_entry_index]
		# Only position-driven entries (those defining both tile and ypos)
		# are spawned. Timer-only entries are skipped entirely.
		if int(entry.get("tile", -1)) < 0:
			_current_entry_index += 1
			return
		if _entry_is_due(entry):
			_start_entry(entry)
			_current_entry_index += 1


## Whether a spawn entry should start now. Entries carrying 'tile' + 'ypos'
## are position-driven: they trigger once scroll_y reaches
## tile * tile_height + ypos (i.e. the tile has scrolled down by ypos px);
## 'time' is ignored for them. Timer-driven entries use 'time' as before.
## The first enemy of a group spawns immediately when the entry becomes due;
## remaining ones still follow on delay_each. Sprite entry positions are
## unchanged — ypos does not set the on-screen position.
func _entry_is_due(entry: Dictionary) -> bool:
	if entry.has("ypos"):
		if _worldmap == null:
			return false
		var tile_height: float = _worldmap.get_tile_height()
		if tile_height <= 0.0:
			return false
		# Internal offset: JSON 'tile' value minus 1 aligns the trigger with
		# the tile that the user sees entering at the top of the screen.
		var internal_tile: int = int(entry.get("tile", 0)) - 1
		var trigger_y: float = internal_tile * tile_height + float(entry.get("ypos", 0.0))
		return _worldmap.get_scroll_y() >= trigger_y
	return _elapsed_time >= entry["time"]


func _start_entry(entry: Dictionary) -> void:
	_active_entry = entry
	_entry_remaining_count = entry["count"]
	_entry_delay_each = entry["delay_each"]
	_entry_active = true

	# Normalized entries carry a ready-to-use xpos queue (may be empty).
	_xpos_queue = (entry["xpos"] as Array).duplicate()

	# Reset formation state for enemy2 groups
	if entry["type"] == "enemy2":
		_enemy2_formation_y = 200.0
		_enemy2_formation_index = 0
		_enemy2_visible_left = ScreenBounds.visible_left()

	# Reset side alternation for enemy3 groups
	if entry["type"] == "enemy3":
		_enemy3_side = 0

	# Spawn first one immediately
	_spawn_current_of_entry()
	_entry_remaining_count -= 1

	if _entry_remaining_count > 0:
		_spawn_timer.start(_entry_delay_each)
	else:
		_entry_active = false


func _on_spawn_timeout() -> void:
	if not _entry_active:
		return

	_spawn_current_of_entry()
	_entry_remaining_count -= 1

	if _entry_remaining_count > 0:
		_spawn_timer.start(_entry_delay_each)
	else:
		_entry_active = false


func _pop_next_xpos() -> float:
	if _xpos_queue.is_empty():
		return -1.0
	return _xpos_queue.pop_front()


func _spawn_current_of_entry() -> void:
	var type: String = _active_entry["type"]
	match type:
		"enemy1":
			var enemy := Enemy1Scene.instantiate()
			enemy.xpos = _pop_next_xpos()
			add_child(enemy)
		"enemy2":
			_spawn_enemy2()
		"enemy3":
			var enemy := Enemy3Scene.instantiate()
			enemy.xpos = _pop_next_xpos()
			enemy.spawn_side = _enemy3_side
			add_child(enemy)
			_enemy3_side = 0 if _enemy3_side == 1 else 1
		"enemy4":
			_spawn_enemy4()
		"vault":
			_spawn_vault()
		_:
			# Cannot happen: SpawnlistValidator only lets known types through.
			push_error("enemy_spawner: unknown entry type '%s'" % type)


func _spawn_enemy2() -> void:
	var direction: String = _active_entry.get("direction", "left")
	var side := -1 if direction == "left" else 1

	var enemy := Enemy2Scene.instantiate()
	enemy.spawn_side = side
	enemy.formation_y = _enemy2_formation_y
	enemy.formation_index = _enemy2_formation_index
	enemy.formation_visible_left = _enemy2_visible_left
	_enemy2_formation_index += 1
	add_child(enemy)


func _spawn_enemy4() -> void:
	var enemy := Enemy4Scene.instantiate()
	enemy.xpos = _pop_next_xpos()
	add_child(enemy)


func _spawn_vault(forced_xpos: float = -1.0) -> void:
	if get_tree().get_first_node_in_group("vault") != null \
			or get_tree().get_first_node_in_group("vault_item") != null:
		return
	var vault := VaultScene.instantiate()
	vault.xpos = forced_xpos if forced_xpos >= 0.0 else _pop_next_xpos()
	add_child(vault)


func _debug_spawn_enemy4() -> void:
	_spawn_enemy4()
