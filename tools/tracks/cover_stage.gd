extends "res://scripts/race.gd"
## Freeze the same world the player sees, with the starting grid hidden.

func _ready() -> void:
	set_process(false)
	_build()
	for kart in karts:
		kart.visible = false
	camera.attributes = CameraAttributesPractical.new()
