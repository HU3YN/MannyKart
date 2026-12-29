extends SceneTree
## Verify the actual vertex colours after the glTF and kart material conversions.
## Run with godot --headless --path . -s tools/drivers/portrait_check.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var roster = root.get_node("Game").CHARACTERS
	var failures := 0
	for driver in roster:
		var kart := KartModel.new()
		root.add_child(kart)
		kart.build(driver.duplicate())
		var head: Node3D = kart.head
		if kart.driver_rig:
			head = kart.driver_rig.find_child("Head", true, false)
		var eyes := head.get_node_or_null("Eyes") if head else null
		if not eyes or not _has_palette(eyes, 30) or not _has_palette(head, 45):
			push_error("Missing face colours on " + driver.name)
			failures += 1
		kart.free()
	print("portrait_check: %d drivers, %d failure(s)" % [roster.size(), failures])
	quit(1 if failures or roster.is_empty() else 0)


func _has_palette(part: Node, required: int) -> bool:
	var palette := {}
	for child in part.get_children():
		if child is MeshInstance3D:
			var mesh: Mesh = child.mesh
			var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for col in colors:
				palette[col.to_rgba32()] = true
				if palette.size() >= required:
					return true
	return false
