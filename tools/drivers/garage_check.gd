extends SceneTree
## godot --headless --path . -s tools/drivers/garage_check.gd
## Exercise every slot through the real picker and into the race grids.

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var game = root.get_node("Game")
	var ui = load("res://scripts/menu_ui.gd")
	var grid_script = load(get_script().resource_path.get_base_dir().path_join("garage_grid.gd"))
	var track := TrackData.new()
	track.build(game.track_def(0).control)
	game.autotest = true
	game.menu_screen = "racer"
	game.mode = "single"
	game.player_character = 0
	seed(107)
	change_scene_to_file("res://scenes/title.tscn")
	await scene_changed
	var menu = current_scene
	var expected: Array = game.ALL_STARS + game.TOUR_RACERS + game.GUESTS + game.BASE_RACERS
	_check(menu.items.size() == 32 and menu.cols == 8, "Expected four rows of eight")
	_check(menu.sel == 24, "Existing Juke save moved to a different driver")
	var seen := {}
	var photos := {}
	var opponents := {}
	for slot in expected.size():
		var name: String = expected[slot].name
		menu._select(slot)
		_check(menu.stage.current.racer_name == name, "Incorrect preview for " + name)
		menu._accept()
		var id: int = game.player_character
		_check(menu.screen == "kart" and game.player_cdata().name == name, "Incorrect selection for " + name)
		_check(not seen.has(id), "Duplicate driver " + name)
		seen[id] = true
		var portrait = ui.portraits.get(id)
		_check(portrait != null, "Missing portrait for " + name)
		if portrait:
			photos[portrait.resource_path] = true
		for mode in ["single", "time_trial", "rally"]:
			var grid = grid_script.new()
			grid.track = track
			grid.def = {"theme": {}}   # _spawn_karts reads the course theme (vintage field)
			game.mode = "time_trial" if mode == "time_trial" else "single"
			root.add_child(grid)
			if mode == "rally":
				grid._spawn_rally()
			else:
				grid._spawn_karts()
			var ids := {}
			for kart in grid.karts:
				ids[kart.char_index] = true
				if mode == "rally" and not kart.is_player:
					opponents[kart.char_index] = true
			var count := 24 if mode == "rally" else (1 if mode == "time_trial" else 8)
			_check(grid.karts.size() == count and ids.size() == count, "Wrong field for %s in %s" % [name, mode])
			_check(grid.player.display_name == name and grid.player.model.head != null, "Wrong race driver " + name)
			if slot < game.ALL_STARS.size():
				var path := KartModel.RACER_DIR + name.to_lower() + ".glb"
				_check(KartModel._racer_cache.has(path) and grid.player.model._d.num != "1", "Fallback model or kart for " + name)
			_check(grid.player.model.driver_rig != null and not grid.player.model.driver.visible, "Missing animated rig for " + name)
			grid.free()
		print("Checked ", name, " in slot ", slot + 1)
		menu._goto("racer", 1, true)
		_check(menu.sel == slot, "Selection lost on return from kart setup")
		await process_frame
		await process_frame
	_check(photos.size() == expected.size(), "Portrait count mismatch")
	_check(opponents.size() == expected.size(), "Rally excluded some drivers")
	print("garage_check: %d drivers, %d portraits, %d grids, %d failure(s)" % [seen.size(), photos.size(), seen.size()*3, failures])
	quit(1 if failures else 0)
