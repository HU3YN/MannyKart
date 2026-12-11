extends Node
## Driving and drifting checks on a plain test ring (no scenery, no other karts).
## Steps one kart's physics directly at the game's 120 Hz substep and prints
## PASS/FAIL lines for driving, drifting, mini-turbos, hits, walls and laps.
## Run: godot --headless --path . res://tools/mechanics_check.tscn

const DT := 1.0 / 120.0
const RING_R := 45.0
const RING_HW := 10.0

var td: TrackData
var fails := 0
var t := 0.0
var laps_seen: Array = []


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ring() -> TrackData:
	var ctrl := []
	for i in 24:
		var a := TAU * i / 24.0
		ctrl.append(Vector4(cos(a) * RING_R, sin(a) * RING_R, 0.0, RING_HW))
	var d := TrackData.new()
	d.build(ctrl)
	return d


func _new_kart(at := 0, lat := 0.0) -> Kart:
	var k := Kart.new()
	k.setup(td, Game.CHARACTERS[0], 0, false, 28.0)
	add_child(k)
	k.place_at(at, lat)
	k.frozen = false
	k.lap_completed.connect(func(_k, lap_done, lt): laps_seen.append([lap_done, lt]))
	return k


## Steering toward the racing line a little way ahead (the same idea as the AI).
func _steer_to(k: Kart, lat_target: float, gain := 2.6) -> float:
	var ti := td.widx(k.track_idx + 10)
	var to := td.point_at(ti, lat_target) - k.position
	to -= k.ground_up * to.dot(k.ground_up)
	var ang := k.heading.signed_angle_to(to.normalized(), k.ground_up)
	return clampf(-ang * gain, -1.0, 1.0)


func _drive(k: Kart, secs: float, f: Callable) -> void:
	var n := int(round(secs / DT))
	for i in n:
		f.call(k)
		k.step(DT, t)
		t += DT


func _cruise(k: Kart) -> void:
	k.in_throttle = 1.0
	k.in_brake = 0.0
	k.in_drift = false
	k.in_steer = _steer_to(k, 0.0)


func _run() -> void:
	td = _ring()
	Game.laps = 3
	# the ring turns one way all the way round; drifts go to the inside
	var inside := signf(td.curv[0])   # +1 = bends left
	var drift_steer := -inside        # steer input that points into the bend
	print("ring: %d m, curvature %+.4f (%s)" % [int(td.length), td.curv[0], "left" if inside > 0 else "right"])

	# 1. accelerate to top speed and stay on the road
	var k := _new_kart()
	_drive(k, 8.0, _cruise)
	_check(k.fspeed > k.top_speed() * 0.9, "accelerates to near top speed (%.1f of %.1f m/s)" % [k.fspeed, k.top_speed()])
	_check(absf(k.lat) < RING_HW, "follows the road (lat %.1f m)" % k.lat)

	# 2. drift: hop, charge all three tiers, release for the biggest mini-turbo
	var tiers_seen := {}
	var start := func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = drift_steer
	_drive(k, 0.4, start)
	_check(k.drifting, "drift starts after the hop (drifting=%s, dir %+.0f)" % [k.drifting, k.drift_dir])
	var hold := func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = true
		kk.in_steer = clampf(_steer_to(kk, 0.0, 3.0), -1.0, 1.0)
		tiers_seen[kk.drift_tier] = true
	_drive(k, 3.2, hold)
	_check(k.drifting and k.drift_tier == 3, "drift reaches tier 3 (tier %d, drifting %s)" % [k.drift_tier, k.drifting])
	_check(absf(k.lat) < RING_HW + TrackData.SHOULDER, "stays inside the walls while drifting (lat %.1f)" % k.lat)
	var release := func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = false
		kk.in_steer = _steer_to(kk, 0.0)
	_drive(k, DT, release)
	_check(not k.drifting and k.boost_time > 1.5, "release gives the tier-3 boost (boost %.2f s)" % k.boost_time)
	_drive(k, 2.0, _cruise)

	# 3. a hit mid-drift cancels the drift with no boost, and releasing after gives none
	_drive(k, 0.4, start)
	_drive(k, 1.2, hold)
	var tier_before := k.drift_tier
	k.hit(1.0)
	_check(not k.drifting and k.boost_time == 0.0 and k.spin_time > 0.0, "hit mid-drift (tier %d) spins out and cancels the drift" % tier_before)
	_drive(k, 0.5, hold)          # still holding drift while spinning
	_drive(k, DT, release)
	_check(k.boost_time == 0.0, "no mini-turbo after a hit (boost %.2f)" % k.boost_time)
	_drive(k, 1.0, hold)          # drift still held after the spin: needs a fresh press
	_check(not k.drifting, "no drift without a fresh press after a spin")
	_drive(k, 4.0, _cruise)

	# 4. wall hits: steer hard into the outer and inner walls at speed
	var wall_lat := RING_HW + TrackData.SHOULDER
	for side in [1.0, -1.0]:
		var max_lat := [0.0]   # an array, so the lambda can update it
		var into := func(kk: Kart) -> void:
			kk.in_throttle = 1.0
			kk.in_drift = false
			kk.in_steer = side
			max_lat[0] = maxf(max_lat[0], absf(kk.position.distance_to(td.query(kk.position, kk.track_idx)["c"])))
		_drive(k, 2.5, into)
		_check(max_lat[0] <= wall_lat + 0.05, "wall holds the kart (max |lat| %.2f, wall %.2f)" % [max_lat[0], wall_lat])
		_drive(k, 5.0, _cruise)
		_check(k.fspeed > 20.0 and absf(k.lat) < RING_HW, "drives away from the wall (%.1f m/s, lat %.1f)" % [k.fspeed, k.lat])

	# 5. laps: a fresh kart drives 3 laps and finishes once
	laps_seen.clear()
	var k2 := _new_kart(td.n - 3, 0.0)
	var fin := [0]
	k2.finished_race.connect(func(_k): fin[0] += 1)
	var t_start := t
	k2.lap_start_time = t
	while not k2.finished and t - t_start < 200.0:
		_drive(k2, 0.5, _cruise)
	_check(k2.finished and fin[0] == 1, "finishes after %d laps (lap counter %d, finish signals %d)" % [Game.laps, k2.lap, fin[0]])
	_check(laps_seen.size() == Game.laps, "one lap signal per lap (%d signals)" % laps_seen.size())

	# 6. reversing back over the line and driving over it again is not a new lap
	laps_seen.clear()
	var k3 := _new_kart(td.n - 3, 0.0)
	k3.lap_start_time = t
	while k3.lap < 2 and t < 1000.0:
		_drive(k3, 0.25, _cruise)   # start line, then all of lap 1
	_drive(k3, 0.3, _cruise)
	var signals_after_lap1 := laps_seen.size()
	var back := func(kk: Kart) -> void:
		kk.in_throttle = 0.0
		kk.in_brake = 1.0
		kk.in_drift = false
		kk.in_steer = 0.0
	var t_back := t
	while k3.lap >= 2 and t - t_back < 12.0:
		_drive(k3, 0.1, back)       # stop, then reverse back over the line
	_drive(k3, 0.5, back)
	var lap_after_back := k3.lap
	_drive(k3, 6.0, _cruise)        # forward over the line again
	_check(signals_after_lap1 == 1, "lap 1 counted (%d signal)" % signals_after_lap1)
	_check(laps_seen.size() == 1 and k3.lap_times.size() == 1, "re-crossing after reversing does not count a lap (signals %d, lap times %d, lap went %d -> %d)" % [laps_seen.size(), k3.lap_times.size(), lap_after_back, k3.lap])

	# 7. wrong-way warning builds up in real seconds (HUD shows it above 1.2)
	var k4 := _new_kart(200, 0.0)
	k4.heading = -k4.heading
	var ww := [-1.0]
	var wrong := func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_drift = false
		kk.in_steer = 0.0
		if ww[0] < 0.0 and kk.wrong_way > 1.2:
			ww[0] = t
	var t_ww := t
	_drive(k4, 3.0, wrong)
	var took: float = ww[0] - t_ww
	_check(took > 1.0, "wrong-way warning appears after %.2f s of driving backwards (want about 1.5 s)" % took)

	# 8. a mini-turbo or boost pad during a mega boost keeps the mega's speed
	var k5 := _new_kart(100, 0.0)
	_drive(k5, 6.0, _cruise)
	k5.add_boost(2.6, 1)               # mega
	var mega_top := k5.top_speed()
	_drive(k5, 0.5, _cruise)
	k5.add_boost(1.1, 0)               # boost pad / mini-turbo on top
	_drive(k5, DT, _cruise)
	_check(is_equal_approx(k5.top_speed(), mega_top), "pad during a mega boost keeps mega speed (%.1f, mega %.1f)" % [k5.top_speed(), mega_top])
	_drive(k5, 2.2, _cruise)           # mega over
	_check(k5.boost_time <= 0.0 and k5.top_speed() < mega_top, "mega ends on time (boost %.2f, top %.1f)" % [k5.boost_time, k5.top_speed()])
	k5.add_boost(1.6, 0)
	_drive(k5, 0.3, _cruise)
	k5.add_boost(1.3, 1)               # jelly during a mini-turbo upgrades it
	_check(is_equal_approx(k5.top_speed(), mega_top), "jelly during a mini-turbo upgrades the boost")
	k5.hit(1.0)
	_check(k5.boost_time == 0.0 and k5.boost_kind == 0, "a hit ends every boost")

	print("mechanics_check: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)
