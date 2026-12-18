extends SceneTree
## godot --headless --path . -s tools/tracks/platinum_check.gd
## Run alongside horizons_check --traversal. Test the Marquee landmarks
## in the actual race environment and sample the tram cabins above the glides.

const EXPECTED := {
	24: ["BumbleBalloon", "MillWheel", "LilyPondKoi"],
	25: ["Aurora", "Cableway523", "Cableway1770"],
	26: ["StarlightWheel"],
	27: [],
}

var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var game := root.get_node("Game")
	game.graphics = 0
	game.mode = "time_trial"
	for course in EXPECTED:
		game.track_index = course
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var race = current_scene
		while race.state == "loading":
			await process_frame
		race.set_process(false)
		_check(not race.env.ssr_enabled, "Low preset enabled reflections")
		for owner_id in EXPECTED:
			for landmark in EXPECTED[owner_id]:
				var prop := race.find_child(landmark, true, false)
				_check((prop != null) == (course == owner_id), "%s on track %d" % [landmark, course])
		if course == 25:
			for sample in [523, 1770]:
				_check_trams(race, sample)
		print("Checked ", race.def.name)
	print("platinum_check: %d failure(s)" % failures)
	quit(1 if failures else 0)


func _check_trams(race, sample: int) -> void:
	var rig: Node = race.find_child("Cableway%d" % sample, true, false)
	if not rig:
		return
	_check(rig.get_child_count() == 2, "Missing tram cabin")
	# Step through a complete 28-second cycle. Allow 9.5 m for each cabin
	# below its suspension point and 6 m for the glider above the guide.
	for car in rig.get_children():
		for frame in 112:
			car._process(.25)
			var point: Dictionary = race.track.query(car.global_position, sample)
			if absf(point.lat) > 14.:
				continue
			var span: Array = race.spans.launch_at(point.i)
			if span.is_empty():
				_check(false, "Cableway outside the glide")
				break
			var t: float = (point.progress - span[1]) / span[2]
			var flight_height: float = point.c.y + race.spans.height(span, t)
			_check(car.global_position.y - 9.5 > flight_height + 6., "Tram too low above glide %d" % sample)
