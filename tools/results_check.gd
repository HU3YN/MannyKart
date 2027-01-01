extends SceneTree
## godot --headless --fixed-fps 60 -s tools/results_check.gd
## Stage the last substep of each race, then use the normal camera and results flow.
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
	for setup in [[0, "single", "medium", 12], [3, "time_trial", "sport", 23],
			[26, "duel", "comet", 16], [0, "gp", "mistral", 3],
			[28, "single", "titan", 18], [29, "single", "cross", 0]]:
		g.track_index = setup[0]
		g.mode = setup[1]
		g.kart_chassis = setup[2]
		g.player_character = setup[3]
		if g.mode == "gp":
			g.start_cup(0)
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var race = current_scene
		while race.state == "loading":
			await process_frame
		race.set_process(false)
		var k = race.player
		var hud = race.hud
		race.state = "race"
		k.place_at(10,0.)
		var count := 9 if g.mode in ["time_trial","duel"] else 1
		for i in count:
			k.lap_times.append(59. + cos(i))
		k.finish_time = k.lap_times.reduce(func(x,y): return x+y)
		race.race_time = k.finish_time
		if race.rally:
			race._retire(k,21)
		else:
			k.finished = true
			if race.free_drive:
				race.stars_found = race.markers.size()
			race._on_finish(k)
		race.state_t = 1.5
		race.race_time += race.state_t
		race._update_camera(.016)
		hud.update(.016)
		_check(hud.time_label.text == g.format_time(k.finish_time), "Finish clock drift")
		if race.rally or race.free_drive:
			_check(hud.finish_card == null, "Unexpected camera cut")
		else:
			_check(hud.finish_card != null, "Missing celebration")
			var face: Vector2 = race.camera.unproject_position(k.model.head.global_position) / root.get_visible_rect().size
			_check(face.x > .5 and face.x < .9 and face.y > .05 and face.y < .8, "Driver outside frame %s" % face)
		race._show_results()
		await process_frame
		var board = hud.results_panel.get_child(1)
		var entries: Array = board.entries
		_check(not hud.root.visible and not entries.is_empty(), "Missing standings")
		_check(board.TOP + board.row_h * entries.size() <= board.END + .01, "Score sheet overflow")
		var focus := root.gui_get_focus_owner() as Button
		_check(focus != null and focus.is_visible_in_tree(), "Results lost focus")
		if g.mode == "gp":
			_check(g.cup_points[g.player_character] == g.CUP_POINTS[0] and entries[0].tag == "+15 PTS", "Cup scoring")
			_check(focus.text == "Standings", "Wrong cup action")
		else:
			_check(focus.get_node(focus.focus_neighbor_right).text == "Change Track", "Wrong navigation")
		if race.rally:
			_check(entries.size() == 9 and entries[-1].rank == 21 and entries[-1].value == "ELIMINATED", "Lost elimination")
		elif race.free_drive:
			_check(entries[0].value == "12 / 12", "Wrong star count")
		elif g.mode == "time_trial":
			_check(entries.size() == 9 and entries[3].tag == "BEST", "Wrong lap splits")
		elif g.mode == "duel":
			_check(entries.size() == 2 and board.splits == k.lap_times, "Duel splits")
		else:
			_check(entries.size() == 8 and entries[1].value.begins_with("EST") and board.note != "", "Missing estimate")
		print("[finish] ", board.mode, " / ", board.driver, " / ", entries.size(), " rows")
	print("[finish] %d failure(s)" % failures)
	root.get_node("Game").request_quit(int(failures > 0))
