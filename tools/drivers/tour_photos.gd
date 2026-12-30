extends SceneTree
## godot --disable-render-loop --path . -s tools/drivers/tour_photos.gd -- /absolute/output
## Add --all after the output folder to update the full roster.
## Bake once so entering the roster needs no off-screen renders.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var g = root.get_node("Game")
	var path := OS.get_cmdline_user_args()[0]
	var roster = g.CHARACTERS if OS.get_cmdline_user_args().has("--all") else g.TOUR_RACERS
	var ldr := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	DirAccess.make_dir_recursive_absolute(path)
	var vp := SubViewport.new()
	vp.size = Vector2i(576,576)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d3e1ff")
	env.ambient_light_energy = .438 if ldr else .62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = env
	vp.add_child(world)
	for rot in [Vector3(-34,142,0),Vector3(-28,-42,0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = rot
		var key: bool = rot.y > 0.
		sun.light_color = Color("ffe2c5") if key else Color("d3ddff")
		sun.light_energy = (.79 if ldr else 1.34) if key else (.36 if ldr else .84)
		sun.light_specular = .58
		vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	for c in roster:
		var km := KartModel.new()
		vp.add_child(km)
		env.tonemap_exposure = .69 if c.name == "Lumi" else .91
		km.build(c)
		km.animate(.016, 0., 0.)
		var target := km.seat_anchor.global_position + Vector3.UP*(1.02 if c.name == "Remy" else .69)
		cam.size = 1.26 if c.name == "Remy" else 1.21 if c.name == "Bram" else 1.17
		if c not in g.TOUR_RACERS:
			cam.size = 1.32 if c.weight == "heavy" else 1.21
		cam.position = target + Vector3(-1.28,.77,-4.)
		cam.look_at(target)
		for j in 4:
			await process_frame
		RenderingServer.force_draw()
		var img := vp.get_texture().get_image()
		# Leave room for tall hats, ears and crowns. Move the camera along
		# its up axis to keep the driver's scale and viewing angle constant.
		for attempt in 4:
			var top := img.get_used_rect().position.y
			if top >= 16:
				break
			cam.translate_object_local(Vector3.UP * cam.size * (36.0 - top) / vp.size.y)
			await process_frame
			RenderingServer.force_draw()
			img = vp.get_texture().get_image()
		if img.get_used_rect().position.y < 16:
			push_error("Portrait cropped at top for " + c.name)
			quit(1)
			return
		img.resize(288,288,Image.INTERPOLATE_LANCZOS)
		if img.save_webp(path.path_join(KartModel.driver_key(c.name)+".webp"),true,.90) != OK:
			quit(1)
			return
		print("Saved ",c.name)
		km.free()
	quit()
