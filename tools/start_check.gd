extends SceneTree
## Rocket start: an early tap that is let go must not spoil a well-timed press.
## Run: godot --headless --path . -s tools/start_check.gd

var race

func _init() -> void:
	_run.call_deferred()

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func _run() -> void:
	var g = root.get_node("Game")
	g.laps = 1
	g.start_race()
	await create_timer(0.5).timeout
	race = current_scene
	while race.state != "countdown":
		await process_frame
	while race.state_t < 1.4:
		await process_frame
	_key(KEY_UP, true)          # too early...
	await create_timer(0.2).timeout
	_key(KEY_UP, false)         # ...and let go
	while race.state_t < 3.2:
		await process_frame
	_key(KEY_UP, true)          # well timed, held through GO
	while race.state != "race":
		await process_frame
	await process_frame
	var b: float = race.player.boost_time
	print(("PASS" if b > 0.5 else "FAIL") + "  rocket start after an early tap (boost %.2f s)" % b)
	_key(KEY_UP, false)
	quit(0 if b > 0.5 else 1)
