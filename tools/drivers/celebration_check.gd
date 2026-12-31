extends SceneTree
## godot --headless --path . -s tools/drivers/celebration_check.gd
## Check the steering hand and the return to the moving grip at race speed.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := root.get_node("Game")
	game.autotest = true
	var track := TrackData.new()
	track.build(Tracks.get_track(0).control)
	var count := 0
	var failures := 0
	for c in game.CHARACTERS:
		for vehicle in game.CHASSIS:
			var data: Dictionary = c.duplicate()
			data.chassis = vehicle.id
			var k = load("res://scripts/kart.gd").new()
			k.setup(track, data, count, true, 28.)
			root.add_child(k)
			k.place_at(8, 0.)
			k.frozen = false
			k.fspeed = 22.
			k.vel = k.heading * k.fspeed
			k.place = 1 if count%2 == 0 else 6
			var rig = k.model.driver_rig
			if c.name == "Boo Neutral":
				k.finished = true
				for frame in 100:
					k._update_transform(1./30.)
					if not rig.head.global_transform.is_finite() or rig.has_node("Wob_PalmR"):
						failures += 1
						break
				count += 1
				k.free()
				continue
			var left := rig.get_node("Wob_PalmL") as Node3D
			var right := rig.get_node("Wob_PalmR") as Node3D
			var ok := true
			var high := 0.
			var previous := right.position
			for frame in 100:
				k.finished = frame >= 6
				k.in_steer = .65 * sin(frame * .09)
				k._update_transform(1./30.)
				var grip_gap: float = right.global_position.distance_to(k.model.grip_r.global_position)
				ok = ok and left.global_position.distance_to(k.model.grip_l.global_position) < .001
				if frame < 29 or frame >= 94:
					ok = ok and grip_gap < .001
				high = maxf(high, right.position.y)
				ok = ok and right.position.distance_to(previous) < .14
				previous = right.position
				for part in ["Wob_UpperR", "Wob_LowerR", "Wob_PalmR"]:
					ok = ok and rig.get_node(part).global_transform.is_finite()
			if not ok or high < .71:
				failures += 1
				push_error("Finish pose failed for %s / %s, height %.3f" % [c.name, vehicle.id, high])
			count += 1
			k.free()
	print("Celebrations: %d combinations, %d failure(s)" % [count, failures])
	quit(int(failures > 0 or count == 0))
