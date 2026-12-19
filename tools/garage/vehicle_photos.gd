extends SceneTree
## godot --disable-render-loop --path . -s tools/garage/vehicle_photos.gd -- /absolute/output
## Export at 2x for the 15-tile showroom. Each photo uses the real in-game mesh.
const COLORS := ["f66951","1dcebd","904dff","f25e93","039977","fa373b","834fff","33b9fe","3773de","e9b41a","91ce34","e94332","ee3757","f78522","4f59bf"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var g = root.get_node("Game")
	var path := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(path)
	var vp := SubViewport.new()
	vp.size = Vector2i(520,300)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("eeeaff")
	env.ambient_light_energy = .97
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = env
	vp.add_child(world)
	for rot in [Vector3(-34,142,0),Vector3(-28,-42,0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = rot
		sun.light_energy = 1.45
		vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	for i in g.CHASSIS.size():
		var id: String = g.CHASSIS[i].id
		var bike: bool = g.CHASSIS[i].type in ["Sport bike","Chopper","Dirt bike"]
		var big := id in ["rig","titan"]
		var c: Dictionary = g.CHARACTERS[0].duplicate()
		c.chassis = id
		c.kart = Color(COLORS[i])
		c.rim_color = Color("ffd270") if i%3 == 1 else Color("cbd6ec")
		c.trim = Color("fff2dd") if i%2 == 0 else Color("202743")
		var km := KartModel.new()
		vp.add_child(km)
		km.build(c)
		km.driver.visible = false
		if km.driver_rig:
			km.driver_rig.visible = false
		var target := Vector3(0,.79 if big else .55,0)
		cam.size = 2.38 if big else (1.67 if id == "pip" else 2.06)
		cam.position = target + (Vector3(-7,2.3,-3.4) if bike else Vector3(-5,3.1,-5.4))
		cam.look_at(target)
		for j in 4:
			await process_frame
		RenderingServer.force_draw()
		var img := vp.get_texture().get_image()
		img.resize(364,210,Image.INTERPOLATE_LANCZOS)
		if img.save_webp(path.path_join(id+".webp"),true,.94) != OK:
			quit(1)
			return
		print("Saved ",id)
		km.free()
	quit()
