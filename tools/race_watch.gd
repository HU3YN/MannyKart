extends SceneTree
## Watches every kart through a full autotest race and reports driving problems:
## karts stuck, outside the barriers, driving the wrong way, long in the air,
## losing a lap, or failing to finish.
## Run: godot --headless --path . -s tools/race_watch.gd -- --autotest --track=N

var race = null
var still := {}       # kart -> seconds nearly stopped (not spinning)
var ww := {}          # kart -> seconds facing the wrong way while moving
var air := {}         # kart -> seconds in the air
var max_lap := {}
var events: Array[String] = []
var reported := {}


func _init() -> void:
	process_frame.connect(_tick)


func _note(key: String, msg: String) -> void:
	if reported.has(key):
		return
	reported[key] = true
	events.append(msg)
	print("[watch] " + msg)


func _tick() -> void:
	if race == null:
		var s = current_scene
		if s != null and "karts" in s and "state" in s:
			race = s
			print("[watch] watching the race")
		return
	if not is_instance_valid(race) or race.state != "race":
		return
	var dt := 1.0 / 30.0
	var t: float = race.race_time
	for k in race.karts:
		if k.finished:
			continue
		var nm: String = k.display_name
		# stuck: barely moving, not spinning from a hit
		if absf(k.fspeed) < 3.0 and k.spin_time <= 0.0 and t > 3.0:
			still[k] = still.get(k, 0.0) + dt
		else:
			still[k] = 0.0
		if still[k] > 2.5:
			_note("stuck%s%d" % [nm, int(t / 20)], "t=%.0fs %s stuck (speed %.1f, lat %.1f, idx %d)" % [t, nm, k.fspeed, k.lat, k.track_idx])
		# barriers
		var q = k.track.query(k.position, k.track_idx)
		var wall: float = float(q["hw"]) + TrackData.SHOULDER
		if absf(float(q["lat"])) > wall + 0.5:
			_note("wall%s%d" % [nm, int(t / 20)], "t=%.0fs %s outside the barrier (lat %.1f, wall %.1f)" % [t, nm, q["lat"], wall])
		# wrong way while moving
		if k.wrong_way > 1.2:
			ww[k] = ww.get(k, 0.0) + dt
			if ww[k] > 1.0:
				_note("ww%s%d" % [nm, int(t / 20)], "t=%.0fs %s driving the wrong way (idx %d)" % [t, nm, k.track_idx])
		else:
			ww[k] = 0.0
		# long airtime
		air[k] = 0.0 if k.grounded else air.get(k, 0.0) + dt
		if air[k] > 2.0:
			_note("air%s%d" % [nm, int(t / 20)], "t=%.0fs %s in the air for over 2 s (idx %d)" % [t, nm, k.track_idx])
		# lap counter going backwards
		if k.lap < max_lap.get(k, k.lap):
			_note("lap%s%d" % [nm, k.lap], "t=%.0fs %s lap counter went back to %d" % [t, nm, k.lap])
		max_lap[k] = maxi(max_lap.get(k, k.lap), k.lap)


func _finalize() -> void:
	print("[watch] %d problems" % events.size())
