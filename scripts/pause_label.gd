extends Control
class_name PauseLabel

var _was_paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var paused := get_tree().paused
	if paused and not _was_paused:
		InfoLabel.show_info_no_delay("PAUSED")
	_was_paused = paused
