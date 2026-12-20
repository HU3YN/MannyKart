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

func _studio(menu, game) -> void:
	var previous: String = menu.screen
	var row: int = menu.sel
	var chosen: Dictionary = game.player_cdata()
	var model = menu.stage.current
	menu._open_studio()
	_check(menu.screen == "studio" and menu.stage.studio.visible and not menu.stage.course.visible, "Studio set")
	_check(not menu.help.visible and not menu.backdrop.visible, "Unexpected menu layers")
	_check(menu.stage.camera.environment == menu.stage.studio.environment, "Lighting override")
	menu._accept()
	_check(not menu._photo.moving, "Pause rotation")
	for i in [1, 2, 0, 2]:
		menu._photo.set_light(i)
		_check(menu.stage.studio.lighting == i, "Studio light")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	for j in 12:
		menu._photo.handle(wheel, Vector2.ZERO)
	_check(menu._photo.zoom_target == 17., "Zoom bounds")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	menu._photo.handle(press, Vector2(960,540))
	var start_angle: float = menu.stage.spin
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(70, 40)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	menu._photo.handle(drag, Vector2(1030,580))
	_check(menu.stage.spin != start_angle and menu._photo.lift_target > 0., "Camera orbit")
	menu.stage.zoom = 17.
	menu.stage.camera_lift = 1.
	menu.on_back.call()
	_check(menu.screen == previous and menu.sel == row, "Studio return")
	_check(menu.stage.current == model and game.player_cdata() == chosen, "Studio changed the build")
	_check(menu.stage.zoom == 0. and menu.stage.camera_lift == 0. and menu.stage.studio.lighting == 0, "Studio reset")
	_check(menu.help.visible and menu.backdrop.visible, "Missing menu layers")


func _run() -> void:
	var game = root.get_node("Game")
	game.autotest = true
	game.player_character = 23
	game.mode = "single"
	game.menu_screen = "kart"
	game.reset_vehicle()
	var settings := ConfigFile.new()
	game._load_favorites(settings)
	_check(game.favorites.is_empty(), "Old settings should start without favorites")
	settings.set_value("favorites", "sport", [5, 8, 2, 2, 3])
	settings.set_value("favorites", "cross", [-1, -1, 3, 99, 0])
	settings.set_value("favorites", "rig", ["blue", 6, 4, 0, 0])
	settings.set_value("favorites", "cruise", [4])
	game._load_favorites(settings)
	_check(game.favorites == {"sport": [5, 8, 2, 2, 3]}, "Malformed favorite not isolated")
	game.favorites.clear()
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
		if slot >= 3:
			var numbered := false
			for part in preview.body_root.get_children():
				if part is Label3D and part.text == preview._d.num:
					numbered = true
			_check(numbered, "Missing driver number on " + ride.id)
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
	_studio(menu, game)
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
	_studio(menu, game)
	# A saved setup is local to its model, and can be changed, recalled or removed.
	menu._anim.favorite_action.call(true)
	_check(game.favorites.get("sport") == game.current_look(), "Favorite save")
	menu._select(1)
	menu._move("ui_right")
	_check(game.player_cdata() != chosen, "Favorite edit")
	menu._anim.favorite_action.call(false)
	_check(game.player_cdata() == chosen, "Load favorite")
	menu._select(3)
	menu._move("ui_right")
	menu._anim.favorite_action.call(true)
	var updated: Dictionary = game.player_cdata()
	menu._anim.favorite_action.call(false)
	_check(game.current_look() == game.SIGNATURE, "Reset to stock")
	menu._anim.favorite_action.call(false)
	_check(game.player_cdata() == updated, "Updated favorite lost")
	menu._select(5)
	menu._accept()
	_check(menu.screen == "track", "Could not continue to courses")
	_check(not menu.stage.studio.visible and menu.stage.course.visible and menu.stage.sun.visible, "Course not restored")
	_check(menu.stage.camera.environment == null, "Studio lighting leaked into course view")
	menu.on_back.call()
	_check(menu.screen == "paint", "Back from course")
	menu.on_back.call()
	_check(menu.screen == "kart" and menu.sel == 12 and game.player_cdata() == updated, "Vehicle changed on return")
	menu._choose_view(2)
	menu._select(10)
	_check(game.current_look() == game.SIGNATURE, "Favorite leaked to another vehicle")
	menu._select(12)
	_check(game.player_cdata() == updated and menu._anim.angle_id == 2, "Saved ride or view lost")
	menu._accept()
	menu._anim.favorite_action.call(true)
	_check(not game.favorites.has("sport") and game.player_cdata() == updated, "Remove favorite")
	menu.on_back.call()
	for i in game.CHASSIS.size():
		menu._select(i)
		await process_frame
	_check(menu.stage._cache.size() <= 36, "Unbounded cache")
	game.reset_vehicle()
	_check(game.player_cdata().chassis == game.CHARACTERS[23].weight and game.kart_trim == -1 and game.kart_rim == 0, "Signature setup")
	print("showroom_check: %d models, 3 paint channels, 4 finishes, 10 wheel choices, favorites, studio, %d failure(s)" % [ids.size(), failures])
	quit(1 if failures else 0)
