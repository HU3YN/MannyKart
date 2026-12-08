extends SceneTree
## Renders close-ups of an imported .glb in race-like daylight.
## xvfb-run -a -s "-screen 0 1280x720x24" $G --path . -s tools/model_preview.gd -- \
##     --model=res://assets/models/racers/juke.glb --out=/abs/dir [--views=front,back,three,face] [--dist=2.2]
##     [--shading=game|raw]  (game: shaded exactly as in a race via KartModel's soft-toy material;
##     kart paint slots show a sample orange; raw: the .glb's own Blender materials)
## Run `$G --headless --path . --import` first so new .glb files are imported.
## Writes <out>/<view>.png (1280x720) and prints triangle and surface counts.

var args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_go()


func _go() -> void:
	var root := get_root()
	root.size = Vector2i(1280, 720)
	var model_path: String = args.get("model", "")
	var out: String = args.get("out", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var ps: PackedScene = load(model_path)
	if ps == null:
		push_error("cannot load " + model_path)
		quit(1)
		return
	var model: Node3D = ps.instantiate()
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(model)
	if args.get("shading", "game") == "game":
		_game_shading(model)
	# race-like light
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.38, 0.6, 0.9)
	sm.sky_horizon_color = Color(0.78, 0.86, 0.95)
	sm.ground_horizon_color = Color(0.6, 0.62, 0.6)
	sm.ground_bottom_color = Color(0.35, 0.36, 0.34)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.43, 0.46)
	gm.roughness = 0.9
	ground.material_override = gm
	world.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 35
	world.add_child(cam)
	cam.current = true
	await process_frame
	await process_frame
	# bounds and counts
	var aabb := AABB()
	var first := true
	var tris := 0
	var surfaces := 0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		var bb: AABB = m.global_transform * m.get_aabb()
		aabb = bb if first else aabb.merge(bb)
		first = false
		for s in m.mesh.get_surface_count():
			surfaces += 1
			var arr := m.mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() / 3) if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	print("[preview] %s tris=%d surfaces=%d size=%s" % [model_path, tris, surfaces, aabb.size])
	var c := aabb.get_center()
	var r := maxf(aabb.size.length() * 0.5, 0.3)
	var dist := float(args.get("dist", str(r * 3.4)))
	var views: PackedStringArray = String(args.get("views", "front,back,three,face")).split(",")
	for v in views:
		var dir := Vector3(0, 0.25, -1)       # front: camera ahead of the model (model faces -Z)
		var look := c
		var d := dist
		match v:
			"back":
				dir = Vector3(0, 0.45, 1)
			"three":
				dir = Vector3(-0.8, 0.35, -0.9)
			"side":
				dir = Vector3(-1, 0.15, 0)
			"face":
				look = Vector3(c.x, aabb.position.y + aabb.size.y * 0.78, c.z)
				dir = Vector3(-0.35, 0.12, -1)
				d = dist * 0.55
			"chase":
				dir = Vector3(0, 0.5, 1)
				d = dist * 1.6
		cam.global_position = look + dir.normalized() * d
		cam.look_at(look, Vector3.UP)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(out.path_join(v + ".png"))
	print("[preview] done")
	quit()


## Re-bakes every mesh into KartModel's one-material vertex format so the preview
## shows the in-game material shading (enamel paint, soft cloth and fur, metal glints, matte tyres).
func _game_shading(n: Node) -> void:
	var mat := KartModel.shared_material().duplicate() as ShaderMaterial
	var cols: Array[Vector4] = []
	for c in [Color.WHITE, Color("ff8a2a"), Color("c96a1e"), Color("2b2d42"), Color("fff3b0"), Color("2b2d42"), Color("2b2d42"), Color.WHITE]:
		cols.append(Vector4(c.r, c.g, c.b, 1.0))
	mat.set_shader_parameter("slot_cols", cols)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		var g := KartModel.Group.new()
		KartModel._bake_mesh(m, Transform3D.IDENTITY, g)
		if String(args.get("model", "")).get_file().begins_with("tyre_"):
			KartModel._tag_tyre(g, 0)   # tread / sidewall detail needs the wheel's radius
		m.mesh = KartModel._finish_mesh(g, false)
		m.material_override = mat
