extends SceneTree
## Dev tool: launch the game normally (boot -> logo -> title) and save frames at
## wall-clock times. Run under xvfb:
##   $G --path . --fixed-fps 30 -s tools/fe_launch_frames.gd -- --frames=DIR [--times=0.4,0.9,...]

var _dir := ""
var _times: Array = [0.2, 0.7, 1.2, 1.8, 2.4, 3.0, 3.7, 4.5, 5.5, 7.0, 9.0, 12.0]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frames="):
			_dir = a.substr(9)
		elif a.begins_with("--times="):
			_times = []
			for s in a.substr(8).split(","):
				_times.append(float(s))
	DirAccess.make_dir_recursive_absolute(_dir)
	change_scene_to_file("res://scenes/title.tscn")
	_go()


func _go() -> void:
	# time from the first frame the game draws (start-up loading is not counted)
	await process_frame
	# game time (sum of frame deltas): run with --fixed-fps 30 for an even sample
	# however slow the renderer is
	var t := 0.0
	var k := 0
	while k < _times.size():
		await process_frame
		t += root.get_process_delta_time()
		if t >= float(_times[k]):
			await RenderingServer.frame_post_draw
			var p := _dir.path_join("launch_%02d_%04.1fs.png" % [k, t])
			root.get_texture().get_image().save_png(p)
			print("[launch] saved ", p)
			k += 1
	quit(0)
