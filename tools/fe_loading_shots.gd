extends SceneTree
## Dev tool: show the race loading card for each listed track over the menus and save it.
##   $G --path . -s tools/fe_loading_shots.gd -- --loading-shots=DIR [--tracks=0,1,2,3] [--title-shot]

var _dir := ""
var _tracks: Array = [0, 1, 2, 3]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loading-shots="):
			_dir = a.substr(16)
		elif a.begins_with("--tracks="):
			_tracks = []
			for s in a.substr(9).split(","):
				_tracks.append(int(s))
	DirAccess.make_dir_recursive_absolute(_dir)
	change_scene_to_file("res://scenes/title.tscn")
	_go()


func _wait(secs: float) -> void:
	# game time as well as wall time (a slow renderer caps each frame's step)
	var t0 := Time.get_ticks_msec()
	var gt := 0.0
	var f := 0
	while f < 4 or gt < secs or Time.get_ticks_msec() - t0 < secs * 1000.0:
		await process_frame
		gt += root.get_process_delta_time()
		f += 1


func _go() -> void:
	await _wait(9.0)   # past the ident and logo
	var game: Node = root.get_node("Game")
	for ti in _tracks:
		game.set("track_index", ti)
		game.set("mode", "single")
		game.call("preview_card", true)
		await _wait(1.6)
		await RenderingServer.frame_post_draw
		var p := _dir.path_join("loading_t%d.png" % ti)
		root.get_texture().get_image().save_png(p)
		print("[loading] saved ", p)
		game.call("preview_card", false)
		await _wait(0.3)
	quit(0)
