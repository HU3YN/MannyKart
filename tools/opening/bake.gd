extends SceneTree
## Export the exact vertices Godot draws, including the seated pose. Use the
## same command after baking with Blender, adding --pack to save the resource.
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var directory := args[0]
	if "--pack" in args:
		var data := Resource.new()
		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".ao"):
				data.set_meta(file.get_basename(), FileAccess.get_file_as_bytes(directory.path_join(file)))
		var result := ResourceSaver.save(data, "res://assets/ui/showcase.res", ResourceSaver.FLAG_COMPRESS)
		print(data.get_meta_list().size(), " shadow maps, status ", result)
		quit(result)
		return
	var game := root.get_node("Game")
	var seen := {}
	for i in game.CHARACTERS.size() + game.Fleet.MODELS.size():
		var c: Dictionary = game.CHARACTERS[i % game.CHARACTERS.size()].duplicate()
		if i >= game.CHARACTERS.size():
			c.chassis = game.Fleet.MODELS[i - game.CHARACTERS.size()].id
		var kart := KartModel.new()
		kart.build(c)
		root.add_child(kart)
		kart.animate(0., 0., 0.)
		var out := FileAccess.open(directory.path_join("%02d.mesh" % i), FileAccess.WRITE)
		for part: MeshInstance3D in kart.find_children("*", "MeshInstance3D", true, false):
			if not part.is_visible_in_tree() or not part.mesh is ArrayMesh:
				continue
			var a := part.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var id := "v%x_%x" % [hash(v), hash(idx)]
			out.store_line("%s %d %d" % [id if not seen.has(id) else "-", v.size(), idx.size()])
			seen[id] = true
			var world := part.global_transform
			out.store_buffer((world * v).to_byte_array())
			out.store_buffer((Transform3D(world.basis.inverse().transposed(), Vector3.ZERO) * n).to_byte_array())
			out.store_buffer(idx.to_byte_array())
		out.close()
		kart.free()
	print(seen.size(), " meshes")
	quit()
