extends SceneTree
## Dev tool: renders racers seated in their karts for character review, then quits.
## xvfb-run -a -s "-screen 0 1280x720x24" $G --path . -s tools/char_shot.gd -- --out=/abs/dir
##     [--names=Juke,Vela]  (default: every racer in Game.CHARACTERS)
##     [--views=sheet,hero,chase,lineup]
## sheet:  <out>/sheet_<name>.png   2 x 2: front three-quarter, face, rear three-quarter, race chase camera
## hero:   <out>/hero_<name>.png     seated close-up, front three-quarter, face filling the frame
## chase:  <out>/chase_grid.png      every racer alone from the race chase camera, 4 x 2
## lineup: <out>/lineup_front.png   same framing as tools/lineup.tscn --only=front

var args := {}
var camera: Camera3D
var karts: Array[KartModel] = []
var names: Array[String] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_go.call_deferred()


func _cdata(nm: String) -> Dictionary:
	var g: Node = root.get_node("/root/Game")
	for c: Dictionary in g.CHARACTERS:
		if c["name"] == nm:
			return c.duplicate()
	return {"name": nm, "body": Color(0.8, 0.8, 0.8), "kart": Color("ff8a2a"), "accent": Color("2b2d42"), "weight": args.get("weight", "medium")}


func _go() -> void:
	var g: Node = root.get_node("/root/Game")
	root.size = Vector2i(1280, 720)
	var out: String = args.get("out", "/tmp/char_shot")
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var env: Environment = g.make_environment(sky_mat)
	env.fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	world.add_child(sun)
	g.apply_graphics(env, sun)
	# Use the same exposure and material response as the coast in a race.
	var coast: Dictionary = g.track_def(0)
	load("res://scripts/tracks/race_day/lighting.gd").balance(world, coast)
	var panorama: Texture2D = load("res://scripts/tracks/reflections.gd").panorama(coast) if g.graphics > 0 else null
	sun.directional_shadow_max_distance = 60.0
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(200, 0.2, 200)
	ground.mesh = bm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.45, 0.5)
	gm.roughness = 0.8
	ground.material_override = gm
	ground.position = Vector3(0, -0.1, 0)
	world.add_child(ground)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	if args.has("names"):
		for n in String(args["names"]).split(","):
			names.append(n)
	else:
		for c: Dictionary in g.CHARACTERS:
			names.append(c["name"])
	for nm in names:
		var km := KartModel.new()
		world.add_child(km)
		km.build(_cdata(nm))
		km.set_course_light(panorama, 0.)
		km.animate(0.016, 0.0, 0.0)
		karts.append(km)
	var views: PackedStringArray = String(args.get("views", "sheet")).split(",")
	if views.has("sheet") or views.has("hero"):
		for i in karts.size():
			await _sheet(i, out, views.has("sheet"), views.has("hero"))
	if views.has("chase"):
		await _chase(out)
	if views.has("lineup"):
		await _lineup(out)
	quit()


func _grab() -> Image:
	for f in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _solo(i: int) -> KartModel:
	for k in karts.size():
		karts[k].visible = k == i
	var km := karts[i]
	km.position = Vector3.ZERO
	return km


func _sheet(i: int, out: String, sheet: bool, hero: bool) -> void:
	var km := _solo(i)
	var nm := names[i].to_lower()
	var tiles: Array[Image] = []
	# front three-quarter, seated
	km.rotation = Vector3(0, PI - 0.6, 0)
	for f in 3:
		km.animate(0.016, 0.0, 0.0)
	var hp := km.head.global_position
	var sw := km.steering_wheel.global_position
	var tgt := hp.lerp(sw, 0.25) + Vector3(0, 0.05, 0)
	camera.fov = 30
	camera.position = tgt + Vector3(-0.75, 0.45, 3.3)
	camera.look_at(tgt)
	var img: Image = await _grab()
	tiles.append(img.get_region(Rect2i(280, 0, 720, 720)))
	# face close-up
	camera.fov = 26
	camera.position = hp + Vector3(-0.45, 0.32, 2.0)
	camera.look_at(hp + Vector3(0, 0.22, 0))
	img = await _grab()
	if hero:
		img.save_png(out.path_join("hero_%s.png" % nm))
	tiles.append(img.get_region(Rect2i(280, 0, 720, 720)))
	# rear three-quarter
	km.rotation = Vector3(0, 0.7, 0)
	for f in 3:
		km.animate(0.016, 0.0, 0.0)
	camera.fov = 30
	camera.position = Vector3(0, 2.2, 4.2)
	camera.look_at(Vector3(0, 1.0, 0))
	img = await _grab()
	tiles.append(img.get_region(Rect2i(280, 0, 720, 720)))
	# race chase camera
	km.rotation = Vector3.ZERO
	for f in 20:
		km.animate(0.05, 18.0, 0.5)
	camera.fov = 60
	camera.position = Vector3(0, 2.8, 5.0)
	camera.look_at(Vector3(0, 1.0, -1.5))
	img = await _grab()
	tiles.append(img.get_region(Rect2i(390, 150, 500, 500)).duplicate())
	tiles[3].resize(720, 720, Image.INTERPOLATE_BILINEAR)
	if sheet:
		var grid := Image.create(1440, 1440, false, tiles[0].get_format())
		for t in 4:
			grid.blit_rect(tiles[t], Rect2i(0, 0, 720, 720), Vector2i((t % 2) * 720, (t / 2) * 720))
		grid.resize(1000, 1000, Image.INTERPOLATE_BILINEAR)
		grid.save_png(out.path_join("sheet_%s.png" % nm))
	print("[char_shot] ", nm)


func _chase(out: String) -> void:
	var tiles: Array[Image] = []
	for i in karts.size():
		var km := _solo(i)
		km.rotation = Vector3.ZERO
		for f in 20:
			km.animate(0.05, 18.0, 0.6 if i % 2 == 0 else -0.6)
		camera.fov = 60
		camera.position = Vector3(0, 2.8, 5.0)
		camera.look_at(Vector3(0, 1.0, -1.5))
		var img: Image = await _grab()
		var h := img.get_height()
		var cw := int(h * 0.7)
		tiles.append(img.get_region(Rect2i(img.get_width() / 2 - cw / 2, int(h * 0.26), cw, int(h * 0.72))))
	var tw := tiles[0].get_width()
	var th := tiles[0].get_height()
	var cols := mini(4, tiles.size())
	var rows := (tiles.size() + cols - 1) / cols
	var grid := Image.create(tw * cols, th * rows, false, tiles[0].get_format())
	for i in tiles.size():
		grid.blit_rect(tiles[i], Rect2i(0, 0, tw, th), Vector2i((i % cols) * tw, (i / cols) * th))
	grid.save_png(out.path_join("chase_grid.png"))


func _lineup(out: String) -> void:
	var n := karts.size()
	for i in n:
		karts[i].visible = true
		karts[i].position = Vector3((i - (n - 1) / 2.0) * 2.15, 0, 0)
		karts[i].rotation = Vector3(0, PI - 0.55, 0)
		for f in 3:
			karts[i].animate(0.016, 0.0, 0.0)
	camera.fov = 30
	camera.position = Vector3(0, 4.6, 17.0)
	camera.look_at(Vector3(0, 0.8, 0))
	var img: Image = await _grab()
	img.save_png(out.path_join("lineup_front.png"))
