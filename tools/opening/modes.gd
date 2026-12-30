extends SceneTree
## Headless check of both new paths without modifying player data.
## godot --headless --path . --fixed-fps 60 -s tools/opening/modes.gd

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
	game.player_character = game.char_index("Manny Manifold")
	game.track_index = 0
	game.menu_screen = "main"
	game.kart_chassis = "sport"
	game.kart_paint = 7
	_check(ProjectSettings.get_setting("application/config/name") == Branding.title_case(), "Title mismatch")
	for cue in game.GRID_CUES:
		_check(game.get_sfx(cue) != null and cue in game.UI_SFX, "Missing UI cue " + cue)
	var keys := {}
	for mode in ["single", "time_trial", "pure", "duel"]:
		game.mode = mode
		keys[game.best_time_key()] = true
	_check(keys.size() == 4, "Record keys overlap")
	change_scene_to_file("res://scenes/title.tscn")
	await scene_changed
	var menu = current_scene
	for mode in ["duel", "pure"]:
		var duel: bool = mode == "duel"
		menu._goto("main", 1, true)
		if menu._main_page == 0:
			menu._move("ui_right")
		menu._select(menu.main_entries.map(func(card): return card[0]).find(mode))
		menu._accept()
		_check(game.mode == mode and menu.screen == "class", "Mode selection " + mode)
		menu._accept()
		menu._accept()
		_check(menu.screen == "racer", "Missing player picker")
		var player: int = game.player_character
		var own: Dictionary = game.player_cdata()
		menu._accept()
		if duel:
			_check(menu.screen == "rival" and menu.items.size() == game.CHARACTERS.size() - 1, "Expected one entry per rival")
			for i in menu.items.size():
				menu._select(i)
				_check(menu.stage.current.racer_name != own.name, "Duplicate driver in Duel")
			menu._select(2)
			var rival: String = menu.stage.current.racer_name
			menu._accept()
			_check(game.CHARACTERS[game.valid_opponent()].name == rival, "Selected rival lost")
			_check(game.player_cdata() == own, "Rival changed player setup")
			menu.on_back.call()
			_check(menu.screen == "rival" and menu.sel == 2, "Rival back navigation")
			menu._accept()
		_check(menu.screen == "kart", "Missing garage")
		_check(game.race_rivals().size() == (1 if duel else 7), "Wrong field size")
		_check(player not in game.race_rivals(), "Duplicate player")
		menu._accept()
		menu._move("ui_right")
		menu._select(menu.items.size() - 1)
		game.track_index = game.FREE_DRIVE_TRACK
		menu._accept()
		# Starway's two courses are Arcade modes now, never in a race's track list
		_check(menu.screen == "track" and menu.items.size() == 4, "Wrong first page")
		_check(game.track_index not in [game.STARWAY_TRACK, game.FREE_DRIVE_TRACK] and not game.is_rally(), "Starway course in a normal race")
		_check(game.race_card().mode.begins_with(game.MODE_NAMES[mode].to_upper()), "Wrong intro")
		game._fx.show_now(game.race_card())
		await create_timer(.65).timeout
		game._fx.hide_now()
	# Elimination and Free Drive: own course, no track select, Elimination is 3 laps
	for mode in ["elimination", "free_drive"]:
		menu._goto("main", 1, true)
		if menu._main_page == 0:
			menu._move("ui_right")
		menu._select(menu.main_entries.map(func(card): return card[0]).find(mode))
		menu._accept()
		_check(game.mode == mode and menu.screen == "class", "Mode selection " + mode)
		_check(game.fixed_course() == (game.STARWAY_TRACK if mode == "elimination" else game.FREE_DRIVE_TRACK), "Wrong course for " + mode)
		_check(game.is_rally() == (mode == "elimination") and game.is_free_drive() == (mode == "free_drive"), "Wrong rules for " + mode)
		_check(menu.items.size() == (6 if mode == "elimination" else 3), "Wrong setup rows for " + mode)
		if mode == "elimination":
			_check("3 LAPS" in game.race_card().mode, "Elimination is not 3 laps")
	game.mode = "single"
	game.duel_opponent = game.player_character
	_check(game.valid_opponent() != game.player_character, "Self as rival")
	print("Duel and Pure Race: %d failure(s)" % failures)
	quit(1 if failures else 0)
