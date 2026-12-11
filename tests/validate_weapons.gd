extends SceneTree

## Standalone validation for data/weapons.json. Run with:
##   godot --headless -s tests/validate_weapons.gd
## Exits 0 on success, 1 on any problem.

var _exit_code := 1


func _initialize() -> void:
	var report := WeaponLibrary.validation_report()
	if not report.is_empty():
		print("[weapons] ERROR: ", report)
		return

	print("[weapons] OK: %d weapons, 6 grades each" % WeaponLibrary.weapon_count())
	var expected_shots := {
		"ORANGE MAGMA WAVE": [2, 2, 4, 4, 6, 6],
		"RED MAGNETIC TORPS": [2, 4, 6, 6, 6, 6],
		"BLUE ANTI-MATTER PARTICLE BEAM": [2, 2, 2, 4, 5, 6],
		"GREEN EMERALD LASER": [2, 3, 4, 5, 6, 6],
	}
	for wi in WeaponLibrary.weapon_count():
		var summary := []
		var name := WeaponLibrary.weapon_name(wi)
		for li in 6:
			var volleys: Array = WeaponLibrary.grade_def(wi, li)["volleys"]
			var shots := 0
			for volley in volleys:
				for shot in volley["shots"]:
					shots += 2 if shot.get("mirror", false) else 1
			summary.append("%d volleys/%d shots" % [volleys.size(), shots])
			var want: Array = expected_shots.get(name, [])
			if want.is_empty():
				print("[weapons] ERROR: unknown weapon '%s' (not in expected table)" % name)
				return
			if shots != want[li]:
				print("[weapons] ERROR: %s G%d: expected %d shots, got %d" % [name, li + 1, want[li], shots])
				return
		print("  %d %s -> %s" % [wi, name, ", ".join(summary)])
	_exit_code = 0


func _process(_delta: float) -> bool:
	# Quitting from _process (not _initialize) avoids a Godot shutdown quirk.
	quit(_exit_code)
	return true