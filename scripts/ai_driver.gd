class_name AIDriver
extends RefCounted
## Rival driver: follows its own racing line, brakes for corners, drifts the long
## bends for mini-turbos, and uses items with simple tactics.

var lane := 0.0          # preferred lateral offset as a fraction of half width
var skill := 1.0         # 0..1, scales cornering confidence and reaction
var item_hold := 0.0
var stuck_time := 0.0
var reverse_time := 0.0
var lane_timer := 0.0
var rng := RandomNumberGenerator.new()
var want_drift := false
var _aim_err := 0.0       # how far off this driver lines up a ring (lower skill, wider)

const Sections = preload("res://scripts/tracks/horizons/sections.gd")


func _init(seed_val: int, skill_val: float) -> void:
	rng.seed = seed_val
	skill = skill_val
	lane = rng.randf_range(-0.45, 0.45)


func update(k: Kart, dt: float, race) -> void:
	if not k.fly.is_empty():
		_fly(k, dt, race)
		return
	var td := k.track
	lane_timer -= dt
	if lane_timer <= 0.0:
		lane_timer = rng.randf_range(3.0, 7.0)
		lane = clampf(lane + rng.randf_range(-0.25, 0.25), -0.5, 0.5)
	var speed := maxf(k.fspeed, 0.0)
	var look := clampf(7.0 + speed * 0.5, 7.0, 24.0)
	var ti := td.widx(k.track_idx + int(look))
	# racing line: move toward the inside of upcoming bends
	var c_ahead := td.avg_curv(k.track_idx, int(look), int(look) + 24)
	var hw := td.hw[ti]
	var inside := -signf(c_ahead) * clampf(absf(c_ahead) * 28.0, 0.0, 0.62)
	var target_lat := (lane * (1.0 - absf(inside)) + inside) * hw
	# dodge goo puddles ahead
	if race:
		for g in race.goos:
			if not is_instance_valid(g):
				continue
			var gi: int = g.track_idx
			var ahead := td.widx(gi - k.track_idx)
			if ahead > 2 and ahead < 30 and absf(g.lat - target_lat) < 2.5:
				target_lat += 3.0 if g.lat < target_lat else -3.0
	target_lat = clampf(target_lat, -hw * 0.85, hw * 0.85)
	var target := td.point_at(ti, target_lat)
	var to := target - k.position
	to -= k.ground_up * to.dot(k.ground_up)
	var ang := k.heading.signed_angle_to(to.normalized(), k.ground_up)
	var steer := clampf(-ang * 2.6, -1.0, 1.0)

	# corner speed
	var cmax := td.max_curv_ahead(k.track_idx + 4, int(10 + speed * 0.9))
	var grip := lerpf(26.0, 34.0, skill)
	var safe := sqrt(grip / maxf(cmax, 0.001))
	var throttle := 1.0
	var brake := 0.0
	if not k.drifting and k.boost_time <= 0.0:
		if speed > safe * 1.15:
			throttle = 0.0
			brake = 0.6
		elif speed > safe:
			throttle = 0.25

	# drift through sustained bends for a mini-turbo
	var sustained := td.avg_curv(k.track_idx, 4, 30)
	if not k.drifting:
		want_drift = absf(sustained) > 0.017 and speed > 14.0 and skill > 0.5
	else:
		if absf(td.avg_curv(k.track_idx, 0, 14)) < 0.007 or k.drift_tier >= 3:
			want_drift = false
	if k.drifting:
		# steering during a drift: + tightens, - widens
		var need := clampf(-ang * 3.0, -1.0, 1.0) * k.drift_dir
		steer = clampf(need, -1.0, 1.0) * k.drift_dir
	var drift := want_drift
	if want_drift and not k.drifting and not k.hop_pending:
		# press direction for the hop
		steer = -signf(sustained) * 0.8
		# a hop that didn't become a drift leaves the button held, and a held button
		# never hops again: let go for one step so the next press starts a new hop
		if k.in_drift and k.grounded:
			drift = false

	# stuck recovery
	if speed < 2.0 and not k.frozen and k.spin_time <= 0.0:
		stuck_time += dt
	else:
		stuck_time = 0.0
	if stuck_time > 1.5:
		reverse_time = 1.0
		stuck_time = 0.0
	if reverse_time > 0.0:
		reverse_time -= dt
		throttle = 0.0
		brake = 1.0
		steer = -steer
		drift = false

	k.in_throttle = throttle
	k.in_brake = brake
	k.in_steer = steer
	k.in_drift = drift
	k.in_item = false
	_items(k, dt, race)


## In the air: line up the next ring, then (on a glide) dive for speed once the
## last ring is behind.
func _fly(k: Kart, dt: float, race) -> void:
	var s: Array = k.fly
	var n := Sections.rings(s)
	var target := 0.0
	var next := -1
	for j in n:
		if (j + 1.0) / (n + 1.0) > k.fly_t + 0.02:
			next = j
			break
	if next >= 0:
		target = Sections.target(s, next) + _aim_err
	else:
		target = clampf(k.fly_lat, -2.0, 2.0)
	if k.fly_t < 0.02:
		_aim_err = rng.randf_range(-1.0, 1.0) * lerpf(3.2, 0.4, skill)
	var steer := clampf((target - k.fly_lat) * 0.55 - k.fly_lat_v * 0.09, -1.0, 1.0)
	var dive := 0.0
	if s[0] == "glide" and next < 0 and skill > 0.6 and k.fly_t < 0.8:
		dive = 1.0
	k.in_throttle = 1.0
	k.in_brake = dive
	k.in_steer = steer
	k.in_drift = false
	k.in_item = false
	stuck_time = 0.0
	reverse_time = 0.0
	_items(k, dt, race)


func _items(k: Kart, dt: float, race) -> void:
	if k.item == "":
		item_hold = 0.0
		return
	item_hold += dt
	var use := false
	match k.item:
		"rocket":
			if race and race.kart_ahead(k, 90.0) != null and item_hold > 1.0:
				use = true
			elif item_hold > 7.0:
				use = true
		"goo":
			if race and race.kart_behind(k, 20.0) != null and item_hold > 0.6:
				use = true
			elif item_hold > 8.0:
				use = true
		"pulse":
			if race and item_hold > .45:
				for other in race.karts:
					if race.pulse_target(k, other):
						use = true
						break
			use = use or item_hold > 8.
		"magnet":
			if race and item_hold > .3:
				for p in race.projectiles:
					if race.magnet_target(k, p):
						use = true
						break
			use = use or item_hold > 6.
		"jelly", "mega", "twin":
			if k.boost_hi_time < .1 and item_hold > 0.8 and absf(k.track.avg_curv(k.track_idx, 0, 30)) < 0.01:
				use = true
		"shield":
			if item_hold > 1.5 or (race and race.rocket_targeting(k)):
				use = true
	if use:
		k.in_item = true
		item_hold = 0.0
