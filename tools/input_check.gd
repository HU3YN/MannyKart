extends SceneTree
## Walks the whole menu flow with simulated keys (arrows, Enter, Esc, Backspace),
## including going back, and into a race; reports what each screen did.
## godot --headless --path . -s res://tools/input_check.gd

var g
var menu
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
	g.player_character = 0
	g.kart_chassis = ""
	g.kart_paint = -1
	g.laps = 1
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
	# Options: change laps, go back with Esc
	menu._select(3)
	await _tap(KEY_ENTER)
	_p("Enter on Options")
	var laps0: int = g.laps
	await _tap(KEY_RIGHT)
	print("[menu] Right on Laps: %d -> %d" % [laps0, g.laps])
	await _tap(KEY_LEFT)
	print("[menu] Left on Laps: -> %d" % g.laps)
	await _tap(KEY_ESCAPE)
	_p("Esc from Options")
	await _tap(KEY_ESCAPE)
	_p("Esc from main")
	await _tap(KEY_SPACE)
	_p("Space on title")
	# Single Race
	menu._select(1)
	await _tap(KEY_ENTER)
	_p("Enter on Single Race (mode=%s)" % g.mode)
	await _tap(KEY_RIGHT)
	_p("Right on class")
	await _tap(KEY_ESCAPE)
	_p("Esc from class")
	await _mouse(menu.items[3])
	_p("Mouse over Options card")
	await _mouse(menu.items[1], MOUSE_BUTTON_LEFT)
	_p("Mouse click on Single Race")
	await _mouse(menu.items[0], MOUSE_BUTTON_RIGHT)
	_p("Right-click on class")
	menu._select(1)   # the mouse may now hover another card
	await _tap(KEY_ENTER)
	_p("Enter on Single Race again")
	await _tap(KEY_LEFT)
	await _tap(KEY_ENTER)
	_p("Left + Enter on class (class=%d)" % g.speed_class)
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
	print("[menu] Right on body: chassis=%s" % g.kart_chassis)
	await _tap(KEY_DOWN)
	await _tap(KEY_RIGHT)
	await _tap(KEY_RIGHT)
	print("[menu] Down + Right x2 on paint: paint=%d" % g.kart_paint)
	await _tap(KEY_DOWN)
	await _tap(KEY_ENTER)
	_p("Down + Enter on READY")
	await _tap(KEY_DOWN)
	_p("Down on track grid")
	await _tap(KEY_ESCAPE)
	_p("Esc from track")
	await _tap(KEY_ENTER)
	await _tap(KEY_ENTER)
	await _tap(KEY_ENTER)
	_p("Enter x3 through kart rows")
	await _tap(KEY_RIGHT)
	_p("Right on track")
	_key(KEY_ENTER, true)
	await create_timer(0.06).timeout
	_key(KEY_ENTER, false)
	print("[menu] Enter on track %d -> wipe started=%s" % [g.track_index, g.is_transitioning()])
	for i in 4000:
		await process_frame
		if current_scene and current_scene.get("karts") != null and current_scene.state != "loading" and not g.is_transitioning():
			break
	var race = current_scene
	var p = race.player
	print("[race] scene=%s state=%s karts=%d track=%s" % [race.name, race.state, race.karts.size(), race.def["name"]])
	print("[race] player=%s chassis=%s paint=%s stats=%s" % [p.display_name, p.char_data.get("chassis"), (p.char_data["kart"] as Color).to_html(false), p.stats])
	var expect: Color = g.PAINTS[g.kart_paint] if g.kart_paint >= 0 else g.CHARACTERS[g.player_character]["kart"]
	print("[race] paint matches choice: %s   body built: %s" % [p.char_data["kart"] == expect, p.model._wheel_defs.size() == 4])
	var f2 := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
	if f2 and _saved != "":
		f2.store_string(_saved)
	print("[menu] done")
	quit()
