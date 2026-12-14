extends SceneTree
## godot --path . -s tools/drivers/driver_moments.gd -- --out=/tmp/poses
## Headless mode checks event coverage and palm tracking without rendering.
const DT := 1.0 / 120.0
var out := "/tmp/poses"
var render := DisplayServer.get_name() != "headless"
var camera: Camera3D
var line := TrackData.new()
var failed := false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	_run.call_deferred()

func _run() -> void:
	var game := root.get_node("Game")
	line.build(Tracks.get_track(0).control)
	if render:
		DirAccess.make_dir_recursive_absolute(out)
		root.size = Vector2i(640,400)
		var sky := ShaderMaterial.new()
		sky.shader = load("res://shaders/sky.gdshader")
		var env: Environment = game.make_environment(sky)
		env.fog_enabled = false
		camera = Camera3D.new()
		camera.environment = env
		camera.fov = 37
		root.add_child(camera)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-38,-25,0)
		sun.light_energy = 1.45
		root.add_child(sun)
		var world := Node3D.new()
		root.add_child(world)
		load("res://scripts/track_builder.gd").new().build(world,line,Tracks.get_track(0))
	var entries: Array = game.CHARACTERS
	if "--guests" in OS.get_cmdline_user_args():
		entries = preload("res://scripts/drivers/marquee.gd").GUESTS
	for i in entries.size():
		await _drive(entries[i],i)
	quit(1 if failed else 0)

func _drive(data: Dictionary, index: int) -> void:
	var k = load("res://scripts/kart.gd").new()
	k.setup(line,data,index,false,28.)
	root.add_child(k)
	k.set_process(false)
	var grid = load("res://scripts/track_builder.gd")
	k.place_at(grid.grid_index_for(line,0),grid.grid_lat_for(line,0))
	k.frozen = false
	var ai = load("res://scripts/ai_driver.gd").new(7,.92)
	k.controller = ai
	var rig = k.model.driver_rig
	if not rig or k.model.driver.visible:
		push_error("Missing replacement " + data.name)
		failed = true
		k.free()
		return
	var left := rig.get_node("Wob_PalmL") as Node3D
	var right := rig.get_node("Wob_PalmR") as Node3D
	var error := 0.
	var seen := {}
	for i in 120*320:
		ai.update(k,DT,null)
		if i == 960:
			k.hit(1.)
		if i == 1440:
			k.add_boost(1.6,1)
		if i >= 2400 and i < 2580:
			k.in_steer = 1.
		k.step(DT,i*DT)
		if i%2 == 0:
			continue
		k._update_transform(2*DT)
		var s: DriverState = k.get_driver_state()
		error = maxf(error,left.global_position.distance_to(k.model.grip_l.global_position))
		error = maxf(error,right.global_position.distance_to(k.model.grip_r.global_position))
		var events := {"hop":s.hopped,"drift":s.drift_active and s.drift_tier==3,
			"boost":s.boost_active,"spin":s.spinout_started,"wall":s.wall_impact>0.,"finish":s.finished}
		for key in events:
			if not events[key] or seen.has(key):
				continue
			seen[key] = i
			if render:
				camera.position = k.to_global(Vector3(0,1.95,3.25))
				camera.look_at(k.to_global(Vector3(0,1.03,0)),k.ground_up)
				await process_frame
				await RenderingServer.frame_post_draw
				var path := out.path_join(data.name.to_lower()+"-"+key+".png")
				if root.get_texture().get_image().save_png(path) != OK:
					failed = true
		if s.finished:
			break
	print(data.name, " ",seen, " max palm error (m) ", error)
	if seen.size()!=6 or error>.001:
		failed = true
	k.free()
