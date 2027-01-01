extends SceneTree
## godot --headless --fixed-fps 60 -s tools/grid_intro_check.gd
## Exercise the same camera handoff for a full race, a solo start and a rally.
var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var g = root.get_node("Game")
	g.autotest = true
	_check(g.get_sfx("grandstand") != null, "Missing crowd sound")
	for setup in [[0, "single", "medium", 12], [3, "time_trial", "sport", 23],
			[28, "single", "titan", 18], [29, "single", "pip", 0]]:
		g.track_index = setup[0]
		g.mode = setup[1]
		g.kart_chassis = setup[2]
		g.player_character = setup[3]
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var race = current_scene
		while race.state == "loading":
			await process_frame
		race.set_process(false)
		var kart = race.player
		var start: Vector3 = kart.position
		var title = race.hud.intro_title
		race.state = "intro"
		race.state_t = 0.
		race._start_intro()
		_check(title.course == g.TRACK_NAMES[g.track_index].to_upper(), "Wrong course title")
		_check(title.visible and title.racer == kart.display_name.to_upper(), "Wrong racer")
		_check(title.ride.begins_with(g.CHASSIS[g.Fleet.index(g.kart_chassis)].name.to_upper()), "Wrong vehicle")
		for t in [1.2, 1.86, 2.7, 3.77]:
			race.state_t = t
			race._intro(.016)
			_check(race.camera.transform.is_finite(), "Invalid camera pose")
			if t >= 1.86:
				var face: Vector2 = race.camera.unproject_position(kart.model.head.global_position) / root.get_visible_rect().size
				_check(face.x > .5 and face.x < .9 and face.y > .11 and face.y < .8, "Head outside frame %s" % face)
		if race.free_drive:
			_check(race.grid_party == null, "Free Drive must stay open")
		else:
			# Headless runs normally omit the decorative meshes.
			var party = load("res://scripts/grid_party.gd").new()
			party.build(race)
			party.update("intro", 2.)
			_check(party.paper.visible, "Missing intro streamers")
			party.update("countdown", 1.)
			_check(not party.paper.visible, "Countdown should stay clear")
			party.update("race", .6)
			_check(party.paper.visible, "Missing launch effect")
			party.update("race", 2.6)
			_check(party.paper == null, "Launch effect retained after start")
		if setup[0] == 3:
			Input.action_press("ui_accept")
		else:
			race.state_t = race.INTRO_LEN + .01
		race._intro(.016)
		Input.action_release("ui_accept")
		_check(race.state == "countdown" and not title.visible, "Grid handoff")
		_check(kart.model.grid_gaze == Vector3.ZERO and kart.position == start and kart.frozen, "Leaked portrait pose or moved driver")
		_check(race.camera.position.is_equal_approx(race._chase_pose()[0]), "Chase discontinuity")
		print("[grid] ", title.course, " / ", title.ride, " / ", race.karts.size(), " entrants")
	print("[grid] %d failure(s)" % failures)
	root.get_node("Game").request_quit(int(failures > 0))
