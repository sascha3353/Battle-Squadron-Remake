class_name WorldmapSpawner
extends Node

## Spawns and manages the worldmap buildings/enemies (turret, shed, sphere,
## garage, tracker) from the normalized entries produced by
## positions_validator.gd. One generic slot lifecycle for all types:
## build needed slots -> remove stale -> spawn missing -> reposition.
## Spawned objects become children of the worldmap node passed to update_all()
## so their get_parent() (explosion parent, kill marking) keeps working.

const TURRET_SCENE := preload("res://scenes/turret.tscn")
const SHED_SCENE := preload("res://scenes/shed.tscn")
const SPHERE_SCENE := preload("res://scenes/sphere.tscn")
const GARAGE_SCENE := preload("res://scenes/garage.tscn")
const TRACKER_SCENE := preload("res://scenes/tracker.tscn")
const ENTERHERE_SCENE := preload("res://scenes/enterhere.tscn")

var _tiles: TileStream

# Per-type position buckets: tile_idx -> Array[Dictionary] (normalized entries).
var _turret_positions: Dictionary = {}
var _shed_positions: Dictionary = {}
var _sphere_positions: Dictionary = {}
var _garage_positions: Dictionary = {}
var _tracker_positions: Dictionary = {}
var _tracker2_positions: Dictionary = {}
var _enterhere_positions: Dictionary = {}

# Live instances per type.
var _turrets: Array[Area2D] = []
var _sheds: Array[Area2D] = []
var _spheres: Array[Area2D] = []
var _garages: Array[Area2D] = []
var _trackers: Array[Area2D] = []
var _tracker2s: Array[Area2D] = []
var _enterheres: Array[Area2D] = []

# slot_key -> true once destroyed (never respawns).
var _turret_killed_slots: Dictionary = {}
var _shed_killed_slots: Dictionary = {}
var _sphere_killed_slots: Dictionary = {}
var _garage_killed_slots: Dictionary = {}
var _tracker_killed_slots: Dictionary = {}
var _tracker2_killed_slots: Dictionary = {}
var _enterhere_killed_slots: Dictionary = {}

# Per-type lifecycle configs, built in _ready.
var _types: Array[Dictionary] = []


func _ready() -> void:
	_types = [
		{
			"type": "turret", "scene": TURRET_SCENE,
			"positions": _turret_positions, "live": _turrets, "killed": _turret_killed_slots,
			"meta": "worldmap_turret", "spawn_meta": Callable(), "post_reposition": Callable(),
		},
		{
			"type": "shed", "scene": SHED_SCENE,
			"positions": _shed_positions, "live": _sheds, "killed": _shed_killed_slots,
			"meta": "worldmap_shed", "spawn_meta": Callable(), "post_reposition": Callable(),
		},
		{
			"type": "sphere", "scene": SPHERE_SCENE,
			"positions": _sphere_positions, "live": _spheres, "killed": _sphere_killed_slots,
			"meta": "worldmap_sphere", "spawn_meta": Callable(), "post_reposition": Callable(),
		},
		{
			"type": "garage", "scene": GARAGE_SCENE,
			"positions": _garage_positions, "live": _garages, "killed": _garage_killed_slots,
			"meta": "worldmap_garage", "spawn_meta": _garage_spawn_meta, "post_reposition": Callable(),
		},
		{
			"type": "tracker", "scene": TRACKER_SCENE,
			"positions": _tracker_positions, "live": _trackers, "killed": _tracker_killed_slots,
			"meta": "worldmap_tracker", "spawn_meta": _tracker_spawn_meta, "post_reposition": _tracker_post_reposition,
		},
		{
			"type": "tracker2", "scene": TRACKER_SCENE,
			"positions": _tracker2_positions, "live": _tracker2s, "killed": _tracker2_killed_slots,
			"meta": "worldmap_tracker", "spawn_meta": _tracker_spawn_meta, "post_reposition": _tracker_post_reposition,
		},
		{
			"type": "enterhere", "scene": ENTERHERE_SCENE,
			"positions": _enterhere_positions, "live": _enterheres, "killed": _enterhere_killed_slots,
			"meta": "worldmap_enterhere", "spawn_meta": Callable(), "post_reposition": Callable(),
		},
	]


func setup(tiles: TileStream) -> void:
	_tiles = tiles


func load_objects(objects: Array) -> void:
	# Bucket normalized positions-validator entries per type.
	for obj in objects:
		var tile_idx: int = obj["tile"]
		match obj["type"]:
			"shed":
				_append_to(_shed_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
				})
			"sphere":
				_append_to(_sphere_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
				})
			"tracker":
				_append_to(_tracker_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
					"disty": obj["disty"], "distx": obj["distx"], "actionpos": obj["actionpos"],
					"stopat": obj["stopat"], "hide_at_start": obj["hide_at_start"], "hide_at_dest": obj["hide_at_dest"],
					"return": obj["return"],
				})
			"tracker2":
				_append_to(_tracker2_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
					"disty": obj["disty"], "distx": obj["distx"], "actionpos": obj["actionpos"],
					"stopat": obj["stopat"], "hide_at_start": obj["hide_at_start"], "hide_at_dest": obj["hide_at_dest"],
					"return": obj["return"],
				})
			"garage":
				_append_to(_garage_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
					"sprite": obj["variant"], "actionpos": obj["actionpos"],
				})
			"turret":
				_append_to(_turret_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
				})
			"enterhere":
				_append_to(_enterhere_positions, tile_idx, {
					"pos": obj["pos"], "transition": obj["transition"],
				})


func _append_to(bucket: Dictionary, tile_idx: int, entry: Dictionary) -> void:
	if not bucket.has(tile_idx):
		bucket[tile_idx] = []
	bucket[tile_idx].append(entry)


func update_all(base: int, offset: float, tile_height: float, container: Node) -> void:
	for cfg in _types:
		_update_type(cfg, base, offset, tile_height, container)


func mark_slot_killed(type: String, slot_key: String) -> void:
	match type:
		"turret":
			_turret_killed_slots[slot_key] = true
		"shed":
			_shed_killed_slots[slot_key] = true
		"sphere":
			_sphere_killed_slots[slot_key] = true
		"garage":
			_garage_killed_slots[slot_key] = true
		"tracker":
			_tracker_killed_slots[slot_key] = true
		"tracker2":
			_tracker2_killed_slots[slot_key] = true
		"enterhere":
			# enterhere cannot be destroyed; this is a no-op.
			pass


func get_count(type: String) -> int:
	match type:
		"turret":
			return _turrets.size()
		"shed":
			return _sheds.size()
		"sphere":
			return _spheres.size()
		"garage":
			return _garages.size()
		"tracker":
			return _trackers.size()
		"tracker2":
			return _tracker2s.size()
		"enterhere":
			return _enterheres.size()
	return 0


func clear_all() -> void:
	for live in [_turrets, _sheds, _spheres, _garages, _trackers, _tracker2s, _enterheres]:
		for node: Area2D in live:
			if is_instance_valid(node):
				node.queue_free()
		live.clear()



func _update_type(cfg: Dictionary, base: int, offset: float, tile_height: float, container: Node) -> void:
	if tile_height <= 0.0 or _tiles.tile_count <= 0 or cfg["positions"].is_empty():
		return

	# Build needed_slots: a Dictionary mapping Vector2i(tile_idx, pos_idx) to the
	# entry dict.  This represents every instance of this type we need right now.
	var needed_slots: Dictionary = {}
	for tile_idx in cfg["positions"].keys():
		var entries: Array = cfg["positions"][tile_idx]
		for pos_idx in range(entries.size()):
			var entry: Dictionary = entries[pos_idx]
			var is_transition: bool = entry.get("transition", false)

			# Determine the lookahead range where this object should be alive.
			# Normal objects: alive from base-1 through base+CACHE_LOOKAHEAD
			# Transition objects: alive from base-2 through base+CACHE_LOOKAHEAD
			var look_start := -2 if is_transition else -1
			var alive := false
			for look in range(look_start, TileStream.CACHE_LOOKAHEAD + 1):
				if _tiles.normalize_index(base + look) == tile_idx:
					alive = true
					break
			if not alive:
				continue

			needed_slots[Vector2i(tile_idx, pos_idx)] = entry

	# Remove objects whose slots are no longer needed
	var live: Array = cfg["live"]
	var i := 0
	while i < live.size():
		# Untyped read: a killed tracker queue_free()s itself while still in
		# this typed array, and assigning a freed instance to an Area2D-typed
		# variable throws before the validity check below can run.
		var node = live[i]
		if not is_instance_valid(node):
			live.remove_at(i)
			continue
		var area := node as Area2D
		var tile_idx: int = area.get_meta("tile_idx", -1)
		var pos_idx: int = area.get_meta("pos_idx", -1)
		var slot_id := Vector2i(tile_idx, pos_idx)
		if needed_slots.has(slot_id):
			needed_slots.erase(slot_id)
			i += 1
		elif area.has_method("is_destroyed") and area.is_destroyed():
			# Keep destroyed wrecks alive so they remain on the map; they are
			# repositioned below and never respawn.
			i += 1
		else:
			area.queue_free()
			live.remove_at(i)

	# Spawn new objects for any needed slots that don't have one yet
	for key in needed_slots.keys():
		var slot_id: Vector2i = key as Vector2i
		var tile_idx: int = slot_id.x
		var pos_idx: int = slot_id.y
		var slot_key := "%d:%d" % [tile_idx, pos_idx]
		if cfg["killed"].has(slot_key):
			continue  # this slot was destroyed; do not respawn it
		var entry: Dictionary = needed_slots[slot_id]
		var node: Area2D = cfg["scene"].instantiate()
		node.set_meta("slot_key", slot_key)
		node.set_meta("tile_idx", tile_idx)
		node.set_meta("pos_idx", pos_idx)
		node.set_meta(cfg["meta"], true)
		var spawn_meta: Callable = cfg["spawn_meta"]
		if spawn_meta.is_valid():
			spawn_meta.call(node, entry)
		node.set_meta("sprite_type", cfg["type"])
		container.add_child(node)
		live.append(node)

	# Update positions of all active objects
	i = 0
	while i < live.size():
		# Untyped read + validity check first (same freed-instance reasoning
		# as the removal loop above).
		var node = live[i]
		if not is_instance_valid(node):
			live.remove_at(i)
			continue
		var area := node as Area2D
		var tile_idx: int = area.get_meta("tile_idx", -1)
		var pos_idx: int = area.get_meta("pos_idx", -1)
		if tile_idx < 0 or pos_idx < 0:
			i += 1
			continue
		var entries: Array = cfg["positions"].get(tile_idx, [])
		if pos_idx >= entries.size():
			i += 1
			continue
		var entry: Dictionary = entries[pos_idx]
		var pos: Vector2 = entry["pos"]
		var tile_ahead := _get_tile_ahead(tile_idx, base)
		# The Y formula works for both positive and negative tile_ahead values:
		#   tile_ahead=0  -> offset + pos.y (on base tile)
		#   tile_ahead=-1 -> offset + tile_height + pos.y (one tile below screen)
		# This gives a continuous, seamless scroll across tile boundaries.
		var y := offset - float(tile_ahead) * tile_height + pos.y
		area.position = Vector2(pos.x, y)
		var post_reposition: Callable = cfg["post_reposition"]
		if post_reposition.is_valid():
			post_reposition.call(area, entry)
		i += 1


func _get_tile_ahead(tile_idx: int, base: int) -> int:
	# Returns how many tiles ahead/behind `base` the given tile_idx is.
	# 0 = base tile, -1 = one tile below, 1 = one tile above, etc.
	for look in range(-2, TileStream.CACHE_LOOKAHEAD + 1):
		if _tiles.normalize_index(base + look) == tile_idx:
			return look
	return TileStream.CACHE_LOOKAHEAD + 1


func _garage_spawn_meta(node: Area2D, entry: Dictionary) -> void:
	node.set_meta("sprite_variant", entry.get("sprite", "garage1"))
	node.set_meta("actionpos", entry.get("actionpos", 1.0))


func _tracker_spawn_meta(node: Area2D, entry: Dictionary) -> void:
	node.set_meta("disty", entry.get("disty", 0.0))
	node.set_meta("distx", entry.get("distx", 0.0))
	node.set_meta("actionpos", entry.get("actionpos", 0.0))
	node.set_meta("stopat", entry.get("stopat", 0.0))
	node.set_meta("hide_at_start", entry.get("hide_at_start", true))
	node.set_meta("hide_at_dest", entry.get("hide_at_dest", true))
	node.set_meta("return", entry.get("return", false))


func _tracker_post_reposition(node: Area2D, entry: Dictionary) -> void:
	# Start move when the tracker first appears on screen (entering from top).
	# actionpos controls how far in: 0.5 = when top half is visible.
	var movetime: float = entry.get("actionpos", 0.0)
	if movetime > 0.0 and not node.get_meta("move_started", false):
		var screen_size := ScreenBounds.size
		if node.position.y > -50.0 and node.position.y < screen_size.y + 50.0:
			if not node.has_meta("_move_origin_y"):
				node.set_meta("_move_origin_y", node.position.y)
			if (node.position.y - node.get_meta("_move_origin_y")) >= movetime:
				node.set_meta("move_started", true)