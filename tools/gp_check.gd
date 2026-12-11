extends SceneTree
## Plays a whole Grand Prix through the real menus with simulated keys:
## race 1 is actually driven (the player's kart on AI, sped up, 1 lap),
## races 2-4 load for real but get made-up results, then standings,
## the trophy podium and back to the main menu.
## godot --headless --path . -s res://tools/gp_check.gd

var g
var _saved := ""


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
	g.laps = 1
	g.menu_screen = "main"
	change_scene_to_file("res://scenes/title.tscn")
	var menu = await _wait_scene("screen")
	menu._select(0)
	await _tap(KEY_ENTER)   # Grand Prix
	await _tap(KEY_ENTER)   # class
	await _tap(KEY_ENTER)   # racer
	print("[gp] at %s, mode=%s" % [current_scene.screen, g.mode])
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)   # START THE CUP
	for race_no in 4:
		var race = await _wait_scene("karts")
		print("[gp] race %d loaded: %s (cup_race=%d, track_index=%d, karts=%d)" % [race_no + 1, race.def["name"], g.cup_race, g.track_index, race.karts.size()])
		if race_no == 0:
			race.player.controller = load("res://scripts/ai_driver.gd").new(999, 1.0)
			Engine.time_scale = 6.0
			while not race.results_shown:
				await process_frame
			Engine.time_scale = 1.0
			print("[gp] race 1 driven: player finished %s" % g.ordinal(race.player.place))
		else:
			var names: Array = []
			for ci in g.cup_grid:
				names.append(g.CHARACTERS[ci]["name"])
			names.shuffle()
			var rows: Array = []
			for i in names.size():
				rows.append({"place": i + 1, "name": names[i], "time": 60.0 + i, "player": names[i] == g.CHARACTERS[g.player_character]["name"], "done": true, "color": Color.WHITE})
			race.state = "done"
			race.results_shown = true
			race.hud.show_results(rows, 1, false)
			print("[gp] race %d faked: winner %s" % [race_no + 1, names[0]])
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
	print("[gp] points handed out: %d (expect 4 x 58 = 232)" % total)
	await _tap(KEY_ENTER)
	await create_timer(0.5).timeout
	print("[gp] after podium: screen=%s mode=%s" % [current_scene.screen, g.mode])
	var f2 := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
	if f2 and _saved != "":
		f2.store_string(_saved)
	print("[gp] done")
	quit()
