class_name CrossfadeEngine
extends RefCounted

## Drives a two-sprite crossfade: the back sprite shows the current visual,
## the front sprite fades in over it, and on completion the front is promoted
## to the back. Used by mcapsule, vault_item, turret_item and enemy1 (tilt).
## Tween-based — pauses with the tree and dies with the sprites.

signal fade_completed

var _back: Sprite2D
var _front: Sprite2D
var _fade_time: float
var _tween: Tween = null
var _current_texture: Texture2D = null
var _current_region := Rect2()


## back/front are the two stacked sprites (back = currently shown). The
## engine remembers what they display so redundant targets become no-ops.
func _init(back: Sprite2D, front: Sprite2D, fade_time: float) -> void:
	_back = back
	_front = front
	_fade_time = fade_time
	_current_texture = back.texture
	_current_region = back.region_rect


func is_fading() -> bool:
	return _tween != null and _tween.is_valid()


## Crossfade to a visual. For sheet-region sprites pass the sheet texture and
## the target region; for full-texture sprites pass the texture and omit the
## region. No-op when the target equals the currently shown visual.
func show_texture(tex: Texture2D) -> void:
	crossfade_to(tex)


func show_region(sheet: Texture2D, region: Rect2) -> void:
	crossfade_to(sheet, region)


func crossfade_to(texture: Texture2D, region: Rect2 = Rect2()) -> void:
	if texture == _current_texture and region == _current_region:
		return
	if is_fading():
		_tween.kill()
	_current_texture = texture
	_current_region = region
	_front.texture = texture
	_front.region_rect = region
	_front.modulate.a = 0.0
	_front.visible = true
	_tween = _back.create_tween()
	_tween.tween_property(_front, "modulate:a", 1.0, _fade_time)
	_tween.finished.connect(_promote)


func _promote() -> void:
	_tween = null
	_back.texture = _front.texture
	_back.region_rect = _front.region_rect
	_back.modulate.a = 1.0
	_front.modulate.a = 0.0
	_front.visible = false
	fade_completed.emit()