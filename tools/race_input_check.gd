extends SceneTree
## Drives a real race with simulated arrow keys and reports what the player's kart did.

var race

func _init() -> void:
	_run.call_deferred()

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func _hold(code: Key, secs: float) -> void:
	_key(code, true)
	await create_timer(secs).timeout
	_key(code, false)
	await process_frame

func _tap(code: Key) -> void:
	await _hold(code, 0.1)
	await process_frame

func _yaw(k) -> float:
	return rad_to_deg(atan2(-k.heading.x, -k.heading.z))

func _focused() -> String:
	var f = root.gui_get_focus_owner()
	return f.text if f is Button else str(f)

func _run() -> void:
	var g = root.get_node("Game")
	g.laps = 1
	g.start_race()
	await create_timer(0.5).timeout
	race = current_scene
	while race.state != "race":
		await process_frame
	var k = race.player
	print("GO. speed=%.1f" % k.fspeed)
	await _hold(KEY_DOWN, 2.0)
	print("Down 2s from standstill: speed=%.1f (negative = reversing)" % k.fspeed)
	await create_timer(1.0).timeout
	await _hold(KEY_UP, 3.0)
	print("Up 3s: speed=%.1f" % k.fspeed)
	_key(KEY_UP, true)
	var y0 := _yaw(k)
	await _hold(KEY_LEFT, 0.8)
	var y1 := _yaw(k)
	await _hold(KEY_RIGHT, 0.8)
	var y2 := _yaw(k)
	print("Left 0.8s: yaw %+.0f deg, then Right 0.8s: yaw %+.0f deg (left should be +, right -)" % [wrapf(y1 - y0, -180, 180), wrapf(y2 - y1, -180, 180)])
	var s0: float = k.fspeed
	await _hold(KEY_DOWN, 0.6)
	print("Up+Down 0.6s: speed %.1f -> %.1f (should drop)" % [s0, k.fspeed])
	_key(KEY_UP, false)
	await _hold(KEY_DOWN, 1.5)
	print("Down 1.5s: speed=%.1f" % k.fspeed)
	await _tap(KEY_ESCAPE)
	print("Esc: paused=%s focus=%s" % [race.paused, _focused()])
	await _tap(KEY_DOWN)
	print("Down: focus=%s" % _focused())
	await _tap(KEY_DOWN)
	print("Down: focus=%s" % _focused())
	await _tap(KEY_UP)
	print("Up: focus=%s" % _focused())
	await _tap(KEY_ESCAPE)
	print("Esc again: paused=%s" % race.paused)
	quit()
