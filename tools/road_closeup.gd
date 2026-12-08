extends SceneTree
## Dev tool: low close-up of the road surface (asphalt grain, paint line, kerb) near the start.
## Run with the race autotest so the track is built:
##   $G --path . -s tools/road_closeup.gd -- --autotest --track=N --closeup=OUT.png [--view=a|b|c]
## a = low along the road edge toward the first kerbed corner, b = start straight looking ahead,
## c = wide roadside view (barriers, fences, terrain).

var _out := ""
var _view := "a"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--closeup="):
			_out = a.substr(10)
		elif a.begins_with("--view="):
			_view = a.substr(7)
	_go()


func _find_race() -> Node:
	var cs := current_scene
	if cs and cs.get("builder") != null and cs.get("track") != null:
		return cs
	return null


func _go() -> void:
	var race: Node = null
	for k in 2000:
		await process_frame
		race = _find_race()
		if race and race.get("camera") != null and String(race.get("state")) != "loading":
			break
	if race == null:
		push_error("road_closeup: no race scene")
		quit(1)
		return
	var td = race.track
	var i0 := 0
	# first kerbed corner after the grid
	for i in range(20, td.n):
		if absf(td.curv[td.widx(i)]) > 0.0075:
			i0 = i
			break
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hide="):
			for nm in a.substr(7).split(","):
				for n in race.find_children(nm, "", true, false):
					n.visible = false
					print("[closeup] hid ", n.name)
	if race.get("hud"):
		race.hud.visible = false
	for k in race.karts:
		k.visible = false
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.05
	cam.far = 4000.0
	cam.attributes = race.camera.attributes
	race.add_child(cam)
	var ci: int
	var side := -1.0 if td.curv[td.widx(i0 + 6)] > 0.0 else 1.0   # outside of the coming corner has kerbs too; use the inside
	var p: Vector3
	var look: Vector3
	match _view:
		"b":
			ci = td.widx(6)
			p = td.point_at(ci, td.hw[ci] * 0.35) + td.up[ci] * 1.1
			var li: int = td.widx(ci + 40)
			look = td.point_at(li, td.hw[li] * 0.1)
		"d":
			# start straight, looking at the outside of the first bend (barrier foot, verge)
			ci = td.widx(-18)
			p = td.point_at(ci, 0.0) + td.up[ci] * 2.6
			var li: int = td.widx(14)
			look = td.point_at(li, td.hw[li] + 3.0)
		"e":
			# from the grid toward the outside of the first bend, close to the barrier foot
			ci = load("res://scripts/track_builder.gd").grid_index_for(td, 5)
			p = td.point_at(ci, 0.0) + td.up[ci] * 2.2
			var li: int = td.widx(ci + 22)
			look = td.point_at(li, td.hw[li] + 3.5)
		"c":
			ci = td.widx(i0 - 4)
			p = td.point_at(ci, side * td.hw[ci] * 0.2) + td.up[ci] * 2.2
			var li: int = td.widx(ci + 16)
			look = td.point_at(li, side * (td.hw[li] + 6.0)) + Vector3.UP * 1.0
		_:
			ci = td.widx(i0 - 1)
			p = td.point_at(ci, side * (td.hw[ci] - 2.0)) + td.up[ci] * 0.7
			var li: int = td.widx(ci + 12)
			look = td.point_at(li, side * (td.hw[li] - 0.2)) - td.up[li] * 0.9
	cam.global_position = p
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	for k in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.save_png(_out)
	print("[closeup] saved ", _out, " at sample ", ci)
	quit(0)
