extends SceneTree
## Dev tool: renders stills of a track from a few cinematic vantage points, in the
## track's own light, for the loading screen and the track-select cards.
## Run with the race autotest so the track is built, at the size you want:
##   xvfb-run -a -s "-screen 0 1600x900x24" $G --path . --resolution 1600x900 \
##     -s tools/fe_track_stills.gd -- --autotest --track=N --stills=DIR [--views=a,b]
## Writes DIR/track_N_<view>.png. Pick one per track and save it (<= 1600 px wide,
## JPG) as assets/ui/tracks/track_N.jpg, then re-import.
## Views: corner (high, outside the tightest bend), start (behind the grid, gantry),
## along (low over the road into a bend), wide (high establishing view).

var _dir := ""
var _views: Array = ["corner", "start", "along", "wide"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stills="):
			_dir = a.substr(9)
		elif a.begins_with("--views="):
			_views = Array(a.substr(8).split(","))
	DirAccess.make_dir_recursive_absolute(_dir)
	_go()


func _find_race() -> Node:
	var cs := current_scene
	if cs and cs.get("builder") != null and cs.get("track") != null:
		return cs
	return null


func _go() -> void:
	var race: Node = null
	for k in 3000:
		await process_frame
		race = _find_race()
		if race and race.get("camera") != null and String(race.get("state")) != "loading":
			break
	if race == null:
		push_error("fe_track_stills: no race scene")
		quit(1)
		return
	var td = race.track
	var ti := int(root.get_node("Game").get("track_index"))
	if race.get("hud"):
		race.hud.visible = false
	var ds: float = td.length / float(td.n)
	var m := func(metres: float) -> int: return int(round(metres / ds))
	var road := func(i: int, lat: float, h: float) -> Vector3:
		var k: int = td.widx(i)
		return td.point_at(k, lat) + Vector3.UP * h
	# the tightest bend away from the start
	var best := 0
	var bc := 0.0
	for i in range(m.call(120.0), td.n - m.call(120.0), 3):
		var c := absf(td.curv[i])
		if c > bc:
			bc = c
			best = i
	var side := -1.0 if td.curv[best] > 0.0 else 1.0
	var mid := Vector3.ZERO
	for i in range(0, td.n, 8):
		mid += td.pts[i]
	mid /= float(ceili(td.n / 8.0))
	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 4000.0
	cam.attributes = CameraAttributesPractical.new()
	race.add_child(cam)
	cam.make_current()
	for v in _views:
		# karts drive off after the countdown; keep them out of the stills
		for kk in race.karts:
			kk.visible = false
		var p: Vector3
		var look: Vector3
		var fov := 50.0
		match v:
			"start":
				p = road.call(m.call(-70.0), td.hw[td.widx(m.call(-70.0))] * 0.4 + 7.0, 13.0)
				look = road.call(m.call(25.0), -2.0, 2.0)
				fov = 46.0
			"along":
				var i0: int = best - m.call(55.0)
				p = road.call(i0, -side * 2.0, 3.2)
				look = road.call(best + m.call(5.0), side * 3.0, 1.0)
				fov = 52.0
			"wide":
				var i0: int = best - m.call(30.0)
				var w: float = td.hw[td.widx(i0)]
				p = road.call(i0, side * (w + 70.0), 48.0)
				look = mid.lerp(road.call(best, 0.0, 0.0), 0.5)
				fov = 50.0
			_:
				var i0: int = best - m.call(40.0)
				var w: float = td.hw[td.widx(i0)]
				p = road.call(i0, side * (w + 24.0), 15.0)
				look = road.call(best + m.call(18.0), 0.0, 0.0)
				fov = 48.0
		cam.fov = fov
		cam.global_position = p
		cam.look_at(look, Vector3.UP)
		for k in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_texture().get_image()
		var out := _dir.path_join("track_%d_%s.png" % [ti, v])
		img.save_png(out)
		print("[stills] saved ", out)
	quit(0)
