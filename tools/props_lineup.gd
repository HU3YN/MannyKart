extends SceneTree
## Lineups of the scenery props (crowd, trees and vegetation, track-side set pieces) as the
## game paints them, in race-like daylight. Used for before/after comparisons.
## xvfb-run -a -s "-screen 0 1280x720x24" $G --path . -s tools/props_lineup.gd -- \
##     --out=/abs/dir [--scene=crowd|trees|props|all]
## Writes <out>/<scene>.png (and crowd_far.png). Only calls scenery_props.gd functions that
## exist, so it also runs on older copies of the project.

var P = load("res://scripts/scenery_props.gd")
var args := {}
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_go()


func _has(fn: String) -> bool:
	for m in P.get_script_method_list():
		if m["name"] == fn:
			return true
	return false


func _setup() -> void:
	var root := get_root()
	root.size = Vector2i(1280, 720)
	world = Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.38, 0.6, 0.9)
	sm.sky_horizon_color = Color(0.78, 0.86, 0.95)
	sm.ground_horizon_color = Color(0.6, 0.62, 0.6)
	sm.ground_bottom_color = Color(0.35, 0.36, 0.34)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.62, 0.42)
	gm.roughness = 0.95
	ground.material_override = gm
	world.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true


func _clear() -> void:
	for c in world.get_children():
		if c.has_meta("prop"):
			c.queue_free()


func _put(mesh: Mesh, pos: Vector3, mat: Material = null, yaw := 0.0) -> void:
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat if mat else U.vcol_mat(0.8)
	mi.position = pos
	mi.rotation.y = yaw
	mi.set_meta("prop", true)
	world.add_child(mi)


func _shot(name: String, from: Vector3, at: Vector3, fov := 40.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.save_png(String(args.get("out", "/tmp")).path_join(name + ".png"))
	print("[lineup] wrote ", name)


func _crowd() -> void:
	var nv := 6 if _has("spectator_variants") else 2
	if _has("spectator_variants"):
		nv = P.spectator_variants()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/spectator.gdshader")
	var shirts := [Color(1, 0.35, 0.35), Color(1, 0.8, 0.2), Color(0.35, 0.75, 1), Color(0.55, 1, 0.5), Color(1, 0.55, 0.9), Color(0.75, 0.55, 1), Color(1, 0.6, 0.25), Color(0.95, 0.95, 0.95)]
	# front row: one of each pose, then a packed second and third row behind
	for row in 3:
		for k in 6:
			var v := (k + row * 2) % nv
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = P.spectator(v)
			mm.instance_count = 1
			var x := (k - 2.5) * 1.15 + row * 0.4
			mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.15 * (k - 2.5) * (1 if row % 2 == 0 else -1)), Vector3(x, row * 0.55, -row * 1.4)))
			mm.set_instance_custom_data(0, shirts[(k + row * 3) % shirts.size()].srgb_to_linear())
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.set_meta("prop", true)
			world.add_child(mmi)
	await _shot("crowd", Vector3(0.6, 1.9, 6.4), Vector3(0, 1.25, -1.0), 42.0)
	await _shot("crowd_far", Vector3(3.0, 5.0, 22.0), Vector3(0, 1.4, -1.0), 30.0)
	_clear()


func _trees() -> void:
	var g1 := Color(0.42, 0.78, 0.28)
	var g2 := Color(0.16, 0.42, 0.16)
	var x := -27.0
	var row: Array = [
		[P.pine(200, Color(0.2, 0.5, 0.38), Color(0.05, 0.25, 0.2), 1.0, 5), 4.5],
		[P.pine(202, Color(0.18, 0.45, 0.35), Color(0.04, 0.22, 0.18), 0.0, 5), 4.5],
		[P.palm(1, 7.5, 1.6), 5.0],
		[P.broadleaf(10, g1, g2), 5.5],
		[P.parasol(30, Color(0.48, 0.8, 0.3), Color(0.18, 0.45, 0.18)), 6.5],
		[P.column_tree(40, Color(0.35, 0.65, 0.3), Color(0.1, 0.35, 0.2)), 3.5],
		[P.saguaro(120), 3.0],
	]
	for it in row:
		var w: float = it[1]
		x += w * 0.5
		_put(it[0], Vector3(x, 0, -6.0))
		x += w * 0.5
	var low: Array = [
		[P.bush(60, Color(0.38, 0.72, 0.26), Color(0.14, 0.42, 0.16)), 2.6],
		[P.bush(70, Color(0.36, 0.7, 0.28), Color(0.12, 0.4, 0.16), Color(0.92, 0.36, 0.45), 14), 2.6],
		[P.boulder(51, Color(0.66, 0.63, 0.59)), 3.0],
		[P.boulder(210, Color(0.5, 0.53, 0.6), Vector3(1.3, 0.75, 1.0), Color(0.96, 0.98, 1.0)), 3.0],
		[P.rock_cluster(50, Color(0.64, 0.61, 0.57)), 3.6],
		[P.barrel_cactus(130), 1.6],
		[P.pad_cactus(132), 2.0],
		[P.desert_shrub(140), 2.0],
		[P.spire(100, Color(0.78, 0.5, 0.36), Color(0.95, 0.72, 0.5)), 5.0],
	]
	x = -12.5
	for it in low:
		var w: float = it[1]
		x += w * 0.5
		_put(it[0], Vector3(x, 0, 3.0))
		x += w * 0.5
	await _shot("trees", Vector3(0, 6.5, 26.0), Vector3(0, 3.2, -2.0), 58.0)
	await _shot("trees_close", Vector3(-4.0, 2.2, 11.0), Vector3(-3.0, 1.0, 2.0), 50.0)
	_clear()


func _props() -> void:
	var items: Array = [
		[P.tyre_stack(4), 2.4],
		[P.umbrella(), 3.2],
		[P.tent(Color(1.0, 0.3, 0.3)), 4.2],
		[P.snowman(), 2.4],
		[P.hut(Color(0.98, 0.94, 0.86), Color(0.95, 0.45, 0.3)), 6.0],
		[P.cabin(Color(0.6, 0.38, 0.22), Color(0.55, 0.15, 0.15)), 9.0],
		[P.windmill(), 8.0],
	]
	var x := -18.0
	for it in items:
		var w: float = it[1]
		x += w * 0.5
		_put(it[0], Vector3(x, 0, 0.0), null, 0.35)
		x += w * 0.5
	await _shot("props", Vector3(-3, 7.0, 24.0), Vector3(-3, 3.0, 0.0), 55.0)
	await _shot("props_close", Vector3(-11.0, 2.4, 9.0), Vector3(-11.5, 1.3, 0.0), 50.0)
	_clear()


func _go() -> void:
	_setup()
	await process_frame
	DirAccess.make_dir_recursive_absolute(String(args.get("out", "/tmp")))
	var sc: String = args.get("scene", "all")
	if sc in ["crowd", "all"]:
		await _crowd()
	if sc in ["trees", "all"]:
		await _trees()
	if sc in ["props", "all"]:
		await _props()
	quit()
