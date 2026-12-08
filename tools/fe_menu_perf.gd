extends SceneTree
## Dev tool: front-end performance. Opens the title (no boot), samples a few seconds
## on the title, main menu and racer select, then starts a race and reports what is
## left of the menu. Prints one line per screen:
##   [fe-perf] title fps=.. frame_ms=.. process_ms=.. dc_canvas=.. dc_scene=.. prims=.. nodes=..
## Run (one Godot at a time):
##   xvfb-run -a -s "-screen 0 1280x720x24" $G --path . --resolution 1280x720 -s tools/fe_menu_perf.gd -- --title-shot [--secs=6]

var _secs := 6.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="):
			_secs = float(a.substr(7))
	change_scene_to_file("res://scenes/title.tscn")
	_go()


func _sample(label: String, secs: float) -> void:
	var vp := root
	var n := 0
	var acc := {"frame_ms": 0.0, "process_ms": 0.0, "dc_canvas": 0.0, "dc_scene": 0.0, "prims": 0.0}
	var t0 := Time.get_ticks_usec()
	var last := t0
	while (Time.get_ticks_usec() - t0) / 1e6 < secs or n < 8:
		await process_frame
		var now := Time.get_ticks_usec()
		acc["frame_ms"] += (now - last) / 1000.0
		last = now
		acc["process_ms"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		acc["dc_canvas"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		acc["dc_scene"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		acc["prims"] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		n += 1
	var fm: float = acc["frame_ms"] / n
	print("[fe-perf] %s fps=%.1f frame_ms=%.1f process_ms=%.2f dc_canvas=%.1f dc_scene=%.1f prims=%d nodes=%d" % [label,
		1000.0 / fm, fm, acc["process_ms"] / n, acc["dc_canvas"] / n, acc["dc_scene"] / n, int(acc["prims"] / n),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])


func _wait(secs: float) -> void:
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < secs:
		await process_frame


func _go() -> void:
	await _wait(4.0)
	await _sample("title", _secs)
	var menu = current_scene
	menu.call("_goto", "main")
	await _wait(2.5)
	await _sample("main", _secs)
	var g = root.get_node("Game")
	g.mode = "single"
	menu.call("_goto", "racer")
	await _wait(3.0)
	await _sample("racer", _secs)
	# a 1-frame dip: is the screen idle when nothing moves? (process cost only)
	g.autotest = true   # no transition card: change the scene directly
	g.start_race()
	await _wait(3.0)
	var stages := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd.get_script() != null and str(nd.get_script().resource_path).ends_with("menu_stage.gd"):
			stages += 1
		stack.append_array(nd.get_children())
	print("[fe-perf] race_loaded scene=%s menu_stages_left=%d orphan_nodes=%d nodes=%d" % [current_scene.name if current_scene else "none",
		stages, int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	quit(0)
