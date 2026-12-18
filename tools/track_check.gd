extends Node
## Checks that a track is sound and drivable, for track pull requests (layout, scenery,
## road look). Track changes move the drive_replay_check hashes on purpose, so this is
## the check that replaces "hashes must match" for track work.
##
## For each track it checks:
##  - the definition (Tracks.get_track): name, theme, control points, half widths,
##    item rows and boost pads in range and on the road
##  - the racing line (TrackData): length, tightest bend, steepest slope, and that the
##    road (with its run-off) never overlaps another part of itself, unless one part
##    passes at least 6 m above the other, and that the starting grid is on a near-straight
##  - the built track (TrackBuilder): builds with no errors, start lights, item spots
##    and boost pads exist, and prints nodes and triangles
##  - a race: 8 AI karts drive --laps laps at the game's 120 Hz step. Every kart must
##    finish inside the time limit, never fall off or leave the barriers, and never sit
##    stuck. Prints lap times so main and a branch can be compared.
##
## On courses with crossings (jumps, cannons, glides, dives) the race also checks that
## every launch lands, that no kart re-launches off the crossing it just landed on, and
## prints how many rings were flown through and how long karts spent under water.
##
## Run: godot --headless --path . res://tools/track_check.tscn -- [--tracks=0,1,2,3] [--laps=2] [--no-build]
## Ends with "track_check: N failure(s)" and exits 1 when anything failed.

const DT := 1.0 / 120.0

# Limits the karts, AI and items are tuned for.
const HW_MIN := 7.0           # road half width, metres
const HW_MAX := 12.0
const LEN_MIN := 700.0        # lap length, metres
const LEN_MAX := 2600.0
const RADIUS_MIN := 14.0      # tightest bend radius on the racing line, metres
const GRADE_MAX := 0.16       # steepest slope over 10 m (16 %)
const BRIDGE_CLEAR := 6.0     # height gap that lets one part of the road cross another
const MIN_APART := 100        # samples (metres along the lap) before two parts of the road count as separate
const GRID_RADIUS_MIN := 30.0 # tightest bend radius allowed along the starting grid, metres
const LAP_SECS_MAX := 150.0   # time limit per lap for the slowest AI kart
const STUCK_SECS := 4.0       # a kart slower than 2 m/s for this long counts as stuck

const Sections = preload("res://scripts/tracks/horizons/sections.gd")
const HorizonsBuilder = preload("res://scripts/tracks/horizons/builder.gd")

var fails := 0
var warns := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _info(what: String) -> void:
	print("INFO  " + what)


func _run() -> void:
	var tracks: Array = range(Game.TRACK_NAMES.size())
	var laps := 2
	var build := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tracks="):
			tracks = []
			for p in a.substr(9).split(","):
				tracks.append(int(p))
		elif a.begins_with("--laps="):
			laps = maxi(1, int(a.substr(7)))
		elif a == "--no-build":
			build = false
	for ti in tracks:
		if ti == Game.FREE_DRIVE_TRACK:
			_info("track %d is Starway Free Drive, which has no race: tools/starway_modes_check covers it" % ti)
			continue
		print("== track %d" % ti)
		var def: Dictionary = Game.track_def(ti)
		var td := TrackData.new()
		td.build(def["control"])
		var spans: RefCounted = null
		if def.has("crossings"):
			spans = Sections.new(def["crossings"], td.n)
		_check_definition(ti, def, td)
		_check_line(ti, td)
		if build:
			_check_build(ti, def, td)
		_check_race(ti, td, laps, spans)
	print("track_check: %d failure(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _check_definition(ti: int, def: Dictionary, td: TrackData) -> void:
	var nm := String(def.get("name", ""))
	_check(nm != "", "track %d has a name (%s)" % [ti, nm])
	_check(ti < Game.TRACK_NAMES.size() and Game.TRACK_NAMES[ti] == nm,
		"track %d name matches Game.TRACK_NAMES (%s)" % [ti, Game.TRACK_NAMES[ti] if ti < Game.TRACK_NAMES.size() else "-"])
	_check(def.has("theme") and def["theme"] is Dictionary and not (def["theme"] as Dictionary).is_empty(), "track %d has a theme" % ti)
	var ctrl: Array = def.get("control", [])
	_check(ctrl.size() >= 8, "track %d has at least 8 control points (%d)" % [ti, ctrl.size()])
	var bad_w := 0
	for c in ctrl:
		var v: Vector4 = c
		if v.w < HW_MIN or v.w > HW_MAX:
			bad_w += 1
	_check(bad_w == 0, "track %d half widths within %.0f-%.0f m (%d outside)" % [ti, HW_MIN, HW_MAX, bad_w])
	var rows: Array = def.get("item_rows", [])
	# Starway is a 2.4 km tour of three districts and Astra spaced seven rows along it
	var max_rows := 7 if def.get("starway", false) else 5
	var rows_ok := rows.size() >= 2 and rows.size() <= max_rows
	for f in rows:
		rows_ok = rows_ok and float(f) > 0.0 and float(f) < 1.0
	_check(rows_ok, "track %d has 2-%d item rows inside the lap (%s)" % [ti, max_rows, str(rows)])
	var pads: Array = def.get("boost_pads", [])
	var pads_ok := true
	for bp in pads:
		var i := td.widx(int(float(bp[0]) * td.n))
		if float(bp[0]) <= 0.0 or float(bp[0]) >= 1.0 or absf(float(bp[1])) + 1.7 > td.hw[i]:
			pads_ok = false
	_check(pads_ok, "track %d boost pads inside the lap and fully on the road (%d pads)" % [ti, pads.size()])


func _check_line(ti: int, td: TrackData) -> void:
	_check(td.length >= LEN_MIN and td.length <= LEN_MAX, "track %d lap length %.0f m (%.0f-%.0f)" % [ti, td.length, LEN_MIN, LEN_MAX])
	var cmax := 0.0
	var grade := 0.0
	for i in td.n:
		cmax = maxf(cmax, absf(td.curv[i]))
		var a := td.pts[i]
		var b := td.pts[td.widx(i + 10)]
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		if run > 1.0:
			grade = maxf(grade, absf(b.y - a.y) / run)
	var radius := 1.0 / maxf(cmax, 1e-6)
	_check(radius >= RADIUS_MIN, "track %d tightest bend radius %.1f m (min %.0f)" % [ti, radius, RADIUS_MIN])
	_check(grade <= GRADE_MAX, "track %d steepest slope %.1f %% (max %.0f %%)" % [ti, grade * 100.0, GRADE_MAX * 100.0])
	# self-overlap: two samples far apart along the lap must not share ground
	var worst := INF
	var worst_at := Vector2i(-1, -1)
	var stride := 2
	var i := 0
	while i < td.n:
		var pi := td.pts[i]
		var j := i + MIN_APART
		while j < td.n:
			var along := mini(j - i, td.n - (j - i))
			if along >= MIN_APART:
				var pj := td.pts[j]
				var need := td.hw[i] + td.hw[j] + TrackData.SHOULDER * 2.0
				var flat := Vector2(pi.x - pj.x, pi.z - pj.z).length()
				if absf(pi.y - pj.y) < BRIDGE_CLEAR:
					var gap := flat - need
					if gap < worst:
						worst = gap
						worst_at = Vector2i(i, j)
			j += stride
		i += stride
	_check(worst >= 0.0, "track %d road never overlaps itself (closest %.1f m of clearance, samples %d and %d)" % [ti, worst, worst_at.x, worst_at.y])
	# the starting grid sits on a fairly straight piece of road
	var gmax := 0.0
	for k in range(TrackBuilder.grid_index_for(td, 7) - td.n - 3, 6):
		gmax = maxf(gmax, absf(td.curv[td.widx(k)]))
	_check(gmax < 1.0 / GRID_RADIUS_MIN, "track %d starting grid on a fairly straight piece (tightest radius there %.0f m, min %.0f)" % [ti, 1.0 / maxf(gmax, 1e-6), GRID_RADIUS_MIN])


func _check_build(ti: int, def: Dictionary, td: TrackData) -> void:
	var host := Node3D.new()
	add_child(host)
	var t0 := Time.get_ticks_msec()
	var b: TrackBuilder = Game.track_builder(def)
	b.build(host, td, def)
	var st: Array = b._stats(host)
	_check(b.start_lights.size() == 5, "track %d built with 5 start lights" % ti)
	_check(b.item_spots.size() == (def.get("item_rows", []) as Array).size() * 5, "track %d item spots built (%d)" % [ti, b.item_spots.size()])
	_check(b.boost_pads.size() == (def.get("boost_pads", []) as Array).size(), "track %d boost pads built (%d)" % [ti, b.boost_pads.size()])
	_info("track %d built in %d ms: %d nodes, %d drawables, ~%.2fM triangles" % [ti, Time.get_ticks_msec() - t0, st[0], st[1], st[2] / 1e6])
	host.queue_free()


func _check_race(ti: int, td: TrackData, laps: int, spans: RefCounted = null) -> void:
	var old_laps := Game.laps
	Game.laps = laps
	seed(9000 + ti)
	var karts: Array[Kart] = []
	for slot in 8:
		var k := Kart.new()
		k.setup(td, Game.CHARACTERS[slot % Game.CHARACTERS.size()], slot, false, 28.0)
		k.name = "TrackKart_%d" % slot
		add_child(k)
		k.set_process(false)
		k.place_at(TrackBuilder.grid_index_for(td, slot), TrackBuilder.grid_lat_for(td, slot))
		k.controller = AIDriver.new(slot * 17 + 3, 0.82 + slot * 0.02)
		k.frozen = false
		k.spans = spans
		karts.append(k)
	# crossings: launches and landings per kind, re-launches off a just-landed crossing
	var launches := {}
	var lands := {}
	var relaunch := 0
	var rings := 0
	var wet_secs := 0.0
	var was_flying: Array[bool] = []
	var land_at: Array[float] = []
	var land_span: Array[int] = []
	var fly_kind: Array[String] = []
	for k in karts:
		fly_kind.append("")
		was_flying.append(false)
		land_at.append(-10.0)
		land_span.append(-1)
	var stuck := []
	var stuck_max := []
	var off := []
	var walls := []
	for k in karts:
		stuck.append(0.0)
		stuck_max.append(0.0)
		off.append(0)
		walls.append(0)
	var limit := LAP_SECS_MAX * laps
	var t := 0.0
	var n := int(limit / DT)
	for step_i in n:
		var all_done := true
		for k in karts:
			if not k.finished:
				(k.controller as AIDriver).update(k, DT, null)
		for idx in karts.size():
			var k := karts[idx]
			if k.finished:
				continue
			all_done = false
			var rings_before: int = k.fly_rings
			k.step(DT, t)
			var flying := not k.fly.is_empty()
			if flying and not was_flying[idx]:
				var kind: String = k.fly[0]
				launches[kind] = int(launches.get(kind, 0)) + 1
				fly_kind[idx] = kind
				if int(k.fly[1]) == land_span[idx] and t - land_at[idx] < 1.5:
					relaunch += 1
			elif was_flying[idx] and not flying:
				var kind2: String = fly_kind[idx]
				lands[kind2] = int(lands.get(kind2, 0)) + 1
				land_at[idx] = t
				land_span[idx] = k._land_span
			if flying and k.fly_rings > rings_before:
				rings += k.fly_rings - rings_before
			was_flying[idx] = flying
			if k.immersion > 0.5:
				wet_secs += DT
			if flying:
				continue
			# stuck, fallen or outside the barriers
			if t > 4.0:
				stuck[idx] = stuck[idx] + DT if absf(k.fspeed) < 2.0 else 0.0
				stuck_max[idx] = maxf(stuck_max[idx], stuck[idx])
			var q := td.query(k.position, k.track_idx)
			var c: Vector3 = q["c"]
			if absf(float(q["lat"])) > float(q["hw"]) + TrackData.SHOULDER + 1.5 or k.position.y < c.y - 4.0:
				off[idx] += 1
			if k._bump_kick != 0.0:
				walls[idx] += 1
				k._bump_kick = 0.0
		t += DT
		if all_done:
			break
	var finished := 0
	var slowest := 0.0
	var best := INF
	var all_laps: Array[float] = []
	for idx in karts.size():
		var k := karts[idx]
		if k.finished:
			finished += 1
			slowest = maxf(slowest, k.finish_time)
		for lt in k.lap_times:
			best = minf(best, lt)
			all_laps.append(lt)
	_check(finished == karts.size(), "track %d all 8 AI karts finish %d laps inside %.0f s (%d finished, slowest %.1f s)" % [ti, laps, limit, finished, slowest])
	var worst_stuck := 0.0
	var off_total := 0
	for idx in karts.size():
		worst_stuck = maxf(worst_stuck, stuck_max[idx])
		off_total += off[idx]
	_check(worst_stuck < STUCK_SECS, "track %d no kart stuck (longest slow spell %.1f s, limit %.0f)" % [ti, worst_stuck, STUCK_SECS])
	_check(off_total == 0, "track %d no kart fell off or left the barriers (%d frames)" % [ti, off_total])
	var avg := 0.0
	for lt in all_laps:
		avg += lt
	avg /= maxf(all_laps.size(), 1)
	var wall_sum := 0
	for w in walls:
		wall_sum += w
	if spans != null:
		var l_total := 0
		var d_total := 0
		for kk in launches:
			l_total += int(launches[kk])
		for kk in lands:
			d_total += int(lands[kk])
		_check(l_total == d_total, "track %d every launch lands (%d launches %s, %d landings)" % [ti, l_total, str(launches), d_total])
		_check(relaunch == 0, "track %d no kart launches again off the crossing it just landed on (%d)" % [ti, relaunch])
		_info("track %d crossings: rings flown through %d, kart-seconds under water %.1f" % [ti, rings, wet_secs])
	_info("track %d %.0f m, AI lap times: best %.2f s, average %.2f s, slowest finish %.2f s, wall hits %d" % [
		ti, td.length, best, avg, slowest, wall_sum])
	for k in karts:
		k.queue_free()
	Game.laps = old_laps
