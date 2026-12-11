extends Node
## Handling checks: drifting through gentle sweepers, drift charge in the air
## and off the road, sliding along walls, and back-to-back hits.
## Steps one kart's physics directly at the game's 120 Hz substep.
## Run: godot --headless --path . res://tools/handling_check.tscn

const DT := 1.0 / 120.0
const HW := 10.0

var td: TrackData
var fails := 0
var t := 0.0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ring(r: float) -> TrackData:
	var ctrl := []
	var n := maxi(24, int(r / 3.0))
	for i in n:
		var a := TAU * i / float(n)
		ctrl.append(Vector4(cos(a) * r, sin(a) * r, 0.0, HW))
	var d := TrackData.new()
	d.build(ctrl)
	return d


func _new_kart(at := 0, lat := 0.0) -> Kart:
	var k := Kart.new()
	k.setup(td, Game.CHARACTERS[0], 0, false, 28.0)
	add_child(k)
	k.place_at(at, lat)
	k.frozen = false
	return k


func _steer_to(k: Kart, lat_target: float, gain := 2.6) -> float:
	var ti := td.widx(k.track_idx + 10)
	var to := td.point_at(ti, lat_target) - k.position
	to -= k.ground_up * to.dot(k.ground_up)
	var ang := k.heading.signed_angle_to(to.normalized(), k.ground_up)
	return clampf(-ang * gain, -1.0, 1.0)


func _drive(k: Kart, secs: float, f: Callable) -> void:
	for i in int(round(secs / DT)):
		f.call(k)
		k.step(DT, t)
		t += DT


func _cruise(k: Kart) -> void:
	k.in_throttle = 1.0
	k.in_brake = 0.0
	k.in_drift = false
	k.in_steer = _steer_to(k, 0.0)


## Drift round a ring of radius r, steering as well as the drift allows.
## Returns [still drifting, tier, worst |lat|, seconds off the road].
func _drift_ring(r: float, secs: float, lat_target := 0.0, entry := 1.0) -> Array:
	td = _ring(r)
	var k := _new_kart()
	_drive(k, 8.0, _cruise)
	var into := -signf(td.curv[0])
	_drive(k, 0.4, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = into * entry)
	var worst := [0.0, 0.0]
	_drive(k, secs, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = _steer_to(kk, lat_target, 3.0)
		worst[0] = maxf(worst[0], absf(kk.lat - lat_target))
		if absf(kk.lat) > HW + TrackData.CURB:
			worst[1] += DT)
	var out := [k.drifting, k.drift_tier, worst[0], worst[1], k]
	return out


func _run() -> void:
	# 1. drift through bends from tight to very gentle without leaving the road
	# (on a gentle bend a player only nudges the stick to start the drift)
	for r in [45.0, 90.0, 160.0, 260.0]:
		var res := _drift_ring(r, 3.0, 0.0, 1.0 if r < 100.0 else 0.35)
		_check(res[0] and res[3] == 0.0,
			"drift holds a %d m bend (drifting %s, tier %d, worst %.1f m from the line, %.2f s off road)" % [int(r), res[0], res[1], res[2], res[3]])
		res[4].queue_free()

	# 2. no drift charge in the air
	var res2 := _drift_ring(90.0, 0.5)
	var k: Kart = res2[4]
	var c0 := k.drift_charge
	k.position += k.ground_up * 3.0
	k.grounded = false
	var air := [0.0]
	_drive(k, 1.0, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = 0.0
		if not kk.grounded:
			air[0] += DT)
	var air_charge := 0.0
	# count only what was added while airborne: re-run the same drop and stop at touchdown
	k.queue_free()
	res2 = _drift_ring(90.0, 0.5)
	k = res2[4]
	c0 = k.drift_charge
	k.position += k.ground_up * 3.0
	k.grounded = false
	var n := 0
	while not k.grounded and n < 240:
		k.in_throttle = 1.0
		k.in_drift = true
		k.in_steer = 0.0
		k.step(DT, t)
		t += DT
		n += 1
	air_charge = k.drift_charge - c0
	_check(k.drifting and air_charge < 0.02, "drift charge stops in the air (%.2f s airborne, +%.2f charge)" % [n * DT, air_charge])
	k.queue_free()

	# 3. drift charge is slower off the road than on it
	var on := _drift_ring(90.0, 1.0, 0.0)
	var kon: Kart = on[4]
	var c_on := kon.drift_charge
	_drive(kon, 1.0, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = _steer_to(kk, 0.0, 3.0))
	var rate_on := kon.drift_charge - c_on
	kon.queue_free()
	var off_lat := signf(td.curv[0]) * (HW + 3.0)   # the outer grass
	var off := _drift_ring(90.0, 1.0)
	var koff: Kart = off[4]
	koff.position = td.point_at(koff.track_idx, off_lat)
	_drive(koff, 0.2, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = _steer_to(kk, off_lat, 3.0))
	var c_off := koff.drift_charge
	var grass := [0]
	_drive(koff, 1.0, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = _steer_to(kk, off_lat, 3.0)
		if kk.offroad:
			grass[0] += 1)
	var rate_off := koff.drift_charge - c_off
	_check(grass[0] > 100 and koff.drifting and rate_off < rate_on * 0.7,
		"drift charges slower on the grass (%.2f per s vs %.2f on the road, %d/120 steps on grass)" % [rate_off, rate_on, grass[0]])
	koff.queue_free()

	# 4. walls: drive into a wall at an angle, then steer back to the middle
	#    after a short reaction time, like a player would
	td = _ring(260.0)
	var wall := HW + TrackData.SHOULDER - Kart.RADIUS * 0.75
	for side in [signf(td.curv[0]), -signf(td.curv[0])]:
		for deg in [25.0, 60.0, 85.0]:
			var kw := _new_kart(0, side * (wall - 4.0))
			_drive(kw, 6.0, func(kk: Kart) -> void:
				kk.in_throttle = 1.0
				kk.in_drift = false
				kk.in_steer = _steer_to(kk, side * (wall - 4.0)))
			kw.heading = kw.heading.rotated(kw.ground_up, -side * deg_to_rad(deg))
			var touch := [0.0, 0.0]
			_drive(kw, 2.5, func(kk: Kart) -> void:
				kk.in_throttle = 1.0
				kk.in_drift = false
				touch[1] += DT
				kk.in_steer = 0.0 if touch[1] < 0.45 else _steer_to(kk, 0.0)
				var q := td.query(kk.position, kk.track_idx)
				if absf(float(q["lat"])) > wall - 0.15:
					touch[0] += DT)
			var along := kw.vel.dot(td.fwd[kw.track_idx])
			_check(touch[0] < 0.6 and along > 15.0,
				"%s wall at %d degrees: %.2f s against it, %.1f m/s along the road 2.5 s later" % ["outer" if side == signf(td.curv[0]) else "inner", int(deg), touch[0], along])
			kw.queue_free()

	# 5. no second spin-out straight after a hit
	td = _ring(160.0)
	var kh := _new_kart()
	_drive(kh, 6.0, _cruise)
	kh.hit(1.0)
	_drive(kh, 0.5, _cruise)
	var spin_left := kh.spin_time
	kh.hit(1.0)
	_check(kh.spin_time <= spin_left + 0.001, "a second hit 0.5 s later does not restart the spin (spin %.2f s left, was %.2f)" % [kh.spin_time, spin_left])
	_drive(kh, 1.0, _cruise)
	kh.hit(1.0)
	_check(kh.spin_time <= 0.0, "still safe just after the spin ends (spin %.2f)" % kh.spin_time)
	_drive(kh, 2.0, _cruise)
	kh.hit(1.0)
	_check(kh.spin_time > 0.5, "a hit 3.5 s later spins the kart again (spin %.2f)" % kh.spin_time)

	print("handling_check: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)
