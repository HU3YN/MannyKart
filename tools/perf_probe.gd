extends SceneTree
## Dev tool: drives the real game through launch, title flyover, each menu screen,
## the race loading cover, the race intro/countdown/start and mid-race, and prints
## per-scene frame stats (avg / p95 / max frame ms), script time (TIME_PROCESS),
## render CPU time, render counts, pipeline compilations and node counts.
## Run under xvfb for render numbers (or --headless for CPU-only numbers):
##   xvfb-run -a -s "-screen 0 1280x720x24" $G --path . --resolution 960x540 -s tools/perf_probe.gd -- [--track=N] [--race-only | --title-only]
##       [--title-secs=20] [--menu-secs=4] [--race-secs=15] [--log-pipes]
## Headless (no renderer) it runs uncapped, so avg_ms is the game's own CPU time per frame.
## Columns: rcpu_ms = render CPU time (culling + command recording); pipes = pipeline compilations in the
## phase, split canvas/mesh/surface/draw/specialization (draw-time ones are the stutters).
## Note: TIME_PROCESS (proc_ms) is Godot's per-second max and includes drawing, so read it as a rough guide only.
## Works on older copies of the project too (same title/race/Game API).

var _phase := ""
var _rows: Array = []
var _cur: Dictionary = {}
var _last_us := 0
var _track := 0
var _race_only := false
var _title_only := false
var _title_secs := 20.0
var _race_secs := 15.0
var _menu_secs := 4.0
var _vp_rid: RID
var _log_pipes := false
var _last_pipe := 0
const PIPE := ["PIPELINE_COMPILATIONS_CANVAS", "PIPELINE_COMPILATIONS_MESH", "PIPELINE_COMPILATIONS_SURFACE",
	"PIPELINE_COMPILATIONS_DRAW", "PIPELINE_COMPILATIONS_SPECIALIZATION"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--track="):
			_track = int(a.substr(8))
		elif a == "--race-only":
			_race_only = true
		elif a == "--title-only":
			_title_only = true
		elif a.begins_with("--title-secs="):
			_title_secs = float(a.substr(13))
		elif a.begins_with("--race-secs="):
			_race_secs = float(a.substr(12))
		elif a == "--log-pipes":
			_log_pipes = true
		elif a.begins_with("--menu-secs="):
			_menu_secs = float(a.substr(12))
	if DisplayServer.get_name() == "headless":
		# no renderer: run uncapped so frame time = the game's own CPU time per frame
		Engine.max_fps = 0
		OS.low_processor_usage_mode = false
		OS.low_processor_usage_mode_sleep_usec = 0
	_vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	_run.call_deferred()


func _pipe_total() -> int:
	var n := 0
	for p in PIPE:
		if p in Performance:
			n += int(Performance.get_monitor(Performance.get(p)))
	return n


func _pipe_split() -> PackedInt32Array:
	var out := PackedInt32Array()
	for p in PIPE:
		out.append(int(Performance.get_monitor(Performance.get(p))) if p in Performance else 0)
	return out


func _begin(phase: String) -> void:
	_end()
	_phase = phase
	_cur = {"name": phase, "ms": PackedFloat32Array(), "proc": 0.0, "phys": 0.0, "rcpu": 0.0, "obj": 0.0, "prim": 0.0,
		"dc": 0.0, "pipe0": _pipe_total(), "split0": _pipe_split(), "n": 0, "spikes": 0}
	print("[probe] -> ", phase)


func _end() -> void:
	if _cur.is_empty():
		return
	_cur["pipe"] = _pipe_total() - int(_cur["pipe0"])
	var sp := _pipe_split()
	var s0: PackedInt32Array = _cur["split0"]
	var parts := []
	for i in sp.size():
		parts.append(str(sp[i] - s0[i]))
	_cur["split"] = "/".join(parts)
	_cur["nodes"] = node_count_now()
	_cur["orphans"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_cur["procnodes"] = _count_processing(root)
	_rows.append(_cur)
	_cur = {}


func node_count_now() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _count_processing(n: Node) -> int:
	var c := 1 if (n.is_processing() and n.can_process()) else 0
	for ch in n.get_children():
		c += _count_processing(ch)
	return c


## One frame: wait for it and record its stats into the current phase.
func _frame() -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	if _cur.is_empty() or _cur["n"] == 0 and ms > 5000.0:
		if not _cur.is_empty():
			_cur["n"] = 1
		return
	_cur["ms"].append(ms)
	var tot := _pipe_total()
	if _log_pipes and tot != _last_pipe:
		var rt = current_scene.get("race_time") if current_scene != null else null
		print("[probe]   compile +%d (%s) at %s t=%s frame %.0f ms" % [tot - _last_pipe, str(_pipe_split()), _phase, str(rt), ms])
	_last_pipe = tot
	var cs := current_scene
	if cs != null and cs.get("_slow_t") != null:
		cs.set("_slow_t", -1000.0)   # keep the race's frame guard quiet (software GPU)
	_cur["n"] += 1
	_cur["proc"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_cur["phys"] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_cur["rcpu"] += RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid) + RenderingServer.get_frame_setup_time_cpu()
	_cur["obj"] += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	_cur["prim"] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_cur["dc"] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)


func _wait(secs: float) -> void:
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < secs:
		await _frame()


func _scene() -> Node:
	return current_scene


func _run() -> void:
	var g: Node = root.get_node("Game")
	g.track_index = clampi(_track, 0, 3)
	_last_us = Time.get_ticks_usec()
	if _race_only:
		g.mode = "single"
		_begin("race_load")
		change_scene_to_file("res://scenes/race.tscn")
		await _race_phases()
		_report()
		return
	_begin("boot")
	change_scene_to_file("res://scenes/title.tscn")
	await _frame()
	while _scene() == null or _scene().get("stage") == null:
		await _frame()
	var title := _scene()
	while title.get("_booting") or title.get("screen") == "":
		await _frame()
	_begin("title")
	await _wait(_title_secs)
	if _title_only:
		_report()
		return
	for s in ["main", "options", "class", "racer", "kart", "track"]:
		_begin(s)
		title.call("_goto", s, 1, false)
		await _wait(_menu_secs)
	_begin("to_race")
	g.mode = "single"
	g.track_index = clampi(_track, 0, 3)
	g.start_race()
	await _race_phases()
	_report()


func _race_phases() -> void:
	var race: Node = null
	while true:
		await _frame()
		var cs := _scene()
		if cs != null and cs.get("karts") != null:
			race = cs
			if race.get("state") != "loading":
				break
	var g: Node = root.get_node("Game")
	while g.call("is_transitioning"):
		await _frame()
	# drive the player's kart like the autotest does
	var p = race.get("player")
	if p:
		p.controller = load("res://scripts/ai_driver.gd").new(999, 1.0)
	_begin("race_intro")
	while race.get("state") == "intro":
		await _frame()
	_begin("race_countdown")
	while race.get("state") == "countdown":
		await _frame()
	_begin("race_start")
	while race.get("race_time") < 3.0:
		await _frame()
	_begin("race_mid")
	while race.get("race_time") < 3.0 + _race_secs:
		await _frame()
	_end()
	# what is alive under the race
	var leftovers := []
	_find_leftovers(root, leftovers)
	print("[probe] race tree: nodes=%d  top=%s  leftovers=%s" % [node_count_now(), _top_names(), str(leftovers)])
	print("[probe] buses=%d effects=%s" % [AudioServer.bus_count, _bus_fx()])


func _top_names() -> String:
	var out := []
	for c in root.get_children():
		out.append("%s(%d)" % [c.name, _count(c)])
	return ", ".join(out)


func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count(ch)
	return c


func _find_leftovers(n: Node, out: Array) -> void:
	var s: Script = n.get_script()
	if s:
		var gn := s.get_global_name()
		if gn in ["MenuStage", "LaunchOverlay", "Wordmark"] or str(s.resource_path).ends_with("title.gd"):
			out.append("%s:%s" % [gn, n.get_path()])
	if n is SubViewport:
		out.append("SubViewport:%s" % n.get_path())
	for ch in n.get_children():
		_find_leftovers(ch, out)


func _bus_fx() -> String:
	var out := []
	for i in AudioServer.bus_count:
		var fx := []
		for k in AudioServer.get_bus_effect_count(i):
			fx.append(AudioServer.get_bus_effect(i, k).get_class().replace("AudioEffect", ""))
		out.append("%s[%s]" % [AudioServer.get_bus_name(i), ",".join(fx)])
	return " ".join(out)


func _report() -> void:
	_end()
	print("[probe] %-15s %6s %8s %8s %8s %8s %8s %8s %7s %9s %6s %6s %6s %5s %s" % ["phase", "frames", "avg_ms", "p95_ms", "max_ms",
		"proc_ms", "phys_ms", "rcpu_ms", "objs", "prims", "draws", "pipeC", "nodes", "procN", "pipes canvas/mesh/surf/draw/spec"])
	for r in _rows:
		var a: PackedFloat32Array = r["ms"]
		var n := a.size()
		if n == 0:
			continue
		var s := a.duplicate()
		s.sort()
		var tot := 0.0
		for v in a:
			tot += v
		print("[probe] %-15s %6d %8.1f %8.1f %8.1f %8.2f %8.2f %8.2f %7.0f %9.0f %6.0f %6d %6d %5d %s" % [r["name"], n, tot / n,
			s[int(n * 0.95)], s[n - 1], r["proc"] / n, r["phys"] / n, r["rcpu"] / n, r["obj"] / n, r["prim"] / n,
			r["dc"] / n, r["pipe"], r["nodes"], r["procnodes"], r["split"]])
	quit(0)
