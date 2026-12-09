class_name TileStream
extends Node

## Streams the worldmap tile textures: folder discovery, a bounded decoded
## cache (CACHE_BUDGET resident tiles), threaded loading with a per-frame
## admission cap, and eviction outside the needed window. Pure infrastructure —
## game objects live in WorldmapSpawner, rendering in WorldmapBackground.

const CACHE_BUDGET := 3

## Derived from CACHE_BUDGET so tuning one always affects the other.
## With CACHE_BUDGET=3 the window is [base, base + CACHE_LOOKAHEAD].
const CACHE_LOOKAHEAD := CACHE_BUDGET - 1

## Maximum completed tile loads per frame to avoid upload spikes.
const MAX_TILE_LOADS_PER_FRAME := 1

var tile_folder := "res://worldmap/"
var tile_count: int = 0
var first_tile: int = 0

# Maps logical index (0..tile_count-1) -> Texture2D for tiles currently in the
# cache window.  At most CACHE_BUDGET entries exist at any time.
var _tile_cache: Dictionary = {}

# Ordered list of indices whose threaded load is in progress.
var _pending_queue: Array[int] = []

# Tiles that failed to load (permanent miss).
var _failed_tiles: Array[bool] = []

# Stored separately from _tile_cache to avoid coupling cache logic to discovery.
var _tile_indices: Array[int] = []

# Track the last base tile so we know when to enqueue the next one.
var _last_base_index: int = -1

var _tile_height: float = 0.0


## Scans tile_folder for tile_N.png files. Also sizes _failed_tiles.
func discover(folder: String) -> bool:
	tile_folder = folder
	var dir := DirAccess.open(tile_folder)
	if dir == null:
		return false

	var indices: Array[int] = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.begins_with("tile_") and file_name.ends_with(".png"):
			var number_part := file_name.trim_prefix("tile_").trim_suffix(".png")
			if number_part.is_valid_int():
				indices.append(number_part.to_int())
		file_name = dir.get_next()
	dir.list_dir_end()

	if indices.is_empty():
		return false

	indices.sort()
	_tile_indices = indices
	tile_count = indices.size()
	first_tile = indices[0]
	_failed_tiles.resize(tile_count)
	_failed_tiles.fill(false)
	return true


## Loads tile 0 synchronously to bootstrap the cache, then queues tiles 1 and 2.
## Returns the tile 0 texture (null on failure).
func bootstrap() -> Texture2D:
	# Use CACHE_MODE_IGNORE so Godot's global resource cache does not
	# accumulate every tile we ever reference.
	var first_tex := _load_tile_sync(0)
	if first_tex == null:
		return null

	_tile_height = float(first_tex.get_height())
	_tile_cache[0] = first_tex
	_queue_tile(1)
	_queue_tile(2)
	_last_base_index = 0
	return first_tex


## Cache housekeeping for the current scroll position (consume completed
## threaded loads, enqueue the next tile on base change, evict stale tiles).
## Returns {base: int, offset: float} for the visible window.
func update(scroll_y: float) -> Dictionary:
	# Consume at most MAX_TILE_LOADS_PER_FRAME completed tiles.
	if not _pending_queue.is_empty():
		_update_pending_tiles()

	var raw_base := floori(scroll_y / _tile_height)
	var base := normalize_index(raw_base)
	var offset := fposmod(scroll_y, _tile_height)

	# On base-tile change, enqueue the next tile forward.
	if base != _last_base_index:
		# The needed window is [base, base + CACHE_LOOKAHEAD].
		# Ensure the farthest-ahead tile is queued.
		var next_idx := normalize_index(base + CACHE_LOOKAHEAD)
		if _tile_cache.get(next_idx) == null and not _pending_queue.has(next_idx) and not _failed_tiles[next_idx]:
			_queue_tile(next_idx)
		_last_base_index = base

	# Evict tiles outside the current window.
	_evict_stale_tiles(base)

	return {"base": base, "offset": offset}


func tile_height() -> float:
	return _tile_height


func pending_count() -> int:
	return _pending_queue.size()


func cache_size() -> int:
	return _tile_cache.size()


func resident_tile_indices() -> Array[int]:
	var result: Array[int] = []
	for index in _tile_cache.keys():
		result.append(index)
	result.sort()
	return result

func _load_tile_sync(slot: int) -> Texture2D:
	var index := normalize_index(slot)
	var path := _tile_path(index)
	# CACHE_MODE_IGNORE prevents Godot's global resource cache from accumulating
	# every tile we ever load.  We manage lifetime via _tile_cache ourselves.
	var tex := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if tex != null:
		_tile_cache[index] = tex
		var idx := _pending_queue.find(index)
		if idx >= 0:
			_pending_queue.remove_at(idx)
		return tex

	push_warning("TileStream: failed to load %s" % path)
	return null


func _queue_tile(index: int) -> void:
	if _tile_cache.has(index) or _pending_queue.has(index) or _failed_tiles[index]:
		return

	var path := _tile_path(index)
	# CACHE_MODE_IGNORE — same rationale as _load_tile_sync.
	var err := ResourceLoader.load_threaded_request(path, "Texture2D", false, ResourceLoader.CACHE_MODE_IGNORE)
	if err == OK:
		_pending_queue.append(index)
	else:
		push_warning("TileStream: failed to queue %s" % path)


func get_tile_from_cache(index: int) -> Texture2D:
	# Look up a tile in the cache.  If missing, queue it for loading.
	if _tile_cache.has(index):
		return _tile_cache[index]

	if not _pending_queue.has(index) and not _failed_tiles[index]:
		_queue_tile(index)
	return null


func normalize_index(slot: int) -> int:
	var index := int(slot)
	if tile_count <= 0:
		return 0
	if index < 0:
		index = tile_count + (index % tile_count)
	elif index >= tile_count:
		index %= tile_count
	return index


func _tile_path(index: int) -> String:
	var actual_index := _tile_indices[index] if index < _tile_indices.size() else first_tile + index
	return "%stile_%02d.png" % [tile_folder, actual_index]


func _evict_stale_tiles(base: int) -> void:
	# Remove any cached tile whose index is outside the needed window [base, base + CACHE_LOOKAHEAD].
	var needed: Array[int] = []
	for offset in range(CACHE_LOOKAHEAD + 1):
		needed.append(normalize_index(base + offset))

	for index in _tile_cache.keys():
		if index not in needed:
			# CACHE_MODE_IGNORE means the texture is not in Godot's global resource
			# cache.  Dropping our strong reference from _tile_cache is sufficient
			# to release it once no sprite references it.
			_tile_cache.erase(index)


func _update_pending_tiles() -> void:
	# Check completed threaded loads, consuming at most MAX_TILE_LOADS_PER_FRAME.
	var loaded: int = 0
	var i := 0
	while i < _pending_queue.size() and loaded < MAX_TILE_LOADS_PER_FRAME:
		var index: int = _pending_queue[i]
		var path := _tile_path(index)
		var status: int = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var tex := ResourceLoader.load_threaded_get(path)
			if tex is Texture2D:
				_tile_cache[index] = tex
			else:
				push_warning("TileStream: invalid texture for %s" % path)
			_pending_queue.remove_at(i)
			loaded += 1
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			push_warning("TileStream: failed to load %s" % path)
			_failed_tiles[index] = true
			_pending_queue.remove_at(i)
			loaded += 1
		elif status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_warning("TileStream: invalid resource %s" % path)
			_failed_tiles[index] = true
			_pending_queue.remove_at(i)
			loaded += 1
		else:
			# Still loading; skip it this frame.
			i += 1