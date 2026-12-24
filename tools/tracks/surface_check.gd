extends SceneTree
## godot --headless --fixed-fps 60 -s tools/tracks/surface_check.gd
## Check the live race scene across quality and course changes.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var g = root.get_node("Game")
	g.autotest = true
	g.mode = "single"
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	for setup in [[0,2], [0,0], [26,1], [28,2]]:
		g.track_index = setup[0]
		g.graphics = setup[1]
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var r = current_scene
		while r.state == "loading":
			await process_frame
		r.set_process(false)
		var ultra: bool = g.graphics == 2 and forward
		_check(r.env.tonemap_mode == Environment.TONE_MAPPER_ACES, "ACES disabled")
		_check(r.env.glow_enabled and r.env.glow_bloom == 0., "Blanket bloom")
		_check(r.env.volumetric_fog_enabled == ultra, "Wrong fog tier")
		_check(r.sun.shadow_enabled and r.sun.shadow_blur >= 1., "Shadow filter")
		_check((r.sun.light_angular_distance > 0.) == ultra, "Contact shadows")
		var shader: Shader = r.player.model.shared_material().shader
		_check(shader.resource_path.ends_with("driver_scatter.gdshader") == ultra, "Skin shader tier")
		var material: ShaderMaterial = r.builder.root.get_node("Road0").material_override
		var map: Texture2D = material.get_shader_parameter("pavement")
		_check(map != null and map.get_width() == 256, "Pavement data")
		var reflection = r.get_node_or_null("WaterReflection")
		_check((reflection != null) == (ultra and setup[0] == 0), "Unexpected reflection viewport")
		if reflection:
			var camera: Camera3D = r.camera
			camera.position = Vector3(10,7,23)
			camera.look_at(Vector3(2,1,4))
			reflect_check(reflection, camera, r.builder.root.get_node("Water"))
		print("[surface] ", setup, " / ", shader.resource_path)
	print("[surface] %d failure(s)" % failures)
	quit(int(failures > 0))


func reflect_check(view, camera: Camera3D, water: MeshInstance3D) -> void:
	view._process(0.)
	var mirror: Camera3D = view.mirror
	_check(view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Inactive mirror")
	_check((mirror.cull_mask & water.layers) == 0, "Water recursion")
	_check(is_equal_approx(mirror.global_position.y, 2.*view.level-camera.global_position.y), "Plane height")
	_check(mirror.global_basis.determinant() > .999, "Reversed camera basis")
	for p in [Vector3(2,0,4), Vector3(7,0,2)]:
		var src := camera.unproject_position(p) / root.get_visible_rect().size
		var dst: Vector2 = mirror.unproject_position(p) / view.get_visible_rect().size
		_check(src.distance_to(Vector2(dst.x,1.-dst.y)) < .005, "Mirror registration")
	camera.position.y = view.level - .5
	view._process(0.)
	_check(view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Underwater mirror")
	camera.position.y = view.level + 5.
	camera.cull_mask = 0
	view._process(0.)
	_check(view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Mirror behind results")
