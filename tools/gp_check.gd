extends SceneTree
## Enter a Grand Prix through the menus, race every round with an AI driver,
## then verify standings, awards and the return to the main menu.
## godot --headless --path . --fixed-fps 60 -s tools/gp_check.gd -- [--starway | --tour]

var g
var _saved := ""
var _created_settings := false
var _prev_rows: Array = []


func _init() -> void:
	_run.call_deferred()


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	await create_timer(0.06).timeout
	_key(code, false)
	await create_timer(0.3).timeout
	while g.is_transitioning():
		await process_frame


func _wait_scene(prop: String) -> Node:
	for i in 20000:
		await process_frame
		var cs := current_scene
		if cs and cs.get(prop) != null and not g.is_transitioning() and str(cs.get("state")) != "loading":
			await create_timer(0.3).timeout
			return cs
	return current_scene


func _standings_line() -> String:
	var order: Array = g.cup_order(g.cup_points)
	var parts: PackedStringArray = []
	for ci in order:
		parts.append("%s %d" % [g.CHARACTERS[ci]["name"], g.cup_points[ci]])
	return ", ".join(parts)


func _run() -> void:
	g = root.get_node("Game")
	var f := FileAccess.open("user://settings.cfg", FileAccess.READ)
	if f:
		_saved = f.get_as_text()
		f.close()
	elif FileAccess.file_exists("user://settings.cfg"):
		push_error("Could not back up settings")
		quit(1)
		return
	else:
		_created_settings = true
	g.laps = 1
	g.menu_screen = "main"
	g.mode = "gp"
	g.track_index = 30 if "--starway" in OS.get_cmdline_user_args() else 0
	if "--tour" in OS.get_cmdline_user_args():
		g.track_index = 32
	var courses: Array = g.cup_tracks(g.cup_of(g.track_index))
	change_scene_to_file("res://scenes/title.tscn")
	var menu = await _wait_scene("screen")
	menu._select(0)
	for screen in ["class", "class", "racer", "kart", "paint"]:
		await _tap(KEY_ENTER)
		if menu.screen != screen:
			push_error("Expected %s, found %s" % [screen, menu.screen])
			quit(1)
			return
	await _tap(KEY_UP)
	await _tap(KEY_ENTER)
	await _tap(KEY_ENTER)
	for race_no in courses.size():
		var race = await _wait_scene("karts")
		if race.get("karts") != null and race.karts.size() == 8 and g.track_index == courses[race_no]:
			print("[gp] race %d loaded: %s (cup_race=%d, track_index=%d, karts=%d)" % [race_no + 1, race.def["name"], g.cup_race, g.track_index, race.karts.size()])
			if race_no > 0:
				# the grid is the last race's finishing order
				var grid: PackedStringArray = []
				for k in race.karts:
					grid.append(k.display_name)
				var want: PackedStringArray = []
				for r in _prev_rows:
					want.append(str(r["name"]))
				print("[gp] grid %s" % ", ".join(grid))
				if grid != want:
					push_error("Grid is not the last finishing order: want %s" % ", ".join(want))
					quit(1)
					return
			race.player.controller = load("res://scripts/ai_driver.gd").new(999, 1.0)
			Engine.time_scale = 6.0
			while not race.results_shown and race.race_time < 480.:
				await process_frame
			Engine.time_scale = 1.0
			if not race.results_shown:
				push_error("Timed out racing " + race.def.name)
				quit(1)
				return
			print("[gp] race driven: player finished %s" % g.ordinal(race.player.place))
			_prev_rows = (g.last_results as Array).duplicate()
		else:
			print("[gp] FAILURE")
			quit(1)
			return
		await create_timer(0.6).timeout
		var fo = root.gui_get_focus_owner()
		print("[gp] results focus: %s" % (fo.text if fo is Button else str(fo)))
		await _tap(KEY_ENTER)   # Standings
		var m = await _wait_scene("screen")
		await create_timer(3.2).timeout
		print("[gp] %s after race %d: %s" % [m.screen, g.cup_race + 1, _standings_line()])
		await _tap(KEY_ENTER)   # Next Race / Trophy ceremony
	var pod = await _wait_scene("screen")
	await create_timer(1.0).timeout
	var order: Array = g.cup_order(g.cup_points)
	print("[gp] screen=%s podium karts=%d top3=%s, %s, %s" % [pod.screen, pod.stage.step_karts.size(),
		g.CHARACTERS[order[0]]["name"], g.CHARACTERS[order[1]]["name"], g.CHARACTERS[order[2]]["name"]])
	var total := 0
	for v in g.cup_points:
		total += v
	var expected: int = courses.size() * g.CUP_POINTS.reduce(func(a, b): return a + b, 0)
	print("[gp] points handed out: %d (expect %d)" % [total, expected])
	var passed: bool = total == expected and pod.screen == "podium" and pod.stage.step_karts.size() == 3
	await _tap(KEY_ENTER)
	await create_timer(0.5).timeout
	print("[gp] after podium: screen=%s mode=%s" % [current_scene.screen, g.mode])
	print("[gp] done")
	root.get_node("Game").request_quit(0 if passed and current_scene.screen == "main" else 1)


func _finalize() -> void:
	if _saved != "":
		var file := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		if file:
			file.store_string(_saved)
	elif _created_settings and FileAccess.file_exists("user://settings.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
