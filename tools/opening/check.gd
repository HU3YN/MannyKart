extends SceneTree
## godot --headless --path . --fixed-fps 60 -s tools/opening/check.gd

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var game = root.get_node("Game")
	game.autotest = true
	root.size = Vector2i(1280, 720)
	game.menu_screen = "title"
	change_scene_to_file("res://scenes/title.tscn")
	await scene_changed
	var m = current_scene
	var stage = m.stage
	print("Canvas ", stage.camera.get_viewport().get_visible_rect(), " at ", root.size)
	await create_timer(1.5).timeout
	_check(m.screen == "title", "title did not open")
	_check(stage._field.size() == 3, "missing supporting drivers")
	var start: Vector3 = stage.turntable.global_position
	await create_timer(.6).timeout
	_check(stage.turntable.global_position.distance_to(start) > .45, "grid is stationary")
	_check(stage._finish.cache.size() > 10, "missing baked shade")
	for i in game.CHARACTERS.size():
		game.player_character = i
		stage.show_racer(game.player_cdata(), false)
		_check(stage.current._kmat.get_shader_parameter("showcase"), "no preview lighting %d" % i)
		if i in [8,9,10,11]:
			stage.start_grid()
			for other in stage._field:
				_check(stage.current.racer_name != other.racer_name, "duplicate driver")
	_check(not KartModel.shared_material().get_shader_parameter("showcase"), "shared material modified")
	for resolution in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1600, 1000), Vector2i(1680, 720)]:
		root.size = resolution
		await process_frame
		print("Checking ", resolution, " canvas ", root.get_visible_rect().size)
		for car in game.Fleet.MODELS:
			game.kart_chassis = car.id
			stage.show_racer(game.player_cdata(), false)
			for shot in stage.DURATIONS.size():
				for t in [.01,.5,.98]:
					stage._shot = shot
					stage._shot_t = t * stage.DURATIONS[shot]
					stage._process(.001)
					var size: Vector2 = stage.camera.get_viewport().get_visible_rect().size
					for w in stage.current._wheel_defs:
						var at: Vector2 = stage.camera.unproject_position(stage.current.to_global(w[0])) / size
						_check(at.x > .02 and at.x < .98 and at.y > .02 and at.y < .977,
							"%s wheel outside frame %s at %d" % [car.id, at, shot])
	m._accept()
	await create_timer(1.).timeout
	_check(m.screen == "main", "start failed")
	_check(stage.turntable.position.length() < .01, "turntable did not return")
	for other in stage._field:
		_check(not other.visible, "visible rival in main menu")
	m._back()
	await create_timer(1.).timeout
	_check(m.screen == "title" and stage._field[0].visible, "return to title failed")
	print("Opening: %d drivers, %d vehicles, %d shaded meshes, %d failure(s)" % [
		game.CHARACTERS.size(), game.Fleet.MODELS.size(), stage._finish.cache.size(), failures])
	quit(1 if failures else 0)
