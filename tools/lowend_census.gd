extends SceneTree
## Dev tool: load one race and report where the triangles, lights and memory go.
##   xvfb-run -a godot --rendering-method gl_compatibility -s tools/lowend_census.gd -- --track=N [--gfx=0]
## Prints load time, per-group LOD0 triangles (multimesh instances counted), lights,
## and video/texture memory after the first frames of the race.

var _track := 0
var _gfx := 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--track="):
			_track = int(a.substr(8))
		elif a.begins_with("--gfx="):
			_gfx = int(a.substr(6))
	_run.call_deferred()


func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var t := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		if idx != null and idx.size() > 0:
			t += idx.size() / 3
		elif a[Mesh.ARRAY_VERTEX] != null:
			t += a[Mesh.ARRAY_VERTEX].size() / 3
	return t


var _cache := {}
func _mt(m: Mesh) -> int:
	if m == null:
		return 0
	var id := m.get_instance_id()
	if not _cache.has(id):
		_cache[id] = _tris(m)
	return _cache[id]


func _walk(n: Node, key: String, out: Dictionary, lights: Array) -> void:
	if n is Node3D and not (n as Node3D).visible:
		return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var e: Dictionary = out.get(key, {"tris": 0, "nodes": 0, "far": 0})
		e.tris += _mt(mi.mesh)
		e.nodes += 1
		if mi.visibility_range_end > 0.0:
			e.far += 1
		out[key] = e
	elif n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm:
			var e2: Dictionary = out.get(key, {"tris": 0, "nodes": 0, "far": 0})
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			e2.tris += _mt(mm.mesh) * cnt
			e2.nodes += 1
			if (n as GeometryInstance3D).visibility_range_end > 0.0:
				e2.far += 1
			out[key] = e2
	elif n is GPUParticles3D or n is CPUParticles3D:
		var e3: Dictionary = out.get(key, {"tris": 0, "nodes": 0, "far": 0})
		e3.nodes += 1
		out[key] = e3
	if n is Light3D and (n as Light3D).visible:
		lights.append("%s%s" % [n.get_class(), " shadow" if (n as Light3D).shadow_enabled else ""])
	for c in n.get_children():
		_walk(c, key, out, lights)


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
	for i in 20:
		await process_frame
	var out := {}
	var lights := []
	for c in race.get_children():
		var key := String(c.name)
		if String(c.name) == "TrackGeometry":
			for cc in c.get_children():
				var nm := String(cc.name).rstrip("0123456789").trim_prefix("@").get_slice("@", 0)
				_walk(cc, key + "/" + nm, out, lights)
		elif c.get_child_count() > 0 and c.get_child_count() < 40:
			for cc in c.get_children():
				_walk(cc, key + "/" + String(cc.name), out, lights)
		else:
			_walk(c, key, out, lights)
	var keys := out.keys()
	keys.sort_custom(func(a, b): return out[a].tris > out[b].tris)
	var total := 0
	for k in keys:
		total += out[k].tris
	print("[census] track=%d gfx=%d load_ms=%d total_lod0_tris=%d" % [_track, _gfx, load_ms, total])
	for k in keys.slice(0, 40):
		print("[census]   %-60s tris=%8d nodes=%5d ranged=%d" % [k, out[k].tris, out[k].nodes, out[k].far])
	var lc := {}
	for l in lights:
		lc[l] = lc.get(l, 0) + 1
	print("[census] lights ", lc)
	print("[census] frame prims=%d objs=%d draws=%d vmem_mb=%.0f tex_mb=%.0f buf_mb=%.0f static_mb=%.0f" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	quit()
