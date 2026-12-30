extends SceneTree
## Dev tool: render cost of one course with the simulation frozen.
##   xvfb-run -a godot --rendering-method gl_compatibility --resolution 1280x720 -s tools/lowend_frames.gd -- --track=N [--gfx=1]
## Loads the race, pauses it, then puts the race camera at 8 spots along the racing
## line (chase height, looking down the road) and times 12 rendered frames at each.
## With a software GL driver the frame time is the renderer's own cost, so it is a
## fair before/after comparison on one machine; it is not a laptop frame rate.

var _track := 0
var _gfx := 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--track="):
			_track = int(a.substr(8))
		elif a.begins_with("--gfx="):
			_gfx = int(a.substr(6))
	Engine.max_fps = 0
	_run.call_deferred()


func _run() -> void:
	var g: Node = root.get_node("Game")
	g.graphics = _gfx
	g.track_index = _track
	g.mode = "single"
	var t0 := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/race.tscn")
	var race: Node = null
	while true:
		await process_frame
		var cs := current_scene
		if cs != null and cs.get("karts") != null and cs.get("state") != "loading":
			race = cs
			break
	var load_ms := Time.get_ticks_msec() - t0
	for i in 30:
		await process_frame
	paused = true
	var td = race.get("track")
	var cam: Camera3D = race.get("camera")
	var all := PackedFloat32Array()
	var prims := 0.0
	var draws := 0.0
	var spots := 8
	for s in spots:
		var i: int = int(float(s) / spots * td.n)
		var p: Vector3 = td.point_at(i, 0.0)
		var ahead: Vector3 = td.point_at((i + 6) % td.n, 0.0)
		var behind: Vector3 = td.point_at((i - 4 + td.n) % td.n, 0.0)
		cam.global_position = behind + Vector3.UP * 3.2
		cam.look_at(ahead + Vector3.UP * 1.0, Vector3.UP)
		for w in 4:
			await process_frame
		var ms := PackedFloat32Array()
		for f in 12:
			var a := Time.get_ticks_usec()
			await process_frame
			ms.append((Time.get_ticks_usec() - a) / 1000.0)
			prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		ms.sort()
		all.append(ms[6])
	var tot := 0.0
	var worst := 0.0
	for v in all:
		tot += v
		worst = maxf(worst, v)
	print("[frames] track=%d gfx=%d load_ms=%d median_ms=%.1f worst_spot_ms=%.1f prims=%.0f draws=%.0f spots=%s" % [
		_track, _gfx, load_ms, tot / all.size(), worst, prims / (spots * 12), draws / (spots * 12), str(Array(all).map(func(x): return snappedf(x, 0.1)))])
	quit()
