class_name WeaponLibrary

## Loads and validates data/weapons.json — the data-driven weapon volley
## definitions (see docs/weapons.md). All firing goes through WeaponFiring.

const WEAPONS_PATH := "res://data/weapons.json"

## Sheet registry: JSON key -> [texture, frame_size] (mirrors BulletConfig).
const SHEETS := {
	"ORANGE_SHEET": [preload("res://sprites/bullets/bullet_orange_sheet.png"), Vector2(68, 136)],
	"ORANGE_BIG_SHEET": [preload("res://sprites/bullets/bullet_orange_big_sheet.png"), Vector2(138, 242)],
	"ORANGE_ORB_SHEET": [preload("res://sprites/bullets/bullet_orange_orb_sheet.png"), Vector2(108, 190)],
	"RED_SHEET": [preload("res://sprites/bullets/bullet_red_sheet.png"), Vector2(77, 77)],
	"BLUE_SHEET": [preload("res://sprites/bullets/bullet_blue_sheet.png"), Vector2(94, 160)],
	"BLUE_BIG_SHEET": [preload("res://sprites/bullets/bullet_blue_big_sheet.png"), Vector2(118, 249)],
	"GREEN_MID_SHEET": [preload("res://sprites/bullets/bullet_green_mid_sheet.png"), Vector2(103, 137)],
	"GREEN_LEFT_SHEET": [preload("res://sprites/bullets/bullet_green_left_sheet.png"), Vector2(47, 99)],
	"GREEN_RIGHT_SHEET": [preload("res://sprites/bullets/bullet_green_right_sheet.png"), Vector2(47, 99)],
	"GREEN_BIG_SHEET": [preload("res://sprites/bullets/bullet_green_big_sheet.png"), Vector2(90, 137)],
	"GREEN_BIGGER_SHEET": [preload("res://sprites/bullets/bullet_green_bigger_sheet.png"), Vector2(90, 211)],
}

static var _weapons: Array = []
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(WEAPONS_PATH, FileAccess.READ)
	if file == null:
		push_error("WeaponLibrary: cannot open %s" % WEAPONS_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		push_error("WeaponLibrary: %s is not a JSON object" % WEAPONS_PATH)
		return
	var weapons: Variant = parsed.get("weapons", [])
	if not (weapons is Array) or weapons.is_empty():
		push_error("WeaponLibrary: no weapons array in %s" % WEAPONS_PATH)
		return
	for weapon in weapons:
		_weapons.append(_validate_weapon(weapon))


static func _validate_weapon(weapon: Variant) -> Dictionary:
	var def: Dictionary = {"name": "?", "grades": []}
	if not (weapon is Dictionary):
		push_error("WeaponLibrary: weapon entry is not an object")
		return def
	def["name"] = str(weapon.get("name", "?"))
	var grades: Variant = weapon.get("grades", [])
	if not (grades is Array) or grades.is_empty():
		push_error("WeaponLibrary: weapon '%s' has no grades" % def["name"])
		return def
	var expected_bullet_grade := 1
	for grade in grades:
		if not (grade is Dictionary):
			push_error("WeaponLibrary: '%s' grade is not an object" % def["name"])
			def["grades"].append({"volleys": []})
			continue
		if int(grade.get("bullet_grade", 0)) != expected_bullet_grade:
			push_error("WeaponLibrary: '%s' lists bullet_grade %d where %d was expected — grades must be listed in ascending in-game order" % [
				def["name"], int(grade.get("bullet_grade", 0)), expected_bullet_grade])
			return {"name": def["name"], "grades": []}
		expected_bullet_grade += 1
		var volleys: Variant = grade.get("volleys", [])
		if not (volleys is Array):
			push_error("WeaponLibrary: '%s' volleys is not an array" % def["name"])
			volleys = []
		var checked: Array = []
		for volley in volleys:
			if not (volley is Dictionary):
				push_error("WeaponLibrary: '%s' volley is not an object" % def["name"])
				continue
			for shot in volley.get("shots", []):
				if not (shot is Dictionary):
					push_error("WeaponLibrary: '%s' shot is not an object" % def["name"])
					continue
				for key in ["sheet", "sheet_mirrored"]:
					if shot.has(key) and not SHEETS.has(str(shot[key])):
						push_error("WeaponLibrary: unknown sheet '%s' in '%s'" % [str(shot[key]), def["name"]])
			checked.append(volley)
		def["grades"].append({
			"bullet_grade": int(grade.get("bullet_grade", 0)),
			"shared_cycle_start": grade.get("shared_cycle_start", true),
			"speed": float(grade.get("speed", 0.0)),
			"volleys": checked,
		})
	return def


static func weapon_count() -> int:
	_ensure_loaded()
	return _weapons.size()


static func weapon_name(index: int) -> String:
	_ensure_loaded()
	if index < 0 or index >= _weapons.size():
		return "?"
	return _weapons[index]["name"]


## Returns the grade definition for weapon/grade (both 0-based), or {} if out
## of range. Structure: {shared_cycle_start, speed, volleys: [{delay_ms,
## cycle_time_offset_ms, swerve?, shots: [...]}]}.
static func grade_def(weapon_index: int, grade_index: int) -> Dictionary:
	_ensure_loaded()
	if weapon_index < 0 or weapon_index >= _weapons.size():
		return {}
	var grades: Array = _weapons[weapon_index]["grades"]
	if grade_index < 0 or grade_index >= grades.size():
		return {}
	return grades[grade_index]


## Structural validation for tests/validate_weapons.gd. Returns "" when OK.
static func validation_report() -> String:
	_ensure_loaded()
	if _weapons.is_empty():
		return "no weapons loaded"
	for wi in _weapons.size():
		var grades: Array = _weapons[wi]["grades"]
		if grades.size() != 6:
			return "%s: expected 6 grades, got %d" % [_weapons[wi]["name"], grades.size()]
		for li in grades.size():
			if int(grades[li].get("bullet_grade", 0)) != li + 1:
				return "%s: bullet_grade out of order at in-game grade %d" % [_weapons[wi]["name"], li + 1]
	return ""