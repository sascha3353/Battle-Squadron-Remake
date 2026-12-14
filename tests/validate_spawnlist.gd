extends SceneTree

## Standalone validation for data/spawnlist.json. Run with:
##   godot --headless -s tests/validate_spawnlist.gd

const SpawnlistValidator := preload("res://scripts/spawnlist_validator.gd")

var _exit_code := 1


func _initialize() -> void:
	var file := FileAccess.open(SpawnlistValidator.SPAWNLIST_PATH, FileAccess.READ)
	if file == null:
		print("[spawnlist] ERROR: cannot open %s" % SpawnlistValidator.SPAWNLIST_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null or not (parsed is Dictionary):
		print("[spawnlist] ERROR: invalid JSON")
		return

	var entries: Array = []
	var problems: Array = SpawnlistValidator.validate_and_normalize(parsed, entries)
	if problems.size() > 0:
		for problem in problems:
			print("[spawnlist] ERROR: ", problem)
		return

	var total_spawns := 0
	print("[spawnlist] OK: %d entries, initial_delay=%.1fs, start_at=%d" % [
		entries.size(), float(parsed.get("initial_delay", 0.0)), int(parsed.get("start_at", 0))])
	for entry in entries:
		total_spawns += entry["count"]
		var xpos_note := "random-x" if (entry["xpos"] as Array).is_empty() else "fixed-x"
		var pos_note := ""
		if entry.has("tile") and int(entry["tile"]) >= 0:
			pos_note = " | pos: tile=%d ypos=%.0f (trigger @ tile * tile_height + ypos)" % [
				int(entry["tile"]), float(entry["ypos"])]
		print("  %6.1fs  %-7s count=%d delay=%.2fs %s%s" % [
			entry["time"], entry["type"], entry["count"], entry["delay_each"], xpos_note, pos_note])
	print("[spawnlist] total spawns scheduled: %d" % total_spawns)
	_exit_code = 0


func _process(_delta: float) -> bool:
	# Quitting from _process (not _initialize) avoids a Godot shutdown quirk.
	quit(_exit_code)
	return true