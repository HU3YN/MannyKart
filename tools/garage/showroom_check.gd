extends SceneTree
## godot --headless --path . -s tools/garage/showroom_check.gd
## Test the actual selection, preview, paint and course screens without writing a save.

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
	game.player_character = 23
	game.mode = "single"
	game.menu_screen = "kart"
	game.reset_vehicle()
	change_scene_to_file("res://scenes/title.tscn")
	await scene_changed
	var menu = current_scene
	_check(menu.items.size() == 15 and menu.cols == 5, "Vehicle grid")
	var ids := {}
	for slot in game.CHASSIS.size():
		var ride: Dictionary = game.CHASSIS[slot]
		menu._select(slot)
		var preview = menu.stage.current
		var data: Dictionary = game.player_cdata()
		_check(data.chassis == ride.id and not ids.has(ride.id), "Wrong body " + ride.id)
		ids[ride.id] = true
		var texture = load("res://assets/ui/vehicles/%s.webp" % ride.id)
		_check(texture != null and texture.get_width() > 160, "Photo " + ride.id)
		var stats = game.kart_stats(data)
		data.chassis = ride.weight
		_check(stats == game.kart_stats(data), "Handling " + ride.id)
		var bike: bool = ride.id in ["sport", "cross", "cruise"]
		_check(preview._bike == bike and preview.rear_wheel_points.size() == (1 if bike else 2), "Tires " + ride.id)
		preview.animate(0.04, 25, 0.8)
		if bike:
			_check(absf(preview.body_root.rotation.z) > 0.01, "Bike did not lean")
		await process_frame
	menu._select(12)
	menu._accept()
	_check(menu.screen == "paint" and menu.items.size() == 6, "Paint screen")
	var original = menu.stage.current
	for preset in menu.PAINT_SETS.size():
		menu._anim.cycle_set.call()
		_check(menu._paint_set_index() == (preset + 1) % menu.PAINT_SETS.size(), "Paint set cycle")
	for row in 3:
		menu._select(row)
		menu._move("ui_left")
		_check(menu._shop_index(row) == 24, "Palette wrap")
		menu._accept(Vector2(35 + (row + 1) * 36, 84))
		_check(menu._shop_index(row) == row + 1, "Mouse swatch")
	_check(menu.stage.current == original, "Repaint rebuilt a vehicle")
	menu._select(3)
	for finish in [1, 2, 3, 0, 1]:
		menu._move("ui_right")
		_check(menu.stage.current._kmat.get_shader_parameter("paint_finish") == finish, "Finish")
	menu._accept()
	for i in range(1, game.Fleet.RIMS.size()):
		menu._move("ui_right")
		var rim: String = game.Fleet.RIMS[i]
		_check(menu.stage.current._d.rim == rim and ResourceLoader.exists("res://assets/models/karts/rim_%s.glb" % rim), "Rim " + rim)
	var colors = menu.stage.current._kmat.get_shader_parameter("slot_cols")
	for i in 3:
		var c: Color = game.PAINTS[menu.SWATCHES[i + 1]]
		_check(colors[[1, 3, 5][i]].is_equal_approx(Vector4(c.r, c.g, c.b, 1)), "Paint slot %d" % i)
	var chosen: Dictionary = game.player_cdata()
	menu._accept()
	menu._accept()
	_check(menu.screen == "track", "Could not continue to courses")
	menu.on_back.call()
	_check(menu.screen == "paint", "Back from course")
	menu.on_back.call()
	_check(menu.screen == "kart" and menu.sel == 12 and game.player_cdata() == chosen, "Vehicle changed on return")
	for i in game.CHASSIS.size():
		menu._select(i)
		await process_frame
	_check(menu.stage._cache.size() <= 36, "Unbounded cache")
	game.reset_vehicle()
	_check(game.player_cdata().chassis == game.CHARACTERS[23].weight and game.kart_trim == -1 and game.kart_rim == 0, "Signature setup")
	print("showroom_check: %d models, 3 paint channels, 4 finishes, 10 wheel choices, %d failure(s)" % [ids.size(), failures])
	quit(1 if failures else 0)
