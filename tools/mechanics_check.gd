extends Node
## Driving and drifting checks on a plain test ring (no scenery, no other karts).
## Steps one kart's physics directly at the game's 120 Hz substep and prints
## PASS/FAIL lines for driving, drifting, mini-turbos, hits, walls and laps.
## The last group puts a jump, a glide and a pool on the ring (the crossings used by
## the Horizons courses) and checks launches, landings, rings and water handling.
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

	_crossings()

	print("mechanics_check: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)


const Sections = preload("res://scripts/tracks/horizons/sections.gd")


## Steps a kart until a condition holds (or the time runs out); returns the time taken.
func _until(k: Kart, secs: float, f: Callable, done: Callable) -> float:
	var t0 := t
	var n := int(round(secs / DT))
	for i in n:
		f.call(k)
		k.step(DT, t)
		t += DT
		if done.call(k):
			break
	return t - t0


func _crossings() -> void:
	# a wider ring (the crossings are sized for real courses): a 30 m jump at 60 m, a
	# 120 m glide at 150 m (the shortest on the courses is 115 m) and a 280 m pool,
	# 6 m deep, at 330 m
	var ctrl := []
	for i in 24:
		var a := TAU * i / 24.0
		ctrl.append(Vector4(cos(a) * 120.0, sin(a) * 120.0, 0.0, RING_HW))
	td = TrackData.new()
	td.build(ctrl)
	var layout := [["jump", 60, 30, 6], ["glide", 150, 120, 12], ["dive", 330, 280, 6]]
	var spans := Sections.new(layout, td.n)
	var launches := [0]
	# 9. a jump launches, flies the gap and lands on the far side, once
	var k := _new_kart(20, 0.0)
	k.spans = spans
	_drive(k, 0.05, _cruise)
	var flying := [false]
	var spent := _until(k, 6.0, func(kk: Kart) -> void:
		_cruise(kk)
		if not kk.fly.is_empty() and not flying[0]:
			launches[0] += 1
		flying[0] = not kk.fly.is_empty(), func(kk: Kart) -> bool: return kk.track_idx > 100 and kk.fly.is_empty())
	_check(launches[0] == 1 and k.fly.is_empty() and k.grounded, "a jump launches once and lands (%d launch, %.2f s to 100 m)" % [launches[0], spent])
	_check(k.track_idx >= 90 and k.track_idx < 130, "the kart lands past the gap (at %d m)" % k.track_idx)
	# 10. the landing bug: a kart nudged back onto the far edge of the jump it just
	# landed on must not be thrown into the same jump again
	var k2 := _new_kart(87, 0.0)
	k2.spans = spans
	k2.fspeed = 20.0
	k2.vel = k2.heading * 20.0
	_drive(k2, DT, _cruise)
	_check(k2.fly.is_empty() and k2.track_idx >= 90, "a kart on the far edge of a jump is put on the landing, not launched (at %d m)" % k2.track_idx)
	var k3 := _new_kart(20, 0.0)
	k3.spans = spans
	_until(k3, 6.0, _cruise, func(kk: Kart) -> bool: return kk._land_guard > 0.0 and kk.fly.is_empty())
	k3.place_at(89, 0.0)               # pushed straight back over the far lip
	k3.fspeed = 18.0
	k3.vel = k3.heading * 18.0
	_drive(k3, 0.2, _cruise)
	_check(k3.fly.is_empty(), "a kart pushed back over the lip it just landed on drives on")
	# 11. a slow kart still clears the gap
	var k4 := _new_kart(57, 0.0)
	k4.spans = spans
	k4.fspeed = 4.0
	k4.vel = k4.heading * 4.0
	_until(k4, 2.0, _cruise, func(kk: Kart) -> bool: return not kk.fly.is_empty())
	_check(not k4.fly.is_empty() and k4.fly_speed >= 28.0 * float(k4.stats["top"]) * 0.9, "a slow kart is carried across at flight speed (%.1f m/s)" % k4.fly_speed)
	# 12. glide: steering reaches the rings; diving after the last ring is faster
	var res := []
	for dive in [false, true]:
		var kg := _new_kart(125, 0.0)
		kg.spans = spans
		_drive(kg, 0.05, _cruise)
		_until(kg, 4.0, _cruise, func(kk: Kart) -> bool: return not kk.fly.is_empty())
		var air := _until(kg, 6.0, func(kk: Kart) -> void:
			var n := Sections.rings(kk.fly)
			var next := -1
			for j in n:
				if (j + 1.0) / (n + 1.0) > kk.fly_t + 0.02:
					next = j
					break
			var tgt := Sections.target(kk.fly, next) if next >= 0 else 0.0
			kk.in_throttle = 1.0
			kk.in_steer = clampf((tgt - kk.fly_lat) * 0.55 - kk.fly_lat_v * 0.09, -1.0, 1.0)
			kk.in_brake = 1.0 if dive and next < 0 else 0.0, func(kk: Kart) -> bool: return kk.fly.is_empty())
		res.append([kg.fly_rings, air])
	_check(int(res[0][0]) == 3, "a glide steered at the rings collects all 3 (%d)" % int(res[0][0]))
	_check(float(res[1][1]) < float(res[0][1]), "diving after the last ring lands sooner (%.2f s against %.2f s)" % [float(res[1][1]), float(res[0][1])])
	var kn := _new_kart(125, 0.0)
	kn.spans = spans
	_until(kn, 4.0, _cruise, func(kk: Kart) -> bool: return not kk.fly.is_empty())
	_until(kn, 6.0, func(kk: Kart) -> void:
		kk.in_throttle = 1.0
		kk.in_steer = 0.0
		kk.in_brake = 0.0, func(kk: Kart) -> bool: return kk.fly.is_empty())
	_check(kn.fly_rings < 3, "a glide flown straight misses rings (%d of 3)" % kn.fly_rings)
	# 13. water: under the surface the kart is slower and slides more
	var kw := _new_kart(290, 0.0)
	kw.spans = spans
	_drive(kw, 1.0, _cruise)
	var dry_top := kw.top_speed()
	_until(kw, 4.0, _cruise, func(kk: Kart) -> bool: return kk.track_idx >= 470)
	_check(kw.immersion > 0.9, "the kart is under water in the middle of the pool (immersion %.2f)" % kw.immersion)
	var wet_top := kw.top_speed()
	_check(wet_top < dry_top * 0.95, "top speed under water %.1f m/s against %.1f m/s dry" % [wet_top, dry_top])
	_until(kw, 10.0, _cruise, func(kk: Kart) -> bool: return kk.track_idx >= 630)
	_check(kw.immersion == 0.0 and kw.fly.is_empty(), "the kart drives out of the pool dry")
	# 14. ring boosts are fair: however fast a kart arrives (an item boost on the lip
	# included) and however many rings it takes, it lands within the same narrow band
	# and gets the same boost for the same rings
	var top := 28.0                  # Juke: medium weight, top speed share 1.0
	var by_rings := {}
	var hottest := 0.0
	for entry in ["cruise", "boosted"]:
		for rings in [true, false]:
			for dive in [false, true]:
				var r := _glide_run(spans, entry == "boosted", rings, dive)
				print("      glide %-7s rings=%d dive=%-5s  lands %.1f m/s, %.0f m in the 3 s after" % [entry, r[0], str(dive), r[1], r[2]])
				hottest = maxf(hottest, float(r[1]))
				var key: int = r[0]
				if not by_rings.has(key):
					by_rings[key] = []
				by_rings[key].append(float(r[2]))
	_check(hottest <= top * 1.3, "no glide lands faster than 1.3x top speed (fastest %.1f m/s, top %.1f)" % [hottest, top])
	for key in by_rings:
		var a: Array = by_rings[key]
		_check(a.max() - a.min() <= 8.0, "with %d rings every glide carries the same distance after landing (%.0f to %.0f m)" % [key, a.min(), a.max()])
	var cannon := []
	for entry in [false, true]:
		cannon.append(_cannon_run(entry))
	_check(absf(float(cannon[0]) - float(cannon[1])) <= 8.0, "a cannon fires the same with or without an item boost (%.0f m against %.0f m in the 3 s after landing)" % [float(cannon[0]), float(cannon[1])])


## One glide flown from 30 m before the lip: [rings, landing speed, metres driven in the
## 3 s after touching down].
func _glide_run(spans: Sections, boosted: bool, steer_rings: bool, dive: bool) -> Array:
	var kg := _new_kart(120, 0.0)
	kg.spans = spans
	_drive(kg, 1.5, _cruise)
	if boosted:
		kg.add_boost(2.0, 1)
	_until(kg, 4.0, _cruise, func(kk: Kart) -> bool: return not kk.fly.is_empty())
	_until(kg, 8.0, func(kk: Kart) -> void:
		var n := Sections.rings(kk.fly)
		var next := -1
		for j in n:
			if (j + 1.0) / (n + 1.0) > kk.fly_t + 0.02:
				next = j
				break
		var tgt := Sections.target(kk.fly, next) if next >= 0 and steer_rings else (0.0 if steer_rings else -Sections.target(kk.fly, maxi(next, 0)))
		kk.in_throttle = 1.0
		kk.in_steer = clampf((tgt - kk.fly_lat) * 0.55 - kk.fly_lat_v * 0.09, -1.0, 1.0)
		kk.in_brake = 1.0 if dive and next < 0 else 0.0, func(kk: Kart) -> bool: return kk.fly.is_empty())
	var land := kg.fspeed
	var at := kg.track_idx
	_drive(kg, 3.0, _cruise)
	var out := [kg.fly_rings, land, float(kg.track_idx - at)]
	kg.queue_free()
	return out


func _cannon_run(boosted: bool) -> float:
	var ctrl := []
	for i in 24:
		var a := TAU * i / 24.0
		ctrl.append(Vector4(cos(a) * 120.0, sin(a) * 120.0, 0.0, RING_HW))
	var keep := td
	td = TrackData.new()
	td.build(ctrl)
	var spans := Sections.new([["cannon", 60, 140, 14]], td.n)
	var k := _new_kart(20, 0.0)
	k.spans = spans
	_drive(k, 1.0, _cruise)
	if boosted:
		k.add_boost(2.0, 1)
	_until(k, 4.0, _cruise, func(kk: Kart) -> bool: return not kk.fly.is_empty())
	_until(k, 8.0, _cruise, func(kk: Kart) -> bool: return kk.fly.is_empty())
	var at := k.track_idx
	_drive(k, 3.0, _cruise)
	var d := float(k.track_idx - at)
	k.queue_free()
	td = keep
	return d
