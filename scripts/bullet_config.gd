## BulletConfig autoload — sprite-sheet cycle config + BulletData inner class.
## Access sheet constants as BulletConfig.ORANGE_SHEET etc. from anywhere.
## Create per-bullet parameter objects with BulletConfig.BulletData.new().
extends Node

# ---------------------------------------------------------------------------
# Sprite sheets (each is a 3-frame horizontal strip: normal → dark → light)
# ---------------------------------------------------------------------------
const ORANGE_SHEET := preload("res://sprites/bullets/bullet_orange_sheet.png")
const ORANGE_BIG_SHEET := preload("res://sprites/bullets/bullet_orange_big_sheet.png")
const ORANGE_ORB_SHEET := preload("res://sprites/bullets/bullet_orange_orb_sheet.png")
const RED_SHEET := preload("res://sprites/bullets/bullet_red_sheet.png")
const BLUE_SHEET := preload("res://sprites/bullets/bullet_blue_sheet.png")
const BLUE_BIG_SHEET := preload("res://sprites/bullets/bullet_blue_big_sheet.png")
const GREEN_MID_SHEET := preload("res://sprites/bullets/bullet_green_mid_sheet.png")
const GREEN_LEFT_SHEET := preload("res://sprites/bullets/bullet_green_left_sheet.png")
const GREEN_RIGHT_SHEET := preload("res://sprites/bullets/bullet_green_right_sheet.png")
const GREEN_BIG_SHEET := preload("res://sprites/bullets/bullet_green_big_sheet.png")
const GREEN_BIGGER_SHEET := preload("res://sprites/bullets/bullet_green_bigger_sheet.png")

# ---------------------------------------------------------------------------
# Frame sizes (one frame per sheet)
# ---------------------------------------------------------------------------
const ORANGE_FRAME := Vector2(68, 136)
const ORANGE_BIG_FRAME := Vector2(138, 242)
const ORANGE_ORB_FRAME := Vector2(108, 190)
const RED_FRAME := Vector2(77, 77)
const BLUE_FRAME := Vector2(94, 160)
const BLUE_BIG_FRAME := Vector2(118, 249)
const GREEN_MID_FRAME := Vector2(103, 137)
const GREEN_LEFT_FRAME := Vector2(47, 99)
const GREEN_RIGHT_FRAME := Vector2(47, 99)
const GREEN_BIG_FRAME := Vector2(90, 137)
const GREEN_BIGGER_FRAME := Vector2(90, 211)

# ---------------------------------------------------------------------------
# Factory (convenience wrapper — equivalent to BulletConfig.BulletData.new())
# ---------------------------------------------------------------------------

## Create a new BulletData with default values.
func make() -> BulletData:
	return BulletData.new()


## Build a BulletData pre-configured with a sheet's cycle.
## Cycle order: normal → dark → light → normal (4 slots, normal repeated).
static func make_cycle(sheet: Texture2D, frame_size: Vector2) -> BulletData:
	var d := BulletData.new()
	d.sheet = sheet
	d.frame_size = frame_size
	var w := int(frame_size.x)
	d.region_x_cycle = [0, w, w * 2, 0]
	return d


# ---------------------------------------------------------------------------
# BulletData — per-bullet parameter object (one instance per fired bullet)
# ---------------------------------------------------------------------------
class BulletData extends RefCounted:
	var sheet: Texture2D = null
	var frame_size: Vector2 = Vector2(1, 1)
	var region_x_cycle: Array[int] = []
	var direction: Vector2 = Vector2.UP
	var speed: float = 2000.0
	var scale: Vector2 = Vector2(1.0, 1.0)
	var cycle_start: int = -1
	var cycle_time_offset: float = 0.0
	var double_damage: bool = false

	# Swerve (orange grade 2+)
	var swerve_phase: float = 0.0        # -1 left, +1 right; 0 = no swerve
	var swerve_start_offset: float = -1.0  # -1 = random
	var swerve_amplitude: float = 0.0    # 0 = random
	var swerve_frequency: float = 0.0    # 0 = random

	## Copy the sheet/frame/region cycle from a template BulletData.
	func set_cycle_from(template: BulletData) -> void:
		sheet = template.sheet
		frame_size = template.frame_size
		region_x_cycle = template.region_x_cycle