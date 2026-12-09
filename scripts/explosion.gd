extends Node2D

## Pooled one-shot explosion. EXPERIMENT: the stages are crossfaded
## (two stacked sprites via CrossfadeEngine) instead of the hard-cut
## AnimatedSprite2D frames, for smoother stage transitions.
## Lifetime is unchanged: frame_count / fps (the vault sequences events
## against this via animation_duration()).
##
## The sheet, stage count, stage size and fps are configurable per-spawn so
## different entities (e.g. the player) can use their own explosion sprite
## sheet. Defaults match the standard explosion_sheet.png.

const CROSSFADE_DURATION := 0.045  # blend between stages; must stay < stage duration

# Default sheet configuration (standard explosion_sheet.png) — restored in
# deactivate() so pooled reuse doesn't leak the player's sheet into enemies.
const DEFAULT_SHEET := preload("res://sprites/explosion/explosion_sheet.png")
const DEFAULT_FRAME_COUNT := 8
const DEFAULT_STAGE_WIDTH := 412.0
const DEFAULT_STAGE_HEIGHT := 412.0
const DEFAULT_FPS := 14.0

# Explosion sheet configuration (defaults = standard explosion_sheet.png)
var sheet: Texture2D = DEFAULT_SHEET
var frame_count: int = DEFAULT_FRAME_COUNT
var stage_width: float = DEFAULT_STAGE_WIDTH
var stage_height: float = DEFAULT_STAGE_HEIGHT
var fps: float = DEFAULT_FPS
var _stage_duration: float = 1.0 / DEFAULT_FPS


func animation_duration() -> float:

	return frame_count / fps


var _stage_index := 0
var _stage_timer := 0.0
var _crossfade: CrossfadeEngine

@onready var _back: Sprite2D = $Back
@onready var _front: Sprite2D = $Front


func _ready() -> void:
	add_to_group("explosion")
	# region_rect is only honored when region_enabled is on — the engine
	# swaps region_rect per stage, so both sprites need it.
	_back.region_enabled = true
	_front.region_enabled = true
	_crossfade = CrossfadeEngine.new(_back, _front, CROSSFADE_DURATION)
	deactivate()


func activate(pos: Vector2, sheet: Texture2D = null, frame_count: int = -1, stage_width: float = -1.0, stage_height: float = -1.0, fps: float = -1.0) -> void:
	if sheet != null:
		self.sheet = sheet
	if frame_count > 0:
		self.frame_count = frame_count
	if stage_width > 0:
		self.stage_width = stage_width
	if stage_height > 0:
		self.stage_height = stage_height
	if fps > 0:
		self.fps = fps
		_stage_duration = 1.0 / fps

	position = pos
	_stage_index = 0
	_stage_timer = _stage_duration
	_back.texture = sheet
	_back.region_rect = _stage_region(0)
	_front.visible = false
	show()


func deactivate() -> void:
	hide()
	# Reset sheet config to defaults so pooled reuse doesn't leak the
	# player's sheet settings into enemy explosions.
	sheet = DEFAULT_SHEET
	frame_count = DEFAULT_FRAME_COUNT
	stage_width = DEFAULT_STAGE_WIDTH
	stage_height = DEFAULT_STAGE_HEIGHT
	fps = DEFAULT_FPS
	_stage_duration = 1.0 / DEFAULT_FPS


func _process(delta: float) -> void:
	if not visible:
		return  # pooled idle instance
	_stage_timer -= delta
	if _stage_timer > 0.0:
		return
	_stage_index += 1
	if _stage_index >= frame_count:
		# Last stage shown for its full stage time — release back to the pool.
		ObjectPool.release_explosion(self)
		return
	_stage_timer = _stage_duration
	_crossfade.show_region(sheet, _stage_region(_stage_index))


func _stage_region(index: int) -> Rect2:
	return Rect2(index * stage_width, 0.0, stage_width, stage_height)
