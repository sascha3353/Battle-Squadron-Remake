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
	var def: Dictionary = {"name": "?", "levels": []}
	if not (weapon is Dictionary):
		push_error("WeaponLibrary: weapon entry is not an object")
		return def
	def["name"] = str(weapon.get("name", "?"))
	var levels: Variant = weapon.get("levels", [])
	if not (levels is Array) or levels.is_empty():
		push_error("WeaponLibrary: weapon '%s' has no levels" % def["name"])
		return def
	var expected_bullet_level := 1
	for level in levels:
		if not (level is Dictionary):
			push_error("WeaponLibrary: '%s' level is not an object" % def["name"])
			def["levels"].append({"volleys": []})
			continue
		if int(level.get("bullet_level", 0)) != expected_bullet_level:
			push_error("WeaponLibrary: '%s' lists bullet_level %d where %d was expected — levels must be listed in ascending in-game order" % [
				def["name"], int(level.get("bullet_level", 0)), expected_bullet_level])
			return {"name": def["name"], "levels": []}
		expected_bullet_level += 1
		var volleys: Variant = level.get("volleys", [])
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
		def["levels"].append({
			"bullet_level": int(level.get("bullet_level", 0)),
			"shared_cycle_start": level.get("shared_cycle_start", true),
			"speed": float(level.get("speed", 0.0)),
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


## Returns the level definition for weapon/level (both 0-based), or {} if out
## of range. Structure: {shared_cycle_start, speed, volleys: [{delay_ms,
## cycle_time_offset_ms, swerve?, shots: [...]}]}.
static func level_def(weapon_index: int, level_index: int) -> Dictionary:
	_ensure_loaded()
	if weapon_index < 0 or weapon_index >= _weapons.size():
		return {}
	var levels: Array = _weapons[weapon_index]["levels"]
	if level_index < 0 or level_index >= levels.size():
		return {}
	return levels[level_index]


## Structural validation for tests/validate_weapons.gd. Returns "" when OK.
static func validation_report() -> String:
	_ensure_loaded()
	if _weapons.is_empty():
		return "no weapons loaded"
	for wi in _weapons.size():
		var levels: Array = _weapons[wi]["levels"]
		if levels.size() != 5:
			return "%s: expected 5 levels, got %d" % [_weapons[wi]["name"], levels.size()]
		for li in levels.size():
			if int(levels[li].get("bullet_level", 0)) != li + 1:
				return "%s: bullet_level out of order at game level %d" % [_weapons[wi]["name"], li + 1]
	return ""