## Validates and normalizes data/positions.json. Used by worldmap_background.gd
## (entry-level problems skip that entry loudly; the file itself always loads)
## and tests/validate_positions.gd.

const POSITIONS_PATH := "res://data/positions.json"
const OBJECT_TYPES := ["turret", "shed", "sphere", "tracker", "tracker2", "enterhere"]
const GARAGE_VARIANTS := ["garage0", "garage1", "garage2", "garage3", "garage4", "garage5"]


## Validates the parsed JSON and fills out_objects with normalized entries:
##   { tile: int, pos: Vector2, transition: bool, type: String, variant: String,
##     rooftime: float, disty: float, distx: float, movetime: float, stopat: float,
##     hide_at_start: bool, hide_at_dest: bool, return: bool }
## variant is "" for non-garage objects; rooftime/disty/distx/movetime/stopat
## are the actionpos/disty/distx/actionpos/stopat values (screen Y trigger
## coordinates for actionpos) where applicable; hide_at_start hides the tracker at entry (reveals
## via clip as it moves out of origin; also clips as it approaches origin on
## return); hide_at_dest hides the tracker via clip at its destination (turning
## point); both default true.
## Returns all problems found as an Array[String] (empty = valid). Collects
## every problem in one pass instead of failing at the first one.
static func validate_and_normalize(data: Variant, tile_count: int, out_objects: Array) -> Array:
	var problems: Array = []
	if not (data is Dictionary):
		problems.append("positions is not a JSON object")
		return problems

	var start_offset: Variant = data.get("start_offset", 0.0)
	if not _is_number(start_offset):
		problems.append("start_offset must be a number")

	if not data.has("objects"):
		problems.append("missing 'objects' array")
		return problems
	var entries: Variant = data["objects"]
	if not (entries is Array):
		problems.append("objects must be an array")
		return problems

	for i in entries.size():
		var entry: Variant = entries[i]
		var label := "entry %d" % i
		if not (entry is Dictionary):
			problems.append("%s: not a JSON object" % label)
			continue

		# tile (required, integer within [0, tile_count))
		if not entry.has("tile"):
			problems.append("%s: missing 'tile'" % label)
			continue
		var tile: Variant = entry["tile"]
		if not _is_number(tile) or float(tile) != floor(float(tile)):
			problems.append("%s: 'tile' must be an integer" % label)
			continue
		var tile_idx := int(tile)
		if tile_idx < 0 or tile_idx >= tile_count:
			problems.append("%s: tile %d out of range (0-%d) — the object would never spawn" % [label, tile_idx, tile_count - 1])
			continue

		# x / y (required numbers)
		if not entry.has("x") or not entry.has("y"):
			problems.append("%s: missing 'x' or 'y'" % label)
			continue
		if not _is_number(entry["x"]) or not _is_number(entry["y"]):
			problems.append("%s: 'x' and 'y' must be numbers" % label)
			continue
		var pos := Vector2(float(entry["x"]), float(entry["y"]))

		# sprite (required, known — this closes the old "unknown -> turret" trap)
		if not entry.has("sprite"):
			problems.append("%s: missing 'sprite'" % label)
			continue
		var sprite: String = str(entry["sprite"])
		var is_garage: bool = sprite.begins_with("garage")
		if not OBJECT_TYPES.has(sprite) and not GARAGE_VARIANTS.has(sprite):
			problems.append("%s: unknown sprite '%s' (valid: %s)" % [label, sprite, ", ".join(_all_sprites())])
			continue
		if is_garage and not GARAGE_VARIANTS.has(sprite):
			problems.append("%s: unknown garage variant '%s' (valid: garage0-garage5)" % [label, sprite])
			continue

		# transition (optional bool)
		var transition := false
		if entry.has("transition"):
			if not (entry["transition"] is bool):
				problems.append("%s: 'transition' must be true or false" % label)
				continue
			transition = entry["transition"]

		# type-specific fields
		var rooftime := 0.0
		var disty := 0.0
		var distx := 0.0
		var movetime := 0.0
		var stopat := 0.0
		var hide_at_start := true
		var hide_at_dest := true
		var return_: bool = false
		if is_garage and sprite != "garage0":
			# actionpos (optional; screen Y coordinate the body top must reach
			# before the roof slides; garages enter from the screen top)
			if entry.has("actionpos"):
				if not _is_number(entry["actionpos"]) or float(entry["actionpos"]) <= 0.0:
					problems.append("%s: 'actionpos' must be a number > 0" % label)
					continue
				rooftime = float(entry["actionpos"])
		if sprite == "tracker" or sprite == "tracker2":
			# disty (optional; vertical travel — the tracker rises/moves by this amount)
			if entry.has("disty"):
				if not _is_number(entry["disty"]):
					problems.append("%s: tracker 'disty' must be a number" % label)
					continue
				disty = float(entry["disty"])
			# distx (optional; horizontal travel — positive = right, negative = left)
			if entry.has("distx"):
				if not _is_number(entry["distx"]):
					problems.append("%s: tracker 'distx' must be a number" % label)
					continue
				distx = float(entry["distx"])
			# The tracker must move along at least one axis.
			if is_equal_approx(disty, 0.0) and is_equal_approx(distx, 0.0):
				problems.append("%s: tracker must move — provide 'disty' (vertical) and/or 'distx' (horizontal, positive = right / negative = left)" % label)
				continue
			# actionpos (required; screen Y coordinate the sprite top must
			# reach before the move starts)
			if not entry.has("actionpos"):
				problems.append("%s: tracker missing 'actionpos'" % label)
				continue
			if not _is_number(entry["actionpos"]) or float(entry["actionpos"]) <= 0.0:
				problems.append("%s: 'actionpos' must be a number > 0" % label)
				continue
			movetime = float(entry["actionpos"])
			# stopat (optional; fraction of the rise at which it pauses)
			if entry.has("stopat"):
				if not _in_unit_range(entry["stopat"]):
					problems.append("%s: 'stopat' must be a number in (0-1]" % label)
					continue
				stopat = float(entry["stopat"])
		# hide_at_start (optional bool; tracker starts hidden at origin and
		# reveals via clip as it moves out; also clips as it approaches origin
		# on return)
		if entry.has("hide_at_start"):
			if not (entry["hide_at_start"] is bool):
				problems.append("%s: 'hide_at_start' must be true or false" % label)
				continue
			hide_at_start = entry["hide_at_start"]
		# hide_at_dest (optional bool; tracker hides via clip at its
		# destination / turning point)
		if entry.has("hide_at_dest"):
			if not (entry["hide_at_dest"] is bool):
				problems.append("%s: 'hide_at_dest' must be true or false" % label)
				continue
			hide_at_dest = entry["hide_at_dest"]
		# return (optional bool; tracker moves back to its origin after
		# reaching its destination)
		if entry.has("return"):
			if not (entry["return"] is bool):
				problems.append("%s: 'return' must be true or false" % label)
				continue
			return_ = entry["return"]

		out_objects.append({
			"tile": tile_idx,
			"pos": pos,
			"transition": transition,
			"type": "garage" if is_garage else sprite,
			"variant": sprite if is_garage else "",
			"actionpos": rooftime if rooftime > 0.0 else movetime,
			"disty": disty,
			"distx": distx,
			"stopat": stopat,
			"hide_at_start": hide_at_start,
			"hide_at_dest": hide_at_dest,
			"return": return_,
		})
	return problems


static func _all_sprites() -> Array:
	return OBJECT_TYPES + GARAGE_VARIANTS


static func _is_number(v: Variant) -> bool:
	return v is float or v is int


static func _in_unit_range(v: Variant) -> bool:
	return _is_number(v) and float(v) > 0.0 and float(v) <= 1.0