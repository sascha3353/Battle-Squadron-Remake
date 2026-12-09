extends SceneTree

## Standalone validation for data/positions.json. Run with:
##   godot --headless -s tests/validate_positions.gd

const PositionsValidator := preload("res://scripts/positions_validator.gd")

var _exit_code := 1


func _initialize() -> void:
	# Count discovered tiles the same way worldmap_background does.
	var tile_count := 0
	while FileAccess.file_exists("res://worldmap/tile_%02d.png" % tile_count):
		tile_count += 1
	if tile_count == 0:
		print("[positions] ERROR: no worldmap tiles found")
		return

	var file := FileAccess.open(PositionsValidator.POSITIONS_PATH, FileAccess.READ)
	if file == null:
		print("[positions] ERROR: cannot open %s" % PositionsValidator.POSITIONS_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null or not (parsed is Dictionary):
		print("[positions] ERROR: invalid JSON")
		return

	var objects: Array = []
	var problems: Array = PositionsValidator.validate_and_normalize(parsed, tile_count, objects)
	if problems.size() > 0:
		for problem in problems:
			print("[positions] ERROR: ", problem)
		return

	var totals := {}
	for obj in objects:
		totals[obj["type"]] = int(totals.get(obj["type"], 0)) + 1
	var breakdown := []
	for key in totals:
		breakdown.append("%s x%d" % [key, totals[key]])
	print("[positions] OK: %d objects across %d tiles — %s" % [
		objects.size(), tile_count, ", ".join(breakdown)])
	_exit_code = 0


func _process(_delta: float) -> bool:
	# Quitting from _process (not _initialize) avoids a Godot shutdown quirk.
	quit(_exit_code)
	return true