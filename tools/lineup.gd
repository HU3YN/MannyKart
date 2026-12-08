extends Node3D
## Dev tool: renders all racers for visual review, then quits.
## Usage: godot --path . res://tools/lineup.tscn -- --out=/some/dir [--only=front,rear,race,close,seated,poses]

var out_dir := "user://lineup"
var only: PackedStringArray = []
var focus := -1
var chassis := ""
var chase_steer := 0.0
var karts: Array[KartModel] = []
var camera: Camera3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--focus="):
			focus = int(a.substr(8))
		elif a.begins_with("--chassis="):
			chassis = a.substr(10)
		elif a.begins_with("--steer="):
			chase_steer = float(a.substr(8))
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var env := Game.make_environment(sky_mat)
	env.fog_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	Game.apply_graphics(env, sun)
	sun.directional_shadow_max_distance = 60.0
	var ground := U.mesh_node(U.box(Vector3(200, 0.2, 200)), U.mat(Color(0.42, 0.45, 0.5), 0.8), Vector3(0, -0.1, 0))
	add_child(ground)
	for i in 30:
		add_child(U.mesh_node(U.box(Vector3(0.25, 0.01, 2.0)), U.mat(Color(0.95, 0.95, 0.95), 0.6), Vector3(-30 + i * 2.0, 0.005, 14)))
	camera = Camera3D.new()
	add_child(camera)
	camera.make_current()
	var t0 := Time.get_ticks_usec()
	for i in Game.CHARACTERS.size():
		var km := KartModel.new()
		add_child(km)
		var cd: Dictionary = Game.CHARACTERS[i].duplicate()
		if chassis != "":
			cd["chassis"] = chassis
		km.build(cd)
		km.animate(0.016, 0.0, 0.0)
		karts.append(km)
	var dt_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("[lineup] built %d karts in %.1f ms" % [karts.size(), dt_ms])
	for i in karts.size():
		var km := karts[i]
		var counts := _count(km)
		var bb := _bounds(km, km)
		var mats := {}
		_mats(km, mats)
		var dc := _count(km.driver)
		print("[lineup] %-6s racer tris=%d surfaces=%d  kart tris=%d surfaces=%d" % [Game.CHARACTERS[i]["name"], dc[4], dc[2], counts[4] - dc[4], counts[2] - dc[2]])
		print("[lineup] %-6s nodes=%d meshes=%d surfaces=%d verts=%d tris=%d mats=%d  size x=%.2f z=%.2f top=%.2f head_y=%.2f" % [Game.CHARACTERS[i]["name"], counts[0], counts[1], counts[2], counts[3], counts[4], mats.size(), bb.size.x, bb.size.z, bb.end.y, km.head.global_position.y - km.global_position.y])
	if only.has("detail"):
		for i in karts.size():
			_detail(karts[i], karts[i], Game.CHARACTERS[i]["name"])
	if only.has("none"):
		get_tree().quit()
		return
	await _shots()
	get_tree().quit()


func _count(n: Node) -> Array:
	var nodes := 1
	var meshes := 0
	var surf := 0
	var verts := 0
	var tris := 0
	if n is MeshInstance3D and n.mesh:
		meshes += 1
		surf += (n.mesh as Mesh).get_surface_count()
		for s in (n.mesh as Mesh).get_surface_count():
			var arr: Array = (n.mesh as Mesh).surface_get_arrays(s)
			verts += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if arr[Mesh.ARRAY_INDEX] != null:
				tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	for ch in n.get_children():
		var c := _count(ch)
		nodes += c[0]
		meshes += c[1]
		surf += c[2]
		verts += c[3]
		tris += c[4]
	return [nodes, meshes, surf, verts, tris]


func _detail(root: Node, n: Node, nm: String) -> void:
	if n is MeshInstance3D and n.mesh:
		var c := _count(n)
		print("[detail] %s %s verts=%d" % [nm, root.get_path_to(n), c[3]])
	for ch in n.get_children():
		_detail(root, ch, nm)


func _mats(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D and n.mesh:
		for s in (n.mesh as Mesh).get_surface_count():
			out[(n.mesh as Mesh).surface_get_material(s)] = true
	elif n is Label3D:
		out[n] = true
	for ch in n.get_children():
		_mats(ch, out)


func _bounds(root: Node3D, n: Node) -> AABB:
	var out := AABB()
	var first := true
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		out = (root.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		first = false
	for ch in n.get_children():
		var c := _bounds(root, ch)
		if c.size == Vector3.ZERO:
			continue
		out = c if first else out.merge(c)
		first = false
	return out


func _want(nm: String) -> bool:
	return only.is_empty() or only.has(nm)


func _save(nm: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(nm + ".png")
	img.save_png(path)
	print("[lineup] saved ", path)


func _row(yaw: float, spacing := 2.15) -> void:
	var n := karts.size()
	for i in n:
		karts[i].position = Vector3((i - (n - 1) / 2.0) * spacing, 0, 0)
		karts[i].rotation = Vector3(0, yaw, 0)
		karts[i].visible = true


func _shots() -> void:
	if _want("macro"):
		await _macro(focus if focus >= 0 else 1)
		if only.size() == 1:
			return
	if focus >= 0:
		for i in karts.size():
			karts[i].visible = i == focus
		var km := karts[focus]
		km.position = Vector3.ZERO
		var views := [[PI - 0.6, Vector3(0, 1.9, 4.6), "f34"], [0.6, Vector3(0, 2.2, 4.6), "r34"], [PI, Vector3(0, 1.5, 3.2), "face"], [PI * 0.5, Vector3(0, 1.3, 4.6), "side"]]
		for v: Array in views:
			km.rotation = Vector3(0, v[0], 0)
			camera.fov = 35
			camera.position = v[1]
			camera.look_at(Vector3(0, 1.0 if v[2] != "face" else 1.45, 0))
			await _save("focus_%d_%s" % [focus, v[2]])
		return
	if _want("front"):
		_row(PI - 0.55)
		camera.fov = 30
		camera.position = Vector3(0, 4.6, 17.0)
		camera.look_at(Vector3(0, 0.8, 0))
		await _save("lineup_front")
	if _want("rear"):
		_row(0.55)
		camera.fov = 30
		camera.position = Vector3(0, 4.6, 17.0)
		camera.look_at(Vector3(0, 0.8, 0))
		await _save("lineup_rear")
	if _want("behind"):
		# chase-camera angle (5 behind, 2.8 up) seen with a long lens so every
		# kart in the row gets nearly the same view the player has in a race
		_row(0.0, 2.3)
		for i in karts.size():
			karts[i].animate(0.1, 0.0, 0.0)
		var dir := Vector3(0, 2.8, 5.0).normalized()
		camera.fov = 14.5
		camera.position = Vector3(0, 0.9, 0) + dir * 46.0
		camera.look_at(Vector3(0, 0.9, 0))
		await _save("lineup_behind")
	if _want("chase"):
		# each racer alone from the race chase camera (5 behind, 2.8 up),
		# cropped and tiled 4 x 2 into one picture
		var tiles: Array[Image] = []
		for i in karts.size():
			for k in karts.size():
				karts[k].visible = k == i
			karts[i].position = Vector3.ZERO
			karts[i].rotation = Vector3.ZERO
			for f in 20:
				karts[i].animate(0.05, 18.0, chase_steer if chase_steer != 0.0 else (0.6 if i % 2 == 0 else -0.6))
			camera.fov = 60
			camera.position = Vector3(0, 2.8, 5.0)
			camera.look_at(Vector3(0, 1.0, -1.5))
			for f in 6:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var w := img.get_width()
			var h := img.get_height()
			var cw := int(h * 0.7)
			var ch := int(h * 0.72)
			var tile := img.get_region(Rect2i(w / 2 - cw / 2, int(h * 0.26), cw, ch))
			tiles.append(tile)
		var tw := tiles[0].get_width()
		var th := tiles[0].get_height()
		var grid := Image.create(tw * 4, th * 2, false, tiles[0].get_format())
		for i in tiles.size():
			grid.blit_rect(tiles[i], Rect2i(0, 0, tw, th), Vector2i((i % 4) * tw, (i / 4) * th))
		var cg := "chase_grid.png" if chase_steer == 0.0 else "chase_grid_turn.png"
		grid.save_png(out_dir.path_join(cg))
		print("[lineup] saved ", out_dir.path_join(cg))
		for k in karts.size():
			karts[k].visible = true
	if _want("close"):
		# two close-up rows of four, front three-quarter
		for half in 2:
			for i in karts.size():
				var j := i - half * 4
				karts[i].visible = j >= 0 and j < 4
				karts[i].position = Vector3((j - 1.5) * 2.35, 0, 0)
				karts[i].rotation = Vector3(0, PI - 0.6, 0)
			camera.fov = 30
			camera.position = Vector3(0, 2.6, 8.6)
			camera.look_at(Vector3(0, 0.95, 0))
			await _save("close_front_%d" % half)
		for half in 2:
			for i in karts.size():
				var j := i - half * 4
				karts[i].visible = j >= 0 and j < 4
				karts[i].position = Vector3((j - 1.5) * 2.35, 0, 0)
				karts[i].rotation = Vector3(0, 0.6, 0)
			camera.fov = 30
			camera.position = Vector3(0, 3.0, 8.6)
			camera.look_at(Vector3(0, 0.95, 0))
			await _save("close_rear_%d" % half)
	if _want("seated"):
		# each racer alone, seated, 3/4 front with the face filling the frame; tiled 4 x 2
		var tiles: Array[Image] = []
		for i in karts.size():
			for k in karts.size():
				karts[k].visible = k == i
			var km := karts[i]
			km.position = Vector3.ZERO
			km.rotation = Vector3(0, PI - 0.6, 0)
			km.animate(0.016, 0.0, 0.0)
			var hp := km.head.global_position
			var sw := km.steering_wheel.global_position
			var tgt := hp.lerp(sw, 0.2) + Vector3(0, 0.1, 0)
			camera.fov = 30
			camera.position = tgt + Vector3(-0.65, 0.38, 2.9)
			camera.look_at(tgt)
			for f in 6:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var w := img.get_width()
			var h := img.get_height()
			var cw := int(h * 0.8)
			tiles.append(img.get_region(Rect2i(w / 2 - cw / 2, int(h * 0.05), cw, int(h * 0.9))))
		var tw := tiles[0].get_width()
		var th := tiles[0].get_height()
		var grid := Image.create(tw * 4, th * 2, false, tiles[0].get_format())
		for i in tiles.size():
			grid.blit_rect(tiles[i], Rect2i(0, 0, tw, th), Vector2i((i % 4) * tw, (i / 4) * th))
		grid.save_png(out_dir.path_join("seated_grid.png"))
		print("[lineup] saved ", out_dir.path_join("seated_grid.png"))
		for k in karts.size():
			karts[k].visible = true
	if _want("poses"):
		# animation states per racer (rows: CHARACTERS 0, 1, 5, 6; columns:
		# rest, hard turn, drift, happy, dizzy, look-back), front three-quarter
		var rows := [0, 1, 5, 6]
		var states := ["rest", "turn", "drift", "happy", "dizzy", "back"]
		var tiles: Array[Image] = []
		for i: int in rows:
			for k in karts.size():
				karts[k].visible = k == i
			var km := karts[i]
			km.position = Vector3.ZERO
			km.rotation = Vector3(0, PI - 0.6, 0)
			for stt: String in states:
				km.set("_look", 0.0)
				km.set("_drift", 0.0)
				km.set("_drift_side", 0.0)
				km.set("_joy", 0.0)
				km.set("_dizzy", 0.0)
				var spd := 0.0
				var steer := 0.0
				var settle := 40
				match stt:
					"turn":
						spd = 18.0
						steer = 1.0
					"drift":
						spd = 18.0
						steer = 0.4
				for f in settle:
					if stt == "drift":
						km.set("_drift", 1.0)
						km.set("_drift_side", 1.0)
					if stt == "back":
						km.set("_look", 1.0)
					km.animate(0.033, spd, steer)
				if stt == "happy":
					km.react("happy", 1.0)
					for f in 13:
						km.animate(0.033, 0.0, 0.0)
				elif stt == "dizzy":
					km.react("dizzy", 1.6)
					for f in 9:
						km.animate(0.033, 0.0, 0.0)
				var hp := km.head.global_position
				var tgt := hp + Vector3(0, -0.25, 0)
				camera.fov = 30
				camera.position = Vector3(0, 0, 0) + Vector3(-1.3, 2.0, 4.2)
				camera.look_at(Vector3(0, 1.05, 0))
				for f in 4:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				var w := img.get_width()
				var h := img.get_height()
				var cw := int(h * 0.62)
				tiles.append(img.get_region(Rect2i(w / 2 - cw / 2, int(h * 0.12), cw, int(h * 0.62))))
		var tw := tiles[0].get_width()
		var th := tiles[0].get_height()
		var cols := states.size()
		var grid := Image.create(tw * cols, th * rows.size(), false, tiles[0].get_format())
		for i in tiles.size():
			grid.blit_rect(tiles[i], Rect2i(0, 0, tw, th), Vector2i((i % cols) * tw, (i / cols) * th))
		grid.resize(grid.get_width() / 2, grid.get_height() / 2, Image.INTERPOLATE_BILINEAR)
		grid.save_png(out_dir.path_join("poses_grid.png"))
		print("[lineup] saved ", out_dir.path_join("poses_grid.png"))
		for k in karts.size():
			karts[k].visible = true
	if _want("race"):
		# starting-grid view from the race camera (6.2 behind, 2.3 up, fov 72)
		var n := karts.size()
		for i in n:
			karts[i].visible = true
			var row := i / 2
			var col := i % 2
			karts[i].rotation = Vector3.ZERO
			karts[i].position = Vector3((col - 0.5) * 3.2, 0, -row * 4.6 - (2.3 if col == 1 else 0.0))
		var player := karts[0]
		var fwd := Vector3(0, 0, -1)
		camera.fov = 72
		camera.position = player.position - fwd * 6.2 + Vector3.UP * 2.3
		camera.look_at(player.position + fwd * 4.0 + Vector3.UP * 1.0)
		await _save("race_cam_grid")
	if _want("faces"):
		for i in karts.size():
			for k in karts.size():
				karts[k].visible = k == i
			karts[i].position = Vector3.ZERO
			karts[i].rotation = Vector3(0, PI - 0.35, 0)
			camera.fov = 40
			camera.position = Vector3(0, 1.75, 3.6)
			camera.look_at(Vector3(0, 1.15, 0))
			await _save("face_%d" % i)
	if _want("racesingle"):
		var n := karts.size()
		for i in n:
			for k in n:
				karts[k].visible = k == i
			karts[i].position = Vector3.ZERO
			karts[i].rotation = Vector3(0, 0, 0.0)
			karts[i].animate(0.1, 0.0, 0.5)
			camera.position = Vector3(0, 2.3, 6.2)
			camera.look_at(Vector3(0, 1.0, -4.0))
			await _save("race_cam_%d" % i)


## Material close-ups of one racer (--only=macro [--focus=N], default CHARACTERS[1]):
## macro_tyre (rear wheel, sidewall and contact face), macro_paint (body panel
## with the sun highlight) and macro_racer (seated head and torso).
func _macro(i: int) -> void:
	var nm: String = Game.CHARACTERS[i]["name"].to_lower()
	for k in karts.size():
		karts[k].visible = k == i
	var km := karts[i]
	km.position = Vector3.ZERO
	km.rotation = Vector3.ZERO
	for f in 3:
		km.animate(0.016, 0.0, 0.0)
	camera.fov = 30
	# tyre: rear-left wheel from low behind-left, ground contact in view
	var wp := km.wheel_rl.global_position
	camera.position = wp + Vector3(-1.05, 0.32, 0.95)
	camera.look_at(wp + Vector3(0.05, -0.06, 0.0))
	await _save("macro_tyre_" + nm)
	# paint: front-left three-quarter, raised, framing the nose and side pod
	km.rotation = Vector3(0, -0.5, 0)
	for f in 2:
		km.animate(0.016, 0.0, 0.0)
	camera.position = Vector3(-1.55, 1.55, -2.25)
	camera.look_at(Vector3(0, 0.42, -0.25))
	await _save("macro_paint_" + nm)
	# racer: seated three-quarter front, head and torso fill the frame
	km.rotation = Vector3(0, PI - 0.6, 0)
	for f in 2:
		km.animate(0.016, 0.0, 0.0)
	var hp := km.head.global_position
	var sw := km.steering_wheel.global_position
	var tgt := hp.lerp(sw, 0.35) + Vector3(0, 0.02, 0)
	camera.position = tgt + Vector3(-0.5, 0.3, 2.05)
	camera.look_at(tgt)
	await _save("macro_racer_" + nm)
	for k in karts.size():
		karts[k].visible = true
