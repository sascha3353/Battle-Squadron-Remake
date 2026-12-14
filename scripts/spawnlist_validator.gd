## Validates and normalizes data/spawnlist.json. Used by enemy_spawner.gd
## (strict: any problem disables the spawner) and tests/validate_spawnlist.gd.

const SPAWNLIST_PATH := "res://data/spawnlist.json"
const VALID_TYPES := ["enemy1", "enemy2", "enemy3", "enemy4", "vault"]


## Validates the parsed JSON and fills out_entries with normalized entries:
##   { time: float, type: String, count: int, delay_each: float,
##     xpos: Array[float], direction: String }
## direction is "" for non-enemy2 types. xpos may be empty (random placement).
## Returns all problems found as an Array[String] (empty = valid). Collects
## every problem in one pass instead of failing at the first one.
static func validate_and_normalize(data: Variant, out_entries: Array) -> Array:
	var problems: Array = []
	if not (data is Dictionary):
		problems.append("spawnlist is not a JSON object")
		return problems

	var initial_delay: Variant = data.get("initial_delay", 7.0)
	if not _is_number(initial_delay) or float(initial_delay) < 0.0:
		problems.append("initial_delay must be a number >= 0")

	var entries: Variant = data.get("entries", [])
	if not (entries is Array) or entries.is_empty():
		problems.append("entries must be a non-empty array")
		return problems

	var start_at: Variant = data.get("start_at", 0)
	if not _is_number(start_at) or int(start_at) < 0 or int(start_at) >= entries.size():
		problems.append("start_at must be an integer between 0 and %d" % (entries.size() - 1))

	var prev_time := -1.0
	for i in entries.size():
		var entry: Variant = entries[i]
		var label := "entry %d" % i
		if not (entry is Dictionary):
			problems.append("%s: not a JSON object" % label)
			continue

		# time (required, >= 0, non-decreasing across entries)
		if not entry.has("time"):
			problems.append("%s: missing 'time'" % label)
			continue
		var time: Variant = entry["time"]
		if not _is_number(time) or float(time) < 0.0:
			problems.append("%s: 'time' must be a number >= 0" % label)
			continue
		var t := float(time)
		if t < prev_time:
			problems.append("%s: 'time' %.1f is lower than the previous entry (%.1f) — waves would bunch up" % [label, t, prev_time])
		prev_time = t
		label = "entry %d (time %.1f)" % [i, t]

		# type (required, must be known)
		if not entry.has("type"):
			problems.append("%s: missing 'type'" % label)
			continue
		var type: String = str(entry["type"])
		if not VALID_TYPES.has(type):
			problems.append("%s: unknown type '%s' (valid: %s)" % [label, type, ", ".join(VALID_TYPES)])
			continue

		# enemy types need count (int >= 1) and delay_each (> 0); vault ignores both
		var count := 1
		var delay_each := 0.0
		if type != "vault":
			count = _int_field(entry, "count", problems, label)
			if count < 1:
				problems.append("%s: 'count' must be >= 1" % label)
			delay_each = _positive_float_field(entry, "delay_each", problems, label)

		# xpos (optional per-entry spawn override; negative values are a mistake —
		# omit values instead to get random placement)
		var xpos: Array[float] = []
		if entry.has("xpos"):
			var xpos_arr: Variant = entry["xpos"]
			if not (xpos_arr is Array):
				problems.append("%s: 'xpos' must be an array of numbers" % label)
			else:
				for xv in xpos_arr:
					if not _is_number(xv):
						problems.append("%s: 'xpos' contains a non-number value" % label)
					elif float(xv) < 0.0:
						problems.append("%s: negative xpos %.1f — omit values for random placement instead" % [label, float(xv)])
					else:
						xpos.append(float(xv))
				if (xpos_arr as Array).size() < count:
					problems.append("%s: %d xpos values for count %d — enemies beyond the list spawn at random (usually unintended)" % [
						label, (xpos_arr as Array).size(), count])

		# direction (optional, enemy2 only)
		var direction := ""
		if entry.has("direction"):
			if type != "enemy2":
				problems.append("%s: 'direction' is only valid for enemy2" % label)
			elif str(entry["direction"]) != "left" and str(entry["direction"]) != "right":
				problems.append("%s: 'direction' must be 'left' or 'right'" % label)
			else:
				direction = str(entry["direction"])

		# tile / ypos (optional pair): position-driven spawning.
		# The group starts when tile `tile` has scrolled down by `ypos` px
		# (trigger scroll_y = tile * tile_height + ypos). 'time' is stored but
		# ignored for triggering. Both fields must be provided together.
		var spawn_tile: int = -1
		var spawn_ypos: float = 0.0
		var has_tile: bool = entry.has("tile")
		var has_ypos: bool = entry.has("ypos")
		if has_tile != has_ypos:
			problems.append("%s: 'tile' and 'ypos' must be provided together" % label)
		elif has_tile:
			var tv: Variant = entry["tile"]
			if not _is_number(tv) or int(tv) < 0:
				problems.append("%s: 'tile' must be an integer >= 0" % label)
			else:
				spawn_tile = int(tv)
			var yv: Variant = entry["ypos"]
			if not _is_number(yv) or float(yv) < 0.0:
				problems.append("%s: 'ypos' must be a number >= 0" % label)
			else:
				spawn_ypos = float(yv)

		out_entries.append({
			"time": t,
			"type": type,
			"count": count,
			"delay_each": delay_each,
			"xpos": xpos,
			"direction": direction,
			"tile": spawn_tile,
			"ypos": spawn_ypos,
		})
	return problems


static func _is_number(v: Variant) -> bool:
	return v is float or v is int


static func _int_field(entry: Dictionary, key: String, problems: Array, label: String) -> int:
	if not entry.has(key):
		problems.append("%s: missing '%s'" % [label, key])
		return 1
	var v: Variant = entry[key]
	if not _is_number(v):
		problems.append("%s: '%s' must be a number" % [label, key])
		return 1
	return int(v)


static func _positive_float_field(entry: Dictionary, key: String, problems: Array, label: String) -> float:
	if not entry.has(key):
		problems.append("%s: missing '%s'" % [label, key])
		return 1.0
	var v: Variant = entry[key]
	if not _is_number(v) or float(v) <= 0.0:
		problems.append("%s: '%s' must be a number > 0" % [label, key])
		return 1.0
	return float(v)