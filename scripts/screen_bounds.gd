extends Node

## Cached viewport size — updated on resize. Use instead of get_viewport_rect().size.
## With fixed view there is no scrolling: play_size == size.
var size: Vector2 = Vector2(2800, 1684)
var play_size: Vector2 = size

func _ready() -> void:
	_update_size()
	var viewport := get_viewport()
	if viewport:
		viewport.size_changed.connect(_update_size)


func _update_size() -> void:
	var viewport := get_viewport()
	if viewport:
		size = viewport.get_visible_rect().size
		play_size = size


func visible_left() -> float:
	return 0.0


func visible_right() -> float:
	return size.x


func visible_center_x() -> float:
	return size.x / 2.0


func clamp_visible_x(x: float, half_width: float = 0.0) -> float:
	return clampf(x, half_width, size.x - half_width)


func random_visible_x(half_width: float = 0.0) -> float:
	var left := half_width
	var right := size.x - half_width
	if right <= left:
		return (left + right) / 2.0
	return randf_range(left, right)
