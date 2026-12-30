extends SceneTree
## godot --headless --fixed-fps 60 -s tools/tracks/tour_check.gd
var failures := 0

func _initialize() -> void:
	_check_tour.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)

func _check_tour() -> void:
	var game = root.get_node("Game")
	game.autotest = true
	game.laps = 5
	var keys := {}
	var raced := 0
	for mode in game.MODE_NAMES:
		if game.FIXED_COURSE.has(mode):
			continue   # Elimination and Free Drive never race a tour course
		raced += 1
		game.mode = mode
		keys[game.best_time_key(32)] = true
		if mode in ["sprint","turbo"]:
			_check(not game.cup_tracks(7).has(game.FREE_DRIVE_TRACK), "Free drive in competitive grid")
	_check(keys.size() == raced-1, "Only single race and GP share records")
	for id in [32,33]:
		game.track_index = id
		game.mode = "sprint" if id == 32 else "turbo"
		game.player_character = id-2
		game.reset_vehicle()
		var key: String = game.best_time_key()
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var r = current_scene
		while r.state == "loading":
			await process_frame
		r.set_process(false)
		_check(game.best_time_key() == key,"Changed record key after load")
		_check(r.def.name == game.TRACK_NAMES[id] and r.karts.size() == 8, "Course or field mismatch")
		_check(r.player.model.driver_rig != null, "Missing custom racer")
		_check(not r.item_boxes.is_empty(), "Missing items")
		for span in r.def.crossings:
			_check(span[1]+span[2] < r.track.n, "Crossing beyond finish")
		for pad in r.builder.boost_pads:
			_check(not r.spans.in_gap(int(pad.i),int(pad.len)), "Boost in air gap")
		if id == 32:
			_check(game.laps == 1 and r.karts.back() == r.player, "Last Dash start")
		else:
			_check(game.laps == 5, "Last Dash overwrote chosen laps")
			var prizes := {}
			for place in range(1,9):
				r.player.place = place
				for j in 64:
					prizes[r.roll_item(r.player)] = true
			_check(prizes.size() == 3 and prizes.has_all(["twin","jelly","mega"]), "Turbo pool")
		# Outer boxes must still register at the edge of the pickup radius.
		var count := 0
		for row in r._item_rows:
			for box in row.boxes:
				count += 1
				# The radius overlaps neighbouring lanes. Probe inner lanes
				# along the road and each outside lane away from the row.
				var away: Vector3 = box.basis.z
				if box == row.boxes.front() or box == row.boxes.back():
					away = (box.position-row.center).normalized()
				r.player.position = box.position + away*2.34
				r.player.item = ""
				r.player.roulette = 0.
				r._check_boxes(.008)
				_check(not box.active, "Missed pickup")
				r.player.position = Vector3(0,900,0)
				r._check_boxes(2.3)
				_check(box.active, "Distant pickup failed to recharge")
			r.player.item = ""
			r.player.roulette = 0.
			r.player.position = row.boxes[0].position.lerp(row.boxes[1].position,.5)
			r._check_boxes(.008)
			_check(not row.boxes[0].active and row.boxes[1].active, "Simultaneous pickup order")
		_check(count == r.item_boxes.size(), "Pickup row mismatch")
		# Return to the picker before asking for the next mode's lap record.
		r.queue_free()
		await process_frame
		_check(game.laps == 5, "Lost saved lap count on exit")
	print("tour_check: %d failure(s)" % failures)
	quit(1 if failures else 0)
