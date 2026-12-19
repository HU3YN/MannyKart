extends "res://scripts/race.gd"
## Build the actual field without loading scenery or starting the countdown.
func _ready() -> void:
	set_process(false)
