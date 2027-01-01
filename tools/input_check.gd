extends SceneTree
## Walks the whole menu flow with simulated keys (arrows, Enter, Esc, Backspace),
## including going back, and into a race; reports what each screen did.
## godot --headless --path . -s res://tools/input_check.gd

var g
var menu
var _saved := ""
var _created_settings := false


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
	# wait out any wipe
	while g.is_transitioning():
		await process_frame


func _hold(code: Key, secs: float) -> void:
	_key(code, true)
	await create_timer(secs).timeout
	_key(code, false)
	await create_timer(0.3).timeout


func _mouse(c: Control, button := 0) -> void:
	var pos: Vector2 = root.get_final_transform() * c.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await create_timer(0.15).timeout
	if button != 0:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			e.pressed = down
			e.position = pos
			e.global_position = pos
			Input.parse_input_event(e)
			await create_timer(0.05).timeout
		await create_timer(0.3).timeout
		while g.is_transitioning():
			await process_frame


func _wait_menu() -> void:
	for i in 2000:
		await process_frame
		if current_scene and current_scene.get("screen") != null and not g.is_transitioning():
			break
	menu = current_scene
	await create_timer(0.3).timeout


func _p(what: String) -> void:
	print("[menu] %-34s screen=%-9s sel=%d" % [what, menu.screen, menu.sel])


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
	g.player_character = 0
	g.track_index = 0
	g.favorites.clear()
	g.kart_chassis = ""
	g.kart_paint = -1
	g.laps = 1
	g.height_limit = 0
	g.sun_shadows = true
	g.menu_screen = ""
	change_scene_to_file("res://scenes/title.tscn")
	await _wait_menu()
	_p("start")
	await _tap(KEY_ENTER)
	_p("Enter on title")
	await _tap(KEY_DOWN)
	await _tap(KEY_DOWN)
	_p("Down x2")
	await _tap(KEY_UP)
	await _tap(KEY_UP)
	await _tap(KEY_UP)
	_p("Up x3 (wraps)")
	var s0: int = menu.sel
	await _hold(KEY_DOWN, 1.0)
	_p("Held Down 1.0s from %d (repeats)" % s0)
	# Check each visible group and return focus, including both navigation routes.
	var classic := ["gp", "single", "time_trial", "options", "quit"]
	var arcade := ["elimination", "free_drive", "duel", "pure", "sprint", "turbo", "options", "quit"]
	var action := func(card): return card[0]
	menu._select(0)
	for group in [classic, arcade]:
		if group == arcade:
			await _hold(KEY_RIGHT, 0.6)
		if menu.main_entries.map(action) != group or menu.items.size() != group.size():
			_finish(false)
			return
		for i in group.size() - 2:
			menu._select(i)
			await _tap(KEY_ENTER)
			_p("Enter on " + group[i])
			if menu.screen != "class" or g.mode != group[i]:
				_finish(false)
				return
			await _tap(KEY_ESCAPE)
			if menu.screen != "main" or menu.sel != i or menu.main_entries.map(action) != group:
				_finish(false)
				return
	await _tap(KEY_LEFT)  # Turbo Rush to Last Dash in the left column
	if menu.sel != arcade.find("sprint"):
		_finish(false)
		return
	await _tap(KEY_LEFT)
	if menu.main_entries.map(action) != classic:
		_finish(false)
		return
	await _mouse(menu.cur.get_node("Arcade"), MOUSE_BUTTON_LEFT)
	if menu.main_entries.map(action) != arcade:
		_finish(false)
		return
	await _mouse(menu.cur.get_node("Classic"), MOUSE_BUTTON_LEFT)
	var options := classic.find("options")
	await _tap(KEY_UP)
	await _tap(KEY_RIGHT)
	if menu.main_entries.map(action) != classic or menu.sel != classic.find("quit"):
		_finish(false)
		return
	await _tap(KEY_LEFT)
	if menu.sel != options:
		_finish(false)
		return
	await _tap(KEY_ENTER)
	_p("Enter on Options")
	if menu.screen != "options":
		_finish(false)
		return
	var laps0: int = g.laps
	await _tap(KEY_RIGHT)
	print("[menu] Right on Laps: %d -> %d" % [laps0, g.laps])
	await _tap(KEY_LEFT)
	print("[menu] Left on Laps: -> %d" % g.laps)
	menu._select(menu.OPT_ROWS.find("3D resolution cap"))
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	await _tap(KEY_LEFT)
	g.height_limit = 0
	g.sun_shadows = true
	g.load_settings()
	if g.HEIGHT_LIMITS[g.height_limit] != 720 or g.sun_shadows or menu.stage.sun.shadow_enabled:
		_finish(false)
		return
	await _tap(KEY_ESCAPE)
	_p("Esc from Options")
	await _tap(KEY_ESCAPE)
	_p("Esc from main")
	await _tap(KEY_SPACE)
	_p("Space on title")
	# Single Race
	menu._select(classic.find("single"))
	await _tap(KEY_ENTER)
	_p("Enter on Single Race (mode=%s)" % g.mode)
	await _tap(KEY_RIGHT)
	_p("Right on class")
	await _tap(KEY_ESCAPE)
	_p("Esc from class")
	await _mouse(menu.items[options])
	_p("Mouse over Options card")
	await _mouse(menu.items[classic.find("single")], MOUSE_BUTTON_LEFT)
	_p("Mouse click on Single Race")
	await _mouse(menu.items[0], MOUSE_BUTTON_RIGHT)
	_p("Right-click on class")
	menu._select(classic.find("single"))   # the mouse may now hover another card
	await _tap(KEY_ENTER)
	_p("Enter on Single Race again")
	await _tap(KEY_LEFT)
	await _tap(KEY_ENTER)
	_p("Left + Enter on class (class=%d)" % g.speed_class)
	await _tap(KEY_ENTER)  # confirm bot difficulty
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	_p("Right + Down on racer grid")
	await _tap(KEY_UP)
	await _tap(KEY_LEFT)
	_p("Up + Left on racer grid")
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	_p("Right + Enter on racer (char=%d)" % g.player_character)
	await _tap(KEY_BACKSPACE)
	_p("Backspace from kart")
	await _tap(KEY_ENTER)
	_p("Enter on racer again")
	await _tap(KEY_RIGHT)
	var chassis: String = g.kart_chassis
	await _tap(KEY_ENTER)
	_p("Enter on vehicle")
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	var paint: int = g.kart_paint
	await _tap(KEY_V)
	_p("Open Studio")
	var studio_ok: bool = menu.screen == "studio"
	await _tap(KEY_ESCAPE)
	studio_ok = studio_ok and menu.screen == "paint" and menu.sel == 0
	await _tap(KEY_UP)  # wrap from body colour to Choose course
	await _tap(KEY_ENTER)
	_p("Enter on Choose course")
	await _tap(KEY_DOWN)
	_p("Down on track grid")
	var slot: int = menu.sel
	await _tap(KEY_V)
	if not menu._poster or menu._poster.course != g.track_index:
		_finish(false)
		return
	await _tap(KEY_RIGHT)
	if menu._poster.course != g.track_index or menu.sel == slot:
		_finish(false)
		return
	await _mouse(menu._poster, MOUSE_BUTTON_WHEEL_UP)
	await _tap(KEY_ESCAPE)
	if menu._poster or menu.screen != "track" or menu.sel != slot:
		_finish(false)
		return
	_p("Returned from course preview")
	await _tap(KEY_ESCAPE)
	_p("Esc from track")
	menu._select(menu.items.size() - 1)
	await _tap(KEY_ENTER)
	await _tap(KEY_RIGHT)
	_p("Right on track")
	var course: int = g.track_index
	if menu.screen != "track" or not studio_ok or paint < 0 or chassis.is_empty():
		_finish(false)
		return
	await _tap(KEY_V)
	if not menu._poster or menu._poster.course != course:
		_finish(false)
		return
	_key(KEY_ENTER, true)
	await create_timer(0.06).timeout
	_key(KEY_ENTER, false)
	print("[menu] Enter on track %d -> wipe started=%s" % [g.track_index, g.is_transitioning()])
	for i in 4000:
		await process_frame
		if current_scene and current_scene.get("karts") != null and current_scene.state != "loading" and not g.is_transitioning():
			break
	if not current_scene or current_scene.get("player") == null:
		_finish(false)
		return
	var race = current_scene
	var p = race.player
	print("[race] scene=%s state=%s karts=%d track=%s" % [race.name, race.state, race.karts.size(), race.def["name"]])
	print("[race] player=%s chassis=%s paint=%s stats=%s" % [p.display_name, p.char_data.get("chassis"), (p.char_data["kart"] as Color).to_html(false), p.stats])
	var ok: bool = p.char_data.kart == g.PAINTS[paint] and p.char_data.chassis == chassis
	ok = ok and g.track_index == course and race.karts.size() == 8
	ok = ok and not race.sun.shadow_enabled and root.scaling_3d_scale * root.size.y <= 721.
	print("[race] vehicle, paint, course, field and graphics match: ", ok)
	_finish(ok)


func _finish(ok: bool) -> void:
	if not ok:
		push_error("Menu flow failed on %s at row %d" % [menu.screen, menu.sel])
	print("[menu] done")
	root.get_node("Game").request_quit(0 if ok else 1)


func _finalize() -> void:
	if _saved != "":
		var file := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		if file:
			file.store_string(_saved)
	elif _created_settings and FileAccess.file_exists("user://settings.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
