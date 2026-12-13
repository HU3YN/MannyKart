extends Node
## Deterministic replay of 8 AI karts on the real tracks, for proving that a
## change leaves driving, drifting and the kart body animation exactly as they
## were. Physics runs at the game's 120 Hz substep and the visual update at a
## fixed 60 fps, with scripted hits, item boosts and wall shoves. It prints one
## SHA-256 per track over every kart's position, heading, speed, drift, boost,
## spin-out and rendered body transform. Run it on two commits and compare.
##
## Also checks the read-only driver state (Kart.get_driver_state) and the seat
## anchor when the build has them.
##
## Run: godot --headless --path . res://tools/drive_replay_check.tscn -- [--tracks=0,1,2,3] [--secs=40]

const DT := 1.0 / 120.0

var fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var tracks := [0, 1, 2, 3]
	var secs := 40.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tracks="):
			tracks = []
			for p in a.substr(9).split(","):
				tracks.append(int(p))
		elif a.begins_with("--secs="):
			secs = float(a.substr(7))
	var all := HashingContext.new()
	all.start(HashingContext.HASH_SHA256)
	for ti in tracks:
		var h := _replay(ti, secs)
		print("HASH track %d %s" % [ti, h])
		all.update(h.to_utf8_buffer())
	print("HASH all %s" % all.finish().hex_encode())
	print("drive_replay_check: %d failure(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _replay(ti: int, secs: float) -> String:
	seed(4242 + ti)
	var td := TrackData.new()
	td.build(Tracks.get_track(ti)["control"])
	var karts: Array[Kart] = []
	for slot in 8:
		var k := Kart.new()
		k.setup(td, Game.CHARACTERS[slot % Game.CHARACTERS.size()], slot, false, 28.0)
		k.name = "Kart_%d" % slot
		add_child(k)
		k.set_process(false)          # the visual update is stepped by hand below
		k.place_at(TrackBuilder.grid_index_for(td, slot), TrackBuilder.grid_lat_for(td, slot))
		k.controller = AIDriver.new(slot * 31 + 7, 0.82 + slot * 0.02)
		k.frozen = false
		karts.append(k)
	var has_state := karts[0].has_method("get_driver_state")
	var seen := {"drift": 0, "drift_dirs": {}, "tiers": {}, "boost": 0, "item_boost": 0, "spin_start": 0,
		"wall": 0, "land": 0, "hop": 0, "slip_max": 0.0, "mismatch": 0, "frames": 0, "frame_stale": 0}
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var n := int(round(secs / DT))
	var t := 0.0
	for i in n:
		for k in karts:
			(k.controller as AIDriver).update(k, DT, null)
		# scripted events so spin-outs, item boosts and wall hits all happen
		if i == int(8.0 / DT):
			karts[2].hit(1.0)
		if i == int(12.0 / DT):
			karts[3].add_boost(1.6, 1)
		if i == int(16.0 / DT):
			karts[5].hit(1.4)
		if i >= int(20.0 / DT) and i < int(21.5 / DT):
			karts[6].in_steer = 1.0       # steer hard into the wall
		for k in karts:
			k.step(DT, t)
		t += DT
		if i % 2 == 1:
			for k in karts:
				k._update_transform(DT * 2.0)
				if has_state:
					_inspect(k, seen)
		if i % 60 == 0:
			var line := ""
			for k in karts:
				var m := k.model
				line += "%s|%s|%.5f|%s|%d|%.4f|%.4f|%s|%s|%s|%s|%s\n" % [
					_v(k.position), _v(k.heading), k.fspeed, k.drifting, k.drift_tier, k.boost_time,
					k.spin_time, _v(m.rotation), _v(m.position), _v(m.scale), _v(m.driver.rotation), _v(m.steer_fl.rotation)]
			ctx.update(line.to_utf8_buffer())
	if has_state:
		_report(ti, karts, seen)
	for k in karts:
		k.queue_free()
	return ctx.finish().hex_encode()


func _v(v: Vector3) -> String:
	return "%.5f,%.5f,%.5f" % [v.x, v.y, v.z]


func _inspect(k: Kart, seen: Dictionary) -> void:
	var s = k.call("get_driver_state")
	if s == null:
		seen["mismatch"] += 1
		return
	seen["frames"] += 1
	if int(s.frame) != Engine.get_process_frames():
		seen["frame_stale"] += 1
	if s.drift_active != k.drifting or s.boost_active != (k.boost_time > 0.0) or s.spinout_active != (k.spin_time > 0.0) \
			or not s.position.is_equal_approx(k.global_position) or absf(s.speed - k.fspeed) > 1e-4 \
			or absf(s.roll - k.model.rotation.z) > 1e-5 or absf(s.steering_angle - k.model.steer_fl.rotation.y) > 1e-5 \
			or not s.seat_transform.is_equal_approx(k.model.seat_anchor.global_transform):
		seen["mismatch"] += 1
	if s.drift_active:
		seen["drift"] += 1
		seen["drift_dirs"][int(s.drift_direction)] = true
		seen["tiers"][int(s.drift_tier)] = true
	if s.boost_active:
		seen["boost"] += 1
		if int(s.boost_kind) == 1:
			seen["item_boost"] += 1
	if s.spinout_started:
		seen["spin_start"] += 1
	if s.wall_impact > 0.0:
		seen["wall"] += 1
	if s.landing_speed > 0.0:
		seen["land"] += 1
	if s.hopped:
		seen["hop"] += 1
	seen["slip_max"] = maxf(seen["slip_max"], absf(s.slip_angle))


func _report(ti: int, karts: Array[Kart], seen: Dictionary) -> void:
	var tag := "track %d:" % ti
	print("%s driver-state frames %d, drift %d (dirs %s, tiers %s), boost %d (item %d), spin-out starts %d, wall hits %d, landings %d, hops %d, max slip %.2f rad" % [
		tag, seen["frames"], seen["drift"], seen["drift_dirs"].keys(), seen["tiers"].keys(), seen["boost"], seen["item_boost"],
		seen["spin_start"], seen["wall"], seen["land"], seen["hop"], seen["slip_max"]])
	_check(seen["frames"] > 0 and seen["mismatch"] == 0, "%s every snapshot matches the kart (%d mismatches)" % [tag, seen["mismatch"]])
	_check(seen["frame_stale"] == 0, "%s snapshot frame number is current" % tag)
	if seen["drift"] > 0:
		_check(seen["hop"] > 0 and seen["tiers"].size() > 1, "%s drift, hop and spark tiers show up in the state" % tag)
	else:
		print("INFO  %s the AI did not drift on this track in this run" % tag)
	_check(seen["boost"] > 0 and seen["item_boost"] > 0, "%s mini-turbo and item boosts show up" % tag)
	_check(seen["spin_start"] >= 2, "%s both scripted hits start a spin-out (%d)" % [tag, seen["spin_start"]])
	_check(seen["wall"] > 0, "%s wall impacts show up" % tag)
	_check(seen["slip_max"] > 0.05, "%s slip angle moves (drifts and spin-outs)" % tag)
	var k := karts[0]
	var anchor: Node = k.model.get("seat_anchor")
	_check(anchor is Marker3D and anchor.get_parent() == k.model.body_root and anchor.name == "SeatAnchor", "%s seat anchor sits under the kart body" % tag)
	var gl: Node = k.model.get("grip_l")
	var gr: Node = k.model.get("grip_r")
	_check(gl is Marker3D and gr is Marker3D and (gl as Node3D).global_position.distance_to((gr as Node3D).global_position) > 0.2, "%s hand grips exist on the wheel rim" % tag)
	# writes to the snapshot are refused and change nothing
	var s = k.call("get_driver_state")
	var before: float = s.speed
	print("INFO  %s writing to the snapshot next: one 'DriverState is read-only' ERROR line is expected" % tag)
	s.speed = 999.0
	_check(is_equal_approx(s.speed, before), "%s snapshot ignores writes (speed still %.2f)" % [tag, s.speed])
	# a rig attached by hand gets the kart's own snapshot every frame
	var rig: Node3D = load("res://scripts/driver_rig.gd").new()
	k.model.seat_anchor.add_child(rig)
	k.model.set("driver_rig", rig)
	k._update_transform(DT * 2.0)
	_check(rig.get("state") == k.call("get_driver_state"), "%s a driver rig receives the kart's snapshot" % tag)
	k.model.set("driver_rig", null)
	rig.queue_free()
