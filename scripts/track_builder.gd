class_name TrackBuilder
extends RefCounted
## Builds everything you can see on a track: road, curbs, verges, barriers,
## terrain, water and scenery, all procedurally from a TrackData spline.

const GRID := 3.5          # terrain vertex spacing (m)
const HALF_EXTENT := 600.0 # terrain half size (m)
const CHUNKS := 8
const FAR_CELL := 12.0     # coarse distance-to-track field (for big landforms)
const FAR_REACH := 220.0
const P := preload("res://scripts/scenery_props.gd")
const BACKDROP := preload("res://scripts/scenery_backdrop.gd")

var td: TrackData
var def: Dictionary
var root: Node3D
var rng := RandomNumberGenerator.new()
var noise_tex: NoiseTexture2D

# terrain data
var gx := 0
var origin := Vector2.ZERO
var heights := PackedFloat32Array()
var near_d := PackedFloat32Array()   # distance to track centre (horizontal)
var hills := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var relief_n := FastNoiseLite.new()
var clump := FastNoiseLite.new()
var far_d := PackedFloat32Array()
var far_gx := 0
var terrain_mat: ShaderMaterial
var _fol_cache := {}
var scatter_count := 0   # instances placed via MultiMesh (stats)

# outputs for the race
var start_lights: Array[MeshInstance3D] = []
var boost_pads: Array[Dictionary] = []
var item_spots: Array[Vector3] = []
var item_spot_idx: Array[int] = []
var animated: Array[Node3D] = []

var wall_mat: ShaderMaterial
var th: Dictionary


func build(parent: Node3D, track: TrackData, definition: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	td = track
	def = definition
	th = def.get("theme", Themes.get_theme(0))
	rng.seed = def.get("seed", 1)
	root = Node3D.new()
	root.name = "TrackGeometry"
	parent.add_child(root)
	noise_tex = make_noise_tex()
	hills.seed = def.get("seed", 1)
	hills.frequency = 0.0045
	hills.fractal_octaves = 4
	detail.seed = def.get("seed", 1) + 11
	detail.frequency = 0.03
	# painted concrete blocks: satin paint, chips, scuffs and dust (barrier.gdshader)
	wall_mat = _paint_mat(1)
	_build_road()
	_build_curbs()
	_build_verges()
	_build_barriers()
	_build_start_line()
	_build_boost_pads()
	_compute_item_spots()
	_build_terrain()
	_build_water()
	_build_scenery()
	if Game.autotest or Game.shots_dir != "":
		var st := _stats(root)
		if OS.get_cmdline_user_args().has("--tri-report"):
			var rows := []
			for c in root.get_children():
				var r := _stats(c)
				rows.append([r[2], c.name, c.get_class()])
			rows.sort_custom(func(a, b): return a[0] > b[0])
			for k in mini(25, rows.size()):
				print("[tris] %8d %s (%s)" % rows[k])
		print("[track] scenery built in %d ms: %d nodes, %d mesh/multimesh nodes, %d instanced props, ~%.2fM triangles" % [Time.get_ticks_msec() - t0, st[0], st[1], scatter_count, st[2] / 1e6])


## [node count, drawable count, triangle estimate] under a node.
func _stats(n: Node) -> Array:
	var out := [1, 0, 0]
	if n is MeshInstance3D and n.mesh:
		out[1] += 1
		out[2] += _tris(n.mesh)
	elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
		out[1] += 1
		out[2] += _tris(n.multimesh.mesh) * n.multimesh.instance_count
	for c in n.get_children():
		var r := _stats(c)
		out[0] += r[0]
		out[1] += r[1]
		out[2] += r[2]
	return out


func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		if a[Mesh.ARRAY_INDEX] != null and (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			t += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		else:
			t += (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t


static func make_noise_tex() -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	return nt


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("noise_tex", noise_tex)
	return m


func _add_mesh(mesh: Mesh, mat: Material, node_name: String, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


static func lin(c: Color) -> Color:
	return c.srgb_to_linear()


# ------------------------------------------------------------------ road

func _build_road() -> void:
	# Split into chunks so frustum culling works.
	var chunk := 120
	var start := 0
	var mat := _shader_mat("res://shaders/road.gdshader")
	mat.set_shader_parameter("base_color", th["road"])
	mat.set_shader_parameter("line_color", th["line"])
	mat.set_shader_parameter("glow", th["glow"])
	# per-track surface character (round 8): stones, cracks, bleaching, edge dust / frost
	mat.set_shader_parameter("stone_warm", th.get("stone_warm", Color(0.60, 0.57, 0.53)))
	mat.set_shader_parameter("stone_cool", th.get("stone_cool", Color(0.40, 0.41, 0.45)))
	mat.set_shader_parameter("bleach", th.get("road_bleach", 0.0))
	mat.set_shader_parameter("crack_amount", th.get("road_cracks", 1.0))
	mat.set_shader_parameter("edge_dust", th.get("road_edge_dust", 0.25))
	if th["scenery"] == "snow":
		mat.set_shader_parameter("frost", 1.0)
	elif th["scenery"] == "canyon":
		mat.set_shader_parameter("dust", 1.0)
		mat.set_shader_parameter("dust_color", (th["sand"] as Color))
	elif th["scenery"] == "night":
		# warm pools under the lamp arms (_build_lamps places them every 40 samples)
		mat.set_shader_parameter("lamp_pools", 1.0)
		mat.set_shader_parameter("lamp_spacing", 40.0 * TrackData.STEP)
	while start < td.n:
		var mb := MB.new()
		var end := mini(start + chunk, td.n)
		var cols := [-1.0, -0.6, -0.2, 0.2, 0.6, 1.0]
		var prev_row: Array[int] = []
		for i in range(start, end + 1):
			var ii := td.widx(i)
			var row: Array[int] = []
			var vcoord := float(i) * TrackData.STEP / 8.0
			# corner sharpness / inside side for skid marks in the road shader
			var cv := td.curv[ii]
			var vc := Color(clampf(absf(cv) * 32.0 - 0.15, 0.0, 1.0), 0.0 if cv > 0.0 else 1.0, 0.0)
			for c in cols:
				var p = td.pts[ii] + td.right[ii] * (c * td.hw[ii])
				row.append(mb.add(p, td.up[ii], Vector2(c, vcoord), vc))
			# skirts
			var l_top := mb.add(td.pts[ii] - td.right[ii] * td.hw[ii], -td.right[ii], Vector2(-1, vcoord), vc)
			var l_bot := mb.add(td.pts[ii] - td.right[ii] * td.hw[ii] - td.up[ii] * 0.6, -td.right[ii], Vector2(-1, vcoord), vc)
			var r_top := mb.add(td.pts[ii] + td.right[ii] * td.hw[ii], td.right[ii], Vector2(1, vcoord), vc)
			var r_bot := mb.add(td.pts[ii] + td.right[ii] * td.hw[ii] - td.up[ii] * 0.6, td.right[ii], Vector2(1, vcoord), vc)
			row.append(l_top); row.append(l_bot); row.append(r_top); row.append(r_bot)
			if not prev_row.is_empty():
				for k in cols.size() - 1:
					mb.quad(prev_row[k], row[k], row[k + 1], prev_row[k + 1])
				mb.quad(prev_row[6], row[6], row[7], prev_row[7])
				mb.quad(prev_row[8], row[8], row[9], prev_row[9])
			prev_row = row
		var mi := _add_mesh(mb.commit(), mat, "Road%d" % start, false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		start = end


func _curb_on(i: int) -> bool:
	return absf(td.curv[td.widx(i)]) > 0.0075


func _build_curbs() -> void:
	var mb := MB.new()
	var red := lin(Color(0.76, 0.26, 0.25))
	var white := lin(Color(0.91, 0.9, 0.87))
	# rounded rumble-kerb profile (lateral offset from the road edge, height); normals are
	# averaged per profile point so the hump shades smoothly with no visible facets
	var prof := [Vector2(0.0, 0.012), Vector2(0.12, 0.05), Vector2(0.3, 0.092), Vector2(0.55, 0.116), Vector2(0.95, 0.12), Vector2(1.2, 0.1), Vector2(TrackData.CURB, 0.03)]
	var pn := _profile_normals(prof)
	for i in td.n:
		if not (_curb_on(i) or _curb_on(i + 1)):
			continue
		var j := td.widx(i + 1)
		var color := red if (i / 3) % 2 == 0 else white
		var v0 := float(i) * TrackData.STEP
		var v1 := v0 + TrackData.STEP
		for side in [-1.0, 1.0]:
			for k in prof.size() - 1:
				var p0: Vector2 = prof[k]
				var p1: Vector2 = prof[k + 1]
				var pa = td.pts[i] + td.right[i] * side * (td.hw[i] + p0.x) + td.up[i] * p0.y
				var pb = td.pts[i] + td.right[i] * side * (td.hw[i] + p1.x) + td.up[i] * p1.y
				var pc = td.pts[j] + td.right[j] * side * (td.hw[j] + p1.x) + td.up[j] * p1.y
				var pd = td.pts[j] + td.right[j] * side * (td.hw[j] + p0.x) + td.up[j] * p0.y
				var q0: Vector2 = pn[k]
				var q1: Vector2 = pn[k + 1]
				var ia := mb.add(pa, (td.right[i] * side * q0.x + td.up[i] * q0.y).normalized(), Vector2(p0.x / TrackData.CURB, v0), color)
				var ib := mb.add(pb, (td.right[i] * side * q1.x + td.up[i] * q1.y).normalized(), Vector2(p1.x / TrackData.CURB, v0), color)
				var ic := mb.add(pc, (td.right[j] * side * q1.x + td.up[j] * q1.y).normalized(), Vector2(p1.x / TrackData.CURB, v1), color)
				var id := mb.add(pd, (td.right[j] * side * q0.x + td.up[j] * q0.y).normalized(), Vector2(p0.x / TrackData.CURB, v1), color)
				mb.quad(ia, ib, ic, id)
	_add_mesh(mb.commit(), _paint_mat(0), "Curbs", false)


## Smooth per-point normals (in profile space, x away from the road, y up) for a 2D profile.
func _profile_normals(prof: Array) -> Array[Vector2]:
	var pn: Array[Vector2] = []
	for k in prof.size():
		var e0: Vector2 = prof[k] - prof[maxi(k - 1, 0)]
		var e1: Vector2 = prof[mini(k + 1, prof.size() - 1)] - prof[k]
		var n0 := Vector2(-e0.y, e0.x).normalized() if e0.length() > 0.0 else Vector2.ZERO
		var n1 := Vector2(-e1.y, e1.x).normalized() if e1.length() > 0.0 else Vector2.ZERO
		if n0.y < 0.0:
			n0 = -n0
		if n1.y < 0.0:
			n1 = -n1
		pn.append((n0 + n1).normalized())
	return pn


## Painted concrete (kerbs: kind 0, barrier blocks: kind 1), see shaders/barrier.gdshader.
func _paint_mat(kind: int) -> ShaderMaterial:
	var m := _shader_mat("res://shaders/barrier.gdshader")
	m.set_shader_parameter("kind", kind)
	var dust_c: Color = th.get("dust", th["sand"])
	match th["scenery"]:
		"canyon":
			m.set_shader_parameter("concrete", Color(0.74, 0.66, 0.58))
			m.set_shader_parameter("grime", (th["sand"] as Color).lerp(dust_c, 0.3))
			m.set_shader_parameter("wear", 1.25)
		"snow":
			m.set_shader_parameter("concrete", Color(0.6, 0.62, 0.66))
			m.set_shader_parameter("grime", Color(0.5, 0.52, 0.56))
			m.set_shader_parameter("wear", 0.9)
		"night":
			m.set_shader_parameter("concrete", Color(0.2, 0.2, 0.26))
			m.set_shader_parameter("grime", Color(0.08, 0.08, 0.12))
			m.set_shader_parameter("wear", 0.7)
		_:
			m.set_shader_parameter("concrete", Color(0.66, 0.65, 0.62))
			m.set_shader_parameter("grime", Color(0.56, 0.54, 0.44))
	if kind == 1 and th.get("barrier_glow", false):
		m.set_shader_parameter("glow", 0.55)
	return m


func _build_verges() -> void:
	var mat := _verge_mat()
	var grass_in := lin(th["g1"])
	var grass_out := lin((th["g2"] as Color).lerp(th["sand"], 0.3))
	var trng := RandomNumberGenerator.new()   # own stream: other scenery keeps its layout
	trng.seed = def.get("seed", 1) * 7 + 3
	clump.seed = def.get("seed", 1) + 5
	clump.frequency = 0.018
	var chunk := 150
	var start := 0
	while start < td.n:
		var mb := MB.new()
		var end := mini(start + chunk, td.n)
		var prev: Array[int] = []
		for i in range(start, end + 1):
			var ii := td.widx(i)
			var row: Array[int] = []
			for side in [-1.0, 1.0]:
				var a := td.hw[ii] - 0.05
				var b := td.hw[ii] + TrackData.SHOULDER
				var c := b + 2.5
				var along := float(i) * TrackData.STEP
				row.append(mb.add(td.pts[ii] + td.right[ii] * side * a - td.up[ii] * 0.04, td.up[ii], Vector2(1.0, along), grass_in))
				var pb2: Vector3 = td.pts[ii] + td.right[ii] * side * b - td.up[ii] * 0.04
				var pc2: Vector3 = td.pts[ii] + td.right[ii] * side * c - td.up[ii] * 0.1
				# banked corners near the shore can drop the outer verge into the sea swell:
				# keep it a little above the waves so no water shows at the barrier foot
				if th["water"]:
					pb2.y = maxf(pb2.y, 0.3)
					pc2.y = maxf(pc2.y, 0.25)
				row.append(mb.add(pb2, td.up[ii], Vector2(1.0, along), grass_out))
				row.append(mb.add(pc2, td.up[ii], Vector2(1.0, along), grass_out))
			if not prev.is_empty():
				for s in 2:
					var o := s * 3
					mb.quad(prev[o], row[o], row[o + 1], prev[o + 1])
					mb.quad(prev[o + 1], row[o + 1], row[o + 2], prev[o + 2])
			prev = row
		_verge_tufts(mb, start, end, trng)
		_add_mesh(mb.commit(), mat, "Verge%d" % start, false)
		start = end


## Verges use the terrain look plus two-sided ground cover baked into the same mesh
## (no extra draw calls): a runtime copy of the terrain shader with culling disabled.
func _verge_mat() -> ShaderMaterial:
	var tm := _terrain_mat()
	var sh := Shader.new()
	sh.code = (tm.shader as Shader).code.replace("render_mode diffuse_burley;", "render_mode diffuse_burley, cull_disabled;")
	var m := ShaderMaterial.new()
	m.shader = sh
	for u in tm.shader.get_shader_uniform_list():
		var nm: String = u["name"]
		var v = tm.get_shader_parameter(nm)
		if v != null:
			m.set_shader_parameter(nm, v)
	return m


## Grass tufts, flowers, dry stalks and pebbles along the run-off and at the barrier foot.
## Blades are single tapered triangles flagged with UV.x = 2 + height fraction; the
## terrain shader shades and sways them. Denser toward the barrier where karts rarely run.
func _verge_tufts(mb: MB, from: int, to: int, r: RandomNumberGenerator) -> void:
	var sc: String = th["scenery"]
	var dens: float = [0.35, 0.6, 0.85][clampi(Game.graphics, 0, 2)]
	var per_m := 5.5
	var h := Vector2(0.16, 0.34)
	var base := lin((th["g1"] as Color).darkened(0.35))
	var tip := lin((th["g2"] as Color).lightened(0.12))
	var flowers: Array = [Color(1.0, 0.97, 0.9), Color(1.0, 0.84, 0.3), Color(1.0, 0.55, 0.68), Color(0.78, 0.62, 1.0)]
	var flower_rate := 0.14
	var pebble_rate := 0.04
	var glow_bud := false
	match sc:
		"canyon":
			per_m = 1.2
			h = Vector2(0.2, 0.45)
			base = lin(Color(0.52, 0.40, 0.24))
			tip = lin(Color(0.90, 0.78, 0.50))
			flowers = [Color(0.95, 0.45, 0.35), Color(1.0, 0.8, 0.35)]
			flower_rate = 0.03
			pebble_rate = 0.5
		"snow":
			per_m = 0.6
			h = Vector2(0.18, 0.4)
			base = lin(Color(0.40, 0.35, 0.26))
			tip = lin(Color(0.80, 0.72, 0.52))
			flower_rate = 0.0
			pebble_rate = 0.55   # soft snow lumps along the run-off
		"night":
			per_m = 2.8
			base = lin(Color(0.04, 0.10, 0.12))
			tip = lin(Color(0.14, 0.34, 0.40))
			flowers = [Color(0.3, 1.0, 0.95), Color(1.0, 0.4, 0.9)]
			flower_rate = 0.08
			glow_bud = true
	var rock: Color = lin((th["rock"] as Color).lightened(0.05))
	var lump := 1.0
	var sides := 3
	if sc == "snow":
		rock = lin(Color(0.93, 0.95, 1.0))
		lump = 2.4
		sides = 5
	for i in range(from, to):
		var ii := td.widx(i)
		var f3 := td.fwd[ii]
		for side in [-1.0, 1.0]:
			# patchy: a slow noise thins the cover into clumps and bare stretches
			var patch: float = clump.get_noise_2d(td.pts[ii].x * 1.7, td.pts[ii].z * 1.7 + side * 40.0) * 0.5 + 0.5
			var count: float = per_m * dens * (0.35 + 1.3 * patch)
			var k := int(count) + (1 if r.randf() < fmod(count, 1.0) else 0)
			for q in k:
				# lateral: mostly the outer run-off and the strip behind the barrier
				var u := r.randf()
				var off: float
				var dy := -0.04
				if u < 0.72:
					# bunch up against the barrier foot, thinner across the run-off
					off = td.hw[ii] + 1.7 + (TrackData.SHOULDER - 1.85) * pow(r.randf(), 0.35)
				else:
					var t := r.randf()
					off = td.hw[ii] + TrackData.SHOULDER + 0.75 + t * 1.6
					dy = -0.04 - 0.06 * (0.75 + t * 1.6) / 2.5
				var pos: Vector3 = td.pts[ii] + td.fwd[ii] * r.randf_range(-0.5, 0.5) + td.right[ii] * side * off + td.up[ii] * dy
				var up3 := td.up[ii]
				var roll := r.randf()
				if roll < pebble_rate:
					var pcol := rock if sc == "snow" else rock.lerp(base, r.randf() * 0.3) * r.randf_range(0.8, 1.15)
					_pebble(mb, pos, up3, pcol, r, lump, sides)
				elif roll < pebble_rate + flower_rate:
					var fc: Color = lin(flowers[r.randi() % flowers.size()])
					_flower(mb, pos, up3, f3, fc, base, r, glow_bud)
				else:
					_tuft(mb, pos, up3, f3, base, tip, h, r)


func _tuft(mb: MB, pos: Vector3, up3: Vector3, f3: Vector3, base: Color, tip: Color, h: Vector2, r: RandomNumberGenerator) -> void:
	var blades := r.randi_range(4, 6)
	var hs := r.randf_range(0.75, 1.25)
	var vary := r.randf_range(0.85, 1.12)
	var cb := base * vary
	var ct := tip * vary
	ct.a = 1.0
	cb.a = 1.0
	for b in blades:
		var yaw := r.randf_range(-1.0, 1.0)   # blades mostly face along the track
		var face := f3.rotated(up3, yaw * 1.1)
		var side3 := face.cross(up3).normalized()
		var root := pos + side3 * r.randf_range(-0.12, 0.12) + face * r.randf_range(-0.08, 0.08)
		var bh := r.randf_range(h.x, h.y) * hs
		var lean := side3 * r.randf_range(-0.12, 0.12) + face * r.randf_range(-0.06, 0.06)
		var w := r.randf_range(0.04, 0.065)
		var n := up3
		var i0 := mb.add(root - side3 * w, n, Vector2(2.0, 0.0), cb)
		var i1 := mb.add(root + side3 * w, n, Vector2(2.0, 0.0), cb)
		var i2 := mb.add(root + up3 * bh + lean, n, Vector2(3.0, 0.0), ct)
		mb.idx.append(i0); mb.idx.append(i1); mb.idx.append(i2)


func _flower(mb: MB, pos: Vector3, up3: Vector3, f3: Vector3, petal: Color, stem: Color, r: RandomNumberGenerator, glow: bool) -> void:
	var hh := r.randf_range(0.18, 0.3)
	var side3 := f3.cross(up3).normalized()
	var top := pos + up3 * hh + side3 * r.randf_range(-0.03, 0.03)
	var cs := stem
	cs.a = 1.0
	var i0 := mb.add(pos - side3 * 0.015, up3, Vector2(2.0, 0.0), cs)
	var i1 := mb.add(pos + side3 * 0.015, up3, Vector2(2.0, 0.0), cs)
	var i2 := mb.add(top, up3, Vector2(2.8, 0.0), cs)
	mb.idx.append(i0); mb.idx.append(i1); mb.idx.append(i2)
	# petal head: a small tilted star of two crossed diamonds (alpha < 1 = night glow)
	var pc := petal
	pc.a = 0.4 if glow else 1.0
	var rad := r.randf_range(0.09, 0.14)
	var a := side3.rotated(up3, r.randf() * PI)
	var bvec := a.cross(up3).normalized()
	var nrm := (up3 + f3 * 0.3).normalized()
	var c0 := mb.add(top + up3 * 0.012, nrm, Vector2(3.0, 0.0), pc)
	var p0 := mb.add(top + a * rad, nrm, Vector2(3.0, 0.0), pc)
	var p1 := mb.add(top + bvec * rad, nrm, Vector2(3.0, 0.0), pc)
	var p2 := mb.add(top - a * rad, nrm, Vector2(3.0, 0.0), pc)
	var p3 := mb.add(top - bvec * rad, nrm, Vector2(3.0, 0.0), pc)
	mb.idx.append_array([c0, p0, p1, c0, p1, p2, c0, p2, p3, c0, p3, p0])


func _pebble(mb: MB, pos: Vector3, up3: Vector3, c: Color, r: RandomNumberGenerator, size := 1.0, sides := 3) -> void:
	# low three-sided lump; UV.y = 1 shades it as a stone (no sway, no blade gradient)
	var s := r.randf_range(0.06, 0.16) * size
	var ang := r.randf() * TAU
	var ax := Vector3(cos(ang), 0, sin(ang))
	var bx := ax.cross(up3).normalized()
	c.a = 1.0
	var top := mb.add(pos + up3 * s * (0.75 if sides == 3 else 0.38), up3, Vector2(2.5, 1.0), c)
	var pts: Array[int] = []
	for k in sides:
		var d := (ax * cos(TAU * k / sides) + bx * sin(TAU * k / sides)) * s * r.randf_range(0.8, 1.2)
		pts.append(mb.add(pos + d - up3 * 0.02, (d.normalized() * 0.8 + up3).normalized(), Vector2(2.5, 1.0), c))
	for k in sides:
		mb.idx.append_array([top, pts[k], pts[(k + 1) % sides]])


func _build_barriers() -> void:
	var white := lin(th["barrier_a"])
	var teal := lin(th["barrier_b"])
	var red := lin(Color(0.78, 0.30, 0.30))
	var yellow := lin(Color(0.90, 0.76, 0.34))
	# rounded, soft-edged block profile (x away from the road, y up); normals are averaged per
	# profile point so the rounded top shades smoothly instead of in flat facets
	var prof := [Vector2(0.0, -0.4), Vector2(0.0, 0.72), Vector2(0.05, 0.9), Vector2(0.18, 0.995), Vector2(0.52, 0.995), Vector2(0.65, 0.9), Vector2(0.7, 0.72), Vector2(0.7, -0.6)]
	var pn: Array[Vector2] = []
	for k in prof.size():
		var e0: Vector2 = prof[k] - prof[maxi(k - 1, 0)]
		var e1: Vector2 = prof[mini(k + 1, prof.size() - 1)] - prof[k]
		var n0 := Vector2(-e0.y, e0.x).normalized() if e0.length() > 0.0 else Vector2.ZERO
		var n1 := Vector2(-e1.y, e1.x).normalized() if e1.length() > 0.0 else Vector2.ZERO
		# keep the long flat faces flat: only blend where the profile turns gently
		pn.append((n0 + n1).normalized() if n0.dot(n1) > 0.3 else (n1 if k == 0 else n0))
	var chunk := 150
	var start := 0
	while start < td.n:
		var mb := MB.new()
		var end := mini(start + chunk, td.n)
		for i in range(start, end):
			var j := td.widx(i + 1)
			var seg := i / 3
			var tight := absf(td.curv[i]) > 0.02
			for side in [-1.0, 1.0]:
				var c1 := red if tight else teal
				var col := white if seg % 2 == 0 else c1
				if seg % 2 == 1 and tight and side * td.curv[i] < 0.0:
					col = yellow
				for k in prof.size() - 1:
					var p0: Vector2 = prof[k]
					var p1: Vector2 = prof[k + 1]
					var base_i := td.hw[i] + TrackData.SHOULDER
					var base_j := td.hw[j] + TrackData.SHOULDER
					var a = td.pts[i] + td.right[i] * side * (base_i + p0.x) + td.up[i] * p0.y
					var b = td.pts[i] + td.right[i] * side * (base_i + p1.x) + td.up[i] * p1.y
					var c = td.pts[j] + td.right[j] * side * (base_j + p1.x) + td.up[j] * p1.y
					var d = td.pts[j] + td.right[j] * side * (base_j + p0.x) + td.up[j] * p0.y
					var edge := p1 - p0
					var out2 := Vector2(-edge.y, edge.x).normalized()  # outward in profile space
					var q0: Vector2 = pn[k] if k > 0 else out2
					var q1: Vector2 = pn[k + 1] if k + 1 < prof.size() - 1 else out2
					# profile x grows away from the road; side flips it to world space
					var na: Vector3 = (td.right[i] * side * q0.x + td.up[i] * q0.y).normalized()
					var nb: Vector3 = (td.right[i] * side * q1.x + td.up[i] * q1.y).normalized()
					var nc: Vector3 = (td.right[j] * side * q1.x + td.up[j] * q1.y).normalized()
					var nd: Vector3 = (td.right[j] * side * q0.x + td.up[j] * q0.y).normalized()
					# UV: metres along, height up the block (0 at ground, 1 at the top lip)
					var u0 := float(i) * TrackData.STEP
					var u1 := u0 + TrackData.STEP
					var hy0 := clampf((p0.y + 0.3) / 1.3, 0.0, 1.0)
					var hy1 := clampf((p1.y + 0.3) / 1.3, 0.0, 1.0)
					var ia := mb.add(a, na, Vector2(u0, hy0), col)
					var ib := mb.add(b, nb, Vector2(u0, hy1), col)
					var ic := mb.add(c, nc, Vector2(u1, hy1), col)
					var id := mb.add(d, nd, Vector2(u1, hy0), col)
					mb.quad(ia, ib, ic, id)
		_add_mesh(mb.commit(), wall_mat, "Barrier%d" % start, true)
		start = end


func _build_start_line() -> void:
	var mb := MB.new()
	var cells := 18
	var black := lin(Color(0.05, 0.05, 0.06))
	var white := lin(Color(0.98, 0.98, 0.98))
	for row in 2:
		for c in cells:
			var i0 := row
			var i1 := row + 1
			var l0 := -td.hw[0] + (2.0 * td.hw[0]) * float(c) / cells
			var l1 := -td.hw[0] + (2.0 * td.hw[0]) * float(c + 1) / cells
			var col := black if (row + c) % 2 == 0 else white
			var lift := td.up[0] * 0.03
			mb.flat_quad(td.point_at(i0, l0) + lift, td.point_at(i0, l1) + lift, td.point_at(i1, l1) + lift, td.point_at(i1, l0) + lift, td.up[0], col)
	# grid slot marks
	for slot in 8:
		var gi := _grid_index(slot)
		var lat := _grid_lat(slot)
		var lift2 := td.up[td.widx(gi)] * 0.03
		var a := td.point_at(gi, lat - 1.2) + lift2
		var b := td.point_at(gi, lat + 1.2) + lift2
		var r := td.right[td.widx(gi)]
		var f := td.fwd[td.widx(gi)]
		mb.flat_quad(a, b, b + f * 0.25, a + f * 0.25, td.up[td.widx(gi)], white)
		mb.flat_quad(a, a + f * 0.25, a + f * 0.25 - r * 0.25 - f * 0.9, a - r * 0.0 - f * 0.9, td.up[td.widx(gi)], white)
	_add_mesh(mb.commit(), U.vcol_mat(0.6), "StartLine", false)
	_build_gantry()


static func grid_index_for(track: TrackData, slot: int) -> int:
	return track.widx(-8 - slot * 5)


static func grid_lat_for(track: TrackData, slot: int) -> float:
	return (-3.6 if slot % 2 == 0 else 3.6)


func _grid_index(slot: int) -> int:
	return grid_index_for(td, slot)


func _grid_lat(slot: int) -> float:
	return grid_lat_for(td, slot)


func _build_gantry() -> void:
	var i := 3
	var b := td.basis_at(i)
	var span := td.hw[i] + TrackData.SHOULDER + 1.2
	var g := Node3D.new()
	g.name = "Gantry"
	g.transform = Transform3D(Basis(b.x, Vector3.UP, b.x.cross(Vector3.UP)).orthonormalized(), td.pts[i])
	root.add_child(g)
	var pillar_m := U.mat(Color(0.95, 0.95, 0.97), 0.35, 0.0, 0.6)
	var beam_m := U.mat(Color(0.1, 0.55, 0.95), 0.3, 0.1, 0.8)
	for s in [-1.0, 1.0]:
		g.add_child(U.mesh_node(P.rounded_box(Vector3(1.2, 11.0, 1.2), 0.32), pillar_m, Vector3(s * span, 4.0, 0)))
		g.add_child(U.mesh_node(U.cyl(0.9, 1.1, 0.6), U.mat(Color(1.0, 0.75, 0.1), 0.4), Vector3(s * span, 9.8, 0)))
	g.add_child(U.mesh_node(P.rounded_box(Vector3(span * 2.0 + 1.2, 2.6, 0.9), 0.3), beam_m, Vector3(0, 8.6, 0)))
	# checkered strip under the banner
	var strip := Node3D.new()
	g.add_child(strip)
	var cw := 1.0
	var count := int((span * 2.0) / cw)
	for k in count:
		for r in 2:
			var col := Color(0.05, 0.05, 0.06) if (k + r) % 2 == 0 else Color(0.98, 0.98, 0.98)
			strip.add_child(U.mesh_node(U.box(Vector3(cw, 0.4, 0.95)), U.mat(col, 0.5), Vector3(-span + cw * (k + 0.5), 7.1 - r * 0.4, 0)))
	for face in [-1.0, 1.0]:
		var lbl := Label3D.new()
		lbl.text = Branding.GAME_TITLE
		lbl.font = load("res://assets/fonts/LilitaOne-Regular.ttf")
		lbl.font_size = 150
		lbl.pixel_size = 0.009
		lbl.outline_size = 36
		lbl.modulate = Color(1.0, 0.92, 0.3)
		lbl.outline_modulate = Color(0.08, 0.1, 0.3)
		lbl.position = Vector3(0, 8.65, face * 0.47)
		lbl.rotation.y = 0.0 if face > 0 else PI
		lbl.shaded = false
		g.add_child(lbl)
	# start lights face the grid (which sits behind the line)
	for k in 5:
		var housing := U.mesh_node(U.cyl(0.5, 0.5, 0.3), U.mat(Color(0.08, 0.08, 0.1), 0.5), Vector3(-3.0 + k * 1.5, 10.7, 0.0), Vector3(PI / 2, 0, 0))
		g.add_child(housing)
		var lamp := U.mesh_node(U.sphere(0.38, 16, 8), U.mat(Color(0.2, 0.05, 0.05), 0.3), Vector3(-3.0 + k * 1.5, 10.7, 0.22))
		g.add_child(lamp)
		start_lights.append(lamp)
	g.add_child(U.mesh_node(U.box(Vector3(8.6, 1.4, 0.3)), U.mat(Color(0.08, 0.08, 0.1), 0.5), Vector3(0, 10.7, -0.05)))


func _build_boost_pads() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/boost_pad.gdshader")
	for bp in def.get("boost_pads", []):
		var i := int(bp[0] * td.n)
		var lat: float = bp[1]
		var mb := MB.new()
		var w := 1.7
		var length := 6
		var prev: Array[int] = []
		for k in length + 1:
			var ii := td.widx(i + k)
			var lift := td.up[ii] * 0.035
			var a := mb.add(td.point_at(ii, lat - w) + lift, td.up[ii], Vector2(0, float(k) / length))
			var c := mb.add(td.point_at(ii, lat + w) + lift, td.up[ii], Vector2(1, float(k) / length))
			if not prev.is_empty():
				mb.quad(prev[0], a, c, prev[1])
			prev = [a, c]
		_add_mesh(mb.commit(), mat, "BoostPad", false)
		# soft light so the pad glows on nearby karts
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.6, 0.15)
		light.light_energy = 1.2
		light.omni_range = 7.0
		light.position = td.point_at(i + 3, lat) + td.up[td.widx(i + 3)] * 0.8
		root.add_child(light)
		boost_pads.append({"i": i, "len": length, "lat": lat, "w": w})


func _compute_item_spots() -> void:
	for f in def.get("item_rows", []):
		var i := int(f * td.n)
		var span := td.hw[i] * 0.72
		for k in 5:
			var lat := lerpf(-span, span, k / 4.0)
			item_spots.append(td.point_at(i, lat) + td.up[i] * 1.3)
			item_spot_idx.append(i)

# ------------------------------------------------------------------ terrain

## Theme-specific terrain material (shared by the island terrain and the grass verges).
func _terrain_mat() -> ShaderMaterial:
	if terrain_mat:
		return terrain_mat
	var m := _shader_mat("res://shaders/terrain.gdshader")
	match th["scenery"]:
		"canyon":
			m.set_shader_parameter("rock_a", lin((th["rock"] as Color).lightened(0.12)))
			m.set_shader_parameter("rock_b", lin((th["rock"] as Color).darkened(0.22)))
			m.set_shader_parameter("strata", 1.0)
			m.set_shader_parameter("slope_lo", 0.66)
			m.set_shader_parameter("slope_hi", 0.88)
			m.set_shader_parameter("fleck_color", lin(Color(0.55, 0.32, 0.22)))
			m.set_shader_parameter("fleck_amount", 0.5)
			m.set_shader_parameter("blade", 0.25)
			m.set_shader_parameter("tint_warm", Vector3(1.06, 1.0, 0.92))
			m.set_shader_parameter("tint_cool", Vector3(0.92, 0.84, 0.8))
		"snow":
			m.set_shader_parameter("rock_a", lin(Color(0.52, 0.55, 0.62)))
			m.set_shader_parameter("rock_b", lin(Color(0.33, 0.35, 0.43)))
			m.set_shader_parameter("snow", 1.0)
			m.set_shader_parameter("blade", 0.0)
			m.set_shader_parameter("slope_lo", 0.56)
			m.set_shader_parameter("slope_hi", 0.78)
			m.set_shader_parameter("tint_warm", Vector3(1.02, 1.0, 0.98))
			m.set_shader_parameter("tint_cool", Vector3(0.9, 0.95, 1.04))
			m.set_shader_parameter("bump", 0.7)
		"night":
			m.set_shader_parameter("rock_a", lin(Color(0.25, 0.22, 0.36)))
			m.set_shader_parameter("rock_b", lin(Color(0.14, 0.12, 0.22)))
			m.set_shader_parameter("fleck_color", lin(Color(0.4, 0.95, 1.0)))
			m.set_shader_parameter("fleck_amount", 0.35)
			m.set_shader_parameter("blade", 0.7)
		_:
			m.set_shader_parameter("rock_a", lin(Color(0.66, 0.62, 0.56)))
			m.set_shader_parameter("rock_b", lin(Color(0.46, 0.44, 0.42)))
			m.set_shader_parameter("fleck_color", lin(Color(0.95, 0.92, 0.76)))
			m.set_shader_parameter("fleck_amount", 0.4)
			m.set_shader_parameter("tint_warm", Vector3(1.1, 1.03, 0.84))
			m.set_shader_parameter("tint_cool", Vector3(0.82, 0.96, 0.92))
	# round 8 surface detail: sand ripples, rock ledges, dry patches in the grass
	match th["scenery"]:
		"canyon":
			m.set_shader_parameter("ripples", 1.0)
			m.set_shader_parameter("shelves", 0.85)
		"snow":
			m.set_shader_parameter("shelves", 0.45)
		"night":
			m.set_shader_parameter("near_detail", 0.6)
		_:
			m.set_shader_parameter("ripples", 0.6)
			m.set_shader_parameter("shelves", 0.3)
			m.set_shader_parameter("dry_color", Color(0.70, 0.66, 0.40))
			m.set_shader_parameter("dry_amount", 0.4)
	# softer, varied ground: accent hue on rock, pale dust on flats, a little grey
	m.set_shader_parameter("rock_c", lin(th.get("rock_c", th["rock"])))
	m.set_shader_parameter("dust_color", th.get("dust", th["sand"]))
	m.set_shader_parameter("mute", th.get("mute", 0.0))
	match th["scenery"]:
		"canyon":
			m.set_shader_parameter("rock_var", 0.55)
			m.set_shader_parameter("dust_amount", 0.45)
		"snow":
			m.set_shader_parameter("rock_var", 0.4)
			m.set_shader_parameter("dust_amount", 0.25)
		"night":
			m.set_shader_parameter("rock_var", 0.4)
			m.set_shader_parameter("dust_amount", 0.2)
		_:
			m.set_shader_parameter("rock_var", 0.45)
			m.set_shader_parameter("dust_amount", 0.3)
	terrain_mat = m
	return m


## Extra landform away from the racing line: hills, mesas or peaks depending on theme.
func _relief(x: float, z: float) -> float:
	match th["scenery"]:
		"canyon":
			var b := relief_n.get_noise_2d(x, z) * 0.5 + 0.5
			var r := smoothstep(0.52, 0.565, b) * 30.0 + smoothstep(0.66, 0.70, b) * 22.0
			return r + detail.get_noise_2d(x * 2.0, z * 2.0) * 1.2
		"snow":
			var n := relief_n.get_noise_2d(x, z) * 0.5 + 0.5
			return pow(n, 2.2) * 95.0
		"night":
			var n2 := relief_n.get_noise_2d(x, z) * 0.5 + 0.5
			return pow(n2, 1.8) * 34.0
	var n3 := relief_n.get_noise_2d(x, z) * 0.5 + 0.5
	return pow(n3, 1.7) * 46.0


func natural_height(x: float, z: float, fd := 1e9) -> float:
	var p := Vector2(x, z)
	var h := 5.0 + hills.get_noise_2d(x, z) * 10.0 + detail.get_noise_2d(x, z) * 1.6
	var hc: Vector2 = def["hill_center"]
	var dh := p.distance_to(hc)
	h += 20.0 * exp(-dh * dh / (2.0 * 120.0 * 120.0))
	# taller landforms only well away from the road so the track stays readable
	h += _relief(x, z) * smoothstep(48.0, 170.0, fd)
	var lc: Vector2 = def["lagoon_center"]
	var lr: float = def["lagoon_radius"]
	var dl := p.distance_to(lc)
	h = lerpf(h, -7.0, 1.0 - smoothstep(lr * 0.5, lr * 1.25, dl))
	var ic: Vector2 = def["island_center"]
	var ir: float = def["island_radius"]
	var di := p.distance_to(ic)
	# ridge of hills behind the far side of the island
	h += 26.0 * smoothstep(ir - 120.0, ir - 30.0, di) * (1.0 - smoothstep(ir - 30.0, ir + 20.0, di)) * maxf(hills.get_noise_2d(x * 0.5 + 300.0, z * 0.5) + 0.35, 0.0)
	var edge_h := -16.0 if th["water"] else -1.0
	h = lerpf(h, edge_h, smoothstep(ir - 20.0, ir + 110.0, di))
	return h


func _far_dist(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / FAR_CELL, 0.0, far_gx - 1.001)
	var fz := clampf((z - origin.y) / FAR_CELL, 0.0, far_gx - 1.001)
	var xi := int(fx)
	var zi := int(fz)
	var tx := fx - xi
	var tz := fz - zi
	var a := far_d[zi * far_gx + xi]
	var b := far_d[zi * far_gx + xi + 1]
	var c := far_d[(zi + 1) * far_gx + xi]
	var d := far_d[(zi + 1) * far_gx + xi + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


func _build_far_field() -> void:
	far_gx = int(HALF_EXTENT * 2.0 / FAR_CELL) + 2
	far_d.resize(far_gx * far_gx)
	far_d.fill(FAR_REACH)
	var i := 0
	while i < td.n:
		var c := td.pts[i]
		var x0 := int(floor((c.x - FAR_REACH - origin.x) / FAR_CELL))
		var x1 := int(ceil((c.x + FAR_REACH - origin.x) / FAR_CELL))
		var z0 := int(floor((c.z - FAR_REACH - origin.y) / FAR_CELL))
		var z1 := int(ceil((c.z + FAR_REACH - origin.y) / FAR_CELL))
		for zi in range(maxi(z0, 0), mini(z1, far_gx - 1) + 1):
			var dz := origin.y + zi * FAR_CELL - c.z
			for xi in range(maxi(x0, 0), mini(x1, far_gx - 1) + 1):
				var dx := origin.x + xi * FAR_CELL - c.x
				var d := sqrt(dx * dx + dz * dz)
				var k := zi * far_gx + xi
				if d < far_d[k]:
					far_d[k] = d
		i += 4


func _build_terrain() -> void:
	var ic: Vector2 = def["island_center"]
	origin = ic - Vector2(HALF_EXTENT, HALF_EXTENT)
	gx = int(HALF_EXTENT * 2.0 / GRID) + 1
	var count := gx * gx
	heights.resize(count)
	near_d.resize(count)
	var track_h := PackedFloat32Array()
	var wall_d := PackedFloat32Array()
	track_h.resize(count)
	wall_d.resize(count)
	near_d.fill(1e9)
	relief_n.seed = def.get("seed", 1) + 77
	relief_n.frequency = 0.006 if th["scenery"] != "canyon" else 0.0075
	relief_n.fractal_octaves = 4
	if th["scenery"] == "snow":
		relief_n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		relief_n.frequency = 0.0042
	_build_far_field()
	# Splat track influence onto nearby grid vertices.
	var reach := TrackData.SHOULDER + 34.0
	var i := 0
	while i < td.n:
		var c := td.pts[i]
		var r := td.right[i]
		var rh := Vector2(r.x, r.z)
		var rl := rh.length()
		var slope := r.y / maxf(rl, 0.001)
		rh /= maxf(rl, 0.001)
		var wd := td.hw[i] + TrackData.SHOULDER
		var rad := wd + reach
		var x0 := int(floor((c.x - rad - origin.x) / GRID))
		var x1 := int(ceil((c.x + rad - origin.x) / GRID))
		var z0 := int(floor((c.z - rad - origin.y) / GRID))
		var z1 := int(ceil((c.z + rad - origin.y) / GRID))
		for zi in range(maxi(z0, 0), mini(z1, gx - 1) + 1):
			var wz := origin.y + zi * GRID
			for xi in range(maxi(x0, 0), mini(x1, gx - 1) + 1):
				var wx := origin.x + xi * GRID
				var dx := wx - c.x
				var dz := wz - c.z
				var d := sqrt(dx * dx + dz * dz)
				var k := zi * gx + xi
				if d < near_d[k]:
					near_d[k] = d
					var lat := clampf(dx * rh.x + dz * rh.y, -wd, wd)
					track_h[k] = c.y + lat * slope
					wall_d[k] = wd
		i += 2
	for zi in gx:
		var wz := origin.y + zi * GRID
		for xi in gx:
			var wx := origin.x + xi * GRID
			var k := zi * gx + xi
			var h := natural_height(wx, wz, _far_dist(wx, wz))
			var d := near_d[k]
			if d < 1e8:
				var wd2 := wall_d[k]
				if d < wd2 + 1.5:
					h = track_h[k] - 0.8
				else:
					var t := smoothstep(wd2 + 1.5, wd2 + reach, d)
					h = lerpf(track_h[k] + 0.1, h, t)
			heights[k] = h
	_terrain_meshes()


func height_at(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / GRID, 0.0, gx - 1.001)
	var fz := clampf((z - origin.y) / GRID, 0.0, gx - 1.001)
	var xi := int(fx)
	var zi := int(fz)
	var tx := fx - xi
	var tz := fz - zi
	var h00 := heights[zi * gx + xi]
	var h10 := heights[zi * gx + xi + 1]
	var h01 := heights[(zi + 1) * gx + xi]
	var h11 := heights[(zi + 1) * gx + xi + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func track_dist_at(x: float, z: float) -> float:
	var xi := clampi(int(round((x - origin.x) / GRID)), 0, gx - 1)
	var zi := clampi(int(round((z - origin.y) / GRID)), 0, gx - 1)
	return near_d[zi * gx + xi]


## Ground slope (normal.y) at a world position.
func slope_at(x: float, z: float) -> float:
	var e := 1.8
	var hx := height_at(x + e, z) - height_at(x - e, z)
	var hz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized().y


func _normal_at(xi: int, zi: int) -> Vector3:
	var l := heights[zi * gx + maxi(xi - 1, 0)]
	var r := heights[zi * gx + mini(xi + 1, gx - 1)]
	var d := heights[maxi(zi - 1, 0) * gx + xi]
	var u := heights[mini(zi + 1, gx - 1) * gx + xi]
	return Vector3(l - r, 2.0 * GRID, d - u).normalized()


## Base (soft-ground) colour; rock on slopes is added per pixel by the terrain shader.
func _terrain_color(h: float, x: float, z: float) -> Color:
	var sand: Color = th["sand"]
	var wet: Color = th["wet"]
	var g1: Color = th["g1"]
	var g2: Color = th["g2"]
	var v := detail.get_noise_2d(x * 0.6, z * 0.6) * 0.5 + 0.5
	var v2 := hills.get_noise_2d(x * 1.7 + 50.0, z * 1.7) * 0.5 + 0.5
	var grass := g1.lerp(g2, v)
	# meadows: patches of a lighter / more yellow tone, and darker lush hollows
	grass = grass.lerp(g2.lerp(Color(0.78, 0.74, 0.5), 0.3), smoothstep(0.6, 0.75, v2) * 0.5)
	var v3 := hills.get_noise_2d(x * 2.9 - 80.0, z * 2.9 + 30.0) * 0.5 + 0.5
	grass = grass.lerp(g1.darkened(0.3), smoothstep(0.58, 0.78, v3) * 0.55)
	var c: Color
	if h < 0.0:
		c = wet.lerp(Color(0.55, 0.62, 0.55), clampf(-h / 8.0, 0.0, 1.0))
	elif h < 1.6:
		c = sand.lerp(wet, clampf(1.0 - h / 0.8, 0.0, 1.0) * 0.6)
	else:
		c = sand.lerp(grass, smoothstep(1.6, 3.0, h))
	if h > 26.0:
		c = c.lerp(th["peak"], smoothstep(26.0, 48.0, h) * 0.8)
	return lin(c)


func _terrain_meshes() -> void:
	var mat := _terrain_mat()
	var per := int(ceil(float(gx - 1) / CHUNKS))
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	normals.resize(gx * gx)
	colors.resize(gx * gx)
	for zi in gx:
		for xi in gx:
			var k := zi * gx + xi
			normals[k] = _normal_at(xi, zi)
			colors[k] = _terrain_color(heights[k], origin.x + xi * GRID, origin.y + zi * GRID)
	for cz in CHUNKS:
		for cx in CHUNKS:
			var xs := cx * per
			var zs := cz * per
			var xe := mini(xs + per, gx - 1)
			var ze := mini(zs + per, gx - 1)
			if xs >= xe or zs >= ze:
				continue
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var cols := PackedColorArray()
			var idx := PackedInt32Array()
			var w := xe - xs + 1
			var any_above := false
			for zi in range(zs, ze + 1):
				for xi in range(xs, xe + 1):
					var k := zi * gx + xi
					verts.append(Vector3(origin.x + xi * GRID, heights[k], origin.y + zi * GRID))
					norms.append(normals[k])
					cols.append(colors[k])
					if heights[k] > -3.0:
						any_above = true
			if not any_above:
				continue
			for zi in range(ze - zs):
				for xi in range(xe - xs):
					var a := zi * w + xi
					var b := a + 1
					var c := a + w
					var d := c + 1
					# split along the shorter diagonal-ish: alternate for less banding
					if (xi + zi) % 2 == 0:
						idx.append_array([a, b, c, b, d, c])
					else:
						idx.append_array([a, b, d, a, d, c])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_COLOR] = cols
			arrays[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			# the visible chunks don't cast: a coarse shadow-only proxy does (far fewer draws)
			_add_mesh(am, mat, "Terrain_%d_%d" % [cx, cz], false)
	_terrain_shadow_proxy()


## Shadow caster for the terrain: a coarse copy (every 3rd grid point) split into 2x2
## pieces, drawn only into the shadow map. Each proxy vertex takes the MINIMUM height of
## the fine grid around it (one coarse step either way), so the proxy always stays at or
## below the real ground and never shadows the terrain it stands in for; hills still cast
## their long shadows across valleys and the road. Saves ~a draw call per visible terrain
## chunk per shadow split.
func _terrain_shadow_proxy() -> void:
	const S := 3
	var gc := int(ceil(float(gx - 1) / S)) + 1
	# separable min filter: rows first (window +-S around each coarse x), then columns
	var rowmin := PackedFloat32Array()
	rowmin.resize(gx * gc)
	for zi in gx:
		for xc in gc:
			var x0 := maxi(xc * S - S, 0)
			var x1 := mini(xc * S + S, gx - 1)
			var m := INF
			for xi in range(x0, x1 + 1):
				m = minf(m, heights[zi * gx + xi])
			rowmin[zi * gc + xc] = m
	var ph := PackedFloat32Array()
	ph.resize(gc * gc)
	for zc in gc:
		var z0 := maxi(zc * S - S, 0)
		var z1 := mini(zc * S + S, gx - 1)
		for xc in gc:
			var m := INF
			for zi in range(z0, z1 + 1):
				m = minf(m, rowmin[zi * gc + xc])
			ph[zc * gc + xc] = m - 0.35
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var half := int(ceil(float(gc - 1) / 2.0))
	for pz in 2:
		for px in 2:
			var xs := px * half
			var zs := pz * half
			var xe := mini(xs + half, gc - 1)
			var ze := mini(zs + half, gc - 1)
			if xs >= xe or zs >= ze:
				continue
			var verts := PackedVector3Array()
			var idx := PackedInt32Array()
			var w := xe - xs + 1
			for zc in range(zs, ze + 1):
				for xc in range(xs, xe + 1):
					var wx := origin.x + minf(xc * S, gx - 1) * GRID
					var wz := origin.y + minf(zc * S, gx - 1) * GRID
					verts.append(Vector3(wx, ph[zc * gc + xc], wz))
			for zc in range(ze - zs):
				for xc in range(xe - xs):
					var a := zc * w + xc
					# skip cells entirely under the sea: nothing there casts onto the track
					if maxf(maxf(verts[a].y, verts[a + 1].y), maxf(verts[a + w].y, verts[a + w + 1].y)) < -2.0:
						continue
					idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
			if idx.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := _add_mesh(am, mat, "TerrainShadow_%d_%d" % [px, pz], true)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _water_mat() -> ShaderMaterial:
	var mat := _shader_mat("res://shaders/water.gdshader")
	mat.set_shader_parameter("sky_color", (th["sky_horizon"] as Color).lerp(th["sky_mid"], 0.4))
	mat.set_shader_parameter("calm_center", def.get("island_center", Vector2.ZERO))
	mat.set_shader_parameter("calm_radius", float(def.get("island_radius", 0.0)))
	if th.get("water_frozen", false):
		mat.set_shader_parameter("shallow_color", Color(0.75, 0.9, 1.0))
		mat.set_shader_parameter("deep_color", Color(0.35, 0.55, 0.8))
		mat.set_shader_parameter("frozen", 1.0)
	elif th["scenery"] == "night":
		mat.set_shader_parameter("shallow_color", Color(0.05, 0.35, 0.45))
		mat.set_shader_parameter("deep_color", Color(0.01, 0.03, 0.12))
		mat.set_shader_parameter("foam_color", Color(0.5, 1.4, 1.6))
		mat.set_shader_parameter("sky_color", Color(0.12, 0.08, 0.3))
		mat.set_shader_parameter("swell", 0.7)
	elif th["scenery"] == "canyon":
		mat.set_shader_parameter("shallow_color", Color(0.36, 0.74, 0.66))
		mat.set_shader_parameter("deep_color", Color(0.08, 0.34, 0.38))
		mat.set_shader_parameter("swell", 0.15)
	else:
		mat.set_shader_parameter("shallow_color", Color(0.32, 0.80, 0.76))
		mat.set_shader_parameter("deep_color", Color(0.05, 0.30, 0.52))
	return mat


func _build_water() -> void:
	if not th["water"]:
		if th["scenery"] == "canyon":
			# desert oasis pond in the lagoon hollow
			var lc: Vector2 = def["lagoon_center"]
			var pm2 := PlaneMesh.new()
			var lr: float = def["lagoon_radius"]
			pm2.size = Vector2(lr * 2.4, lr * 2.4)
			pm2.subdivide_width = 24
			pm2.subdivide_depth = 24
			# water level = lowest point of the rim, so the pond never hangs in the air
			var level := INF
			for k in 32:
				var a := TAU * k / 32.0
				for rr in [lr * 0.95, lr * 1.2, lr * 1.7]:
					level = minf(level, height_at(lc.x + cos(a) * rr, lc.y + sin(a) * rr))
			var oasis := _add_mesh(pm2, _water_mat(), "Oasis", false)
			oasis.position = Vector3(lc.x, level - 0.6, lc.y)
		return
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	pm.subdivide_width = 112
	pm.subdivide_depth = 112
	var mi := _add_mesh(pm, _water_mat(), "Water", false)
	var ic: Vector2 = def["island_center"]
	mi.position = Vector3(ic.x, 0.0, ic.y)


# ------------------------------------------------------------------ scenery helpers

func _density() -> float:
	return [0.25, 0.45, 0.7][clampi(Game.graphics, 0, 2)]


func _foliage_mat(sway := 0.05, translucency := 0.35, emission := 0.0, sway_start := 1.2, rough := 0.82, mute := -1.0) -> ShaderMaterial:
	if mute < 0.0:
		mute = th.get("fol_mute", 0.0)
	var key := "%.3f|%.2f|%.2f|%.2f|%.2f|%.2f" % [sway, translucency, emission, sway_start, rough, mute]
	if _fol_cache.has(key):
		return _fol_cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("translucency", translucency)
	m.set_shader_parameter("emission", emission)
	m.set_shader_parameter("sway_start", sway_start)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("noise_tex", noise_tex)
	m.set_shader_parameter("mute", mute)
	m.set_shader_parameter("vary_a", th.get("fol_a", Vector3.ONE))
	m.set_shader_parameter("vary_b", th.get("fol_b", Vector3.ONE))
	if th["scenery"] == "snow":
		m.set_shader_parameter("top_tint", Vector3(1.05, 1.06, 1.08))
		m.set_shader_parameter("bottom_tint", Vector3(0.6, 0.68, 0.85))
	elif th["scenery"] == "canyon":
		m.set_shader_parameter("top_tint", Vector3(1.12, 1.06, 0.92))
		m.set_shader_parameter("bottom_tint", Vector3(0.7, 0.62, 0.62))
	elif th["scenery"] == "night":
		m.set_shader_parameter("top_tint", Vector3(0.95, 1.0, 1.2))
		m.set_shader_parameter("bottom_tint", Vector3(0.5, 0.45, 0.7))
	_fol_cache[key] = m
	return m


## Scatter copies of a mesh with MultiMesh, bucketed spatially so frustum culling works.
## Options: near (Vector2 min/max distance from the centre line; omit = anywhere on the
## island), h (Vector2 height range), s (Vector2 scale range), sink, tilt, mat, tint
## (brightness / hue jitter), cluster (noise threshold -1..1 for clumping), slope (min
## ground normal.y), shadows, vis (visibility range end), colors (Array of tints).
func _scatter(mesh: Mesh, count: int, o: Dictionary) -> Array[MultiMeshInstance3D]:
	# Ground cover (grass tufts, flowers, reeds) is left out: it cost millions of
	# triangles a frame and made the scene look busy. Larger props are thinned out.
	if not o.get("shadows", true):
		return []
	count = int(count * float(o.get("dens", _density())))
	var near: Vector2 = o.get("near", Vector2(-1, -1))
	var hr: Vector2 = o.get("h", Vector2(-1e9, 1e9))
	var sr: Vector2 = o.get("s", Vector2(1, 1))
	var sink: float = o.get("sink", 0.0)
	var tilt: float = o.get("tilt", 0.0)
	var tint: float = o.get("tint", 0.08)
	var cluster: float = o.get("cluster", -2.0)
	var min_slope: float = o.get("slope", 0.0)
	var palette: Array = o.get("colors", [])
	var min_track: float = o.get("min_track", 18.5)
	var gap: float = o.get("gap", 1.8)   # clearance outside the barrier line
	var ic: Vector2 = def["island_center"]
	var ir: float = def["island_radius"]
	var buckets := {}
	var tries := 0
	var placed := 0
	var max_tries: int = count * int(o.get("tries", 8))
	while placed < count and tries < max_tries:
		tries += 1
		var x: float
		var z: float
		var bkey: int
		if near.x >= 0.0:
			var i := rng.randi_range(0, td.n - 1)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var off := rng.randf_range(near.x, near.y)
			if off < td.hw[i] + TrackData.SHOULDER + gap:
				continue
			var p := td.pts[i] + Vector3(td.right[i].x, 0, td.right[i].z).normalized() * side * off
			x = p.x
			z = p.z
			bkey = i / 160
			# another part of the track may be closer than this sample
			if track_dist_at(x, z) < td.hw[i] + TrackData.SHOULDER - 1.0:
				continue
		else:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * (ir + 60.0)
			x = ic.x + cos(a) * r
			z = ic.y + sin(a) * r
			bkey = 1000 + int(floor((x - origin.x) / 220.0)) * 64 + int(floor((z - origin.y) / 220.0))
		if near.x < 0.0 and track_dist_at(x, z) < min_track:
			continue
		var h := height_at(x, z)
		if h < hr.x or h > hr.y:
			continue
		if cluster > -2.0 and clump.get_noise_2d(x, z) < cluster:
			continue
		if min_slope > 0.0 and slope_at(x, z) < min_slope:
			continue
		if o.has("slope_max") and slope_at(x, z) > float(o["slope_max"]):
			continue
		var s := rng.randf_range(sr.x, sr.y)
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if tilt > 0.0:
			b = Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, tilt)) * b
		b = b.scaled(Vector3(s, s * rng.randf_range(0.9, 1.12), s))
		var col := Color.WHITE
		if not palette.is_empty():
			col = palette[rng.randi() % palette.size()]
		var br := 1.0 + rng.randf_range(-tint, tint)
		col = Color(col.r * br * (1.0 + rng.randf_range(-tint, tint) * 0.5), col.g * br, col.b * br * (1.0 + rng.randf_range(-tint, tint) * 0.5))
		if not buckets.has(bkey):
			buckets[bkey] = [[], []]
		buckets[bkey][0].append(Transform3D(b, Vector3(x, h - sink * s, z)))
		buckets[bkey][1].append(col)
		placed += 1
	var out: Array[MultiMeshInstance3D] = []
	for key in buckets:
		var xf: Array = buckets[key][0]
		var cl: Array = buckets[key][1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = xf.size()
		for k in xf.size():
			mm.set_instance_transform(k, xf[k])
			mm.set_instance_color(k, cl[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if o.has("mat"):
			mmi.material_override = o["mat"]
		# only Ultra lets scattered props cast shadows; shadow passes doubled the cost
		if not o.get("shadows", true) or Game.graphics < 2:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = minf(float(o.get("vis", 300.0)), 300.0)
		mmi.visibility_range_end_margin = 20.0
		root.add_child(mmi)
		out.append(mmi)
		scatter_count += xf.size()
	return out


## Place instances at explicit transforms (one MultiMesh).
func _multi(mesh: Mesh, xforms: Array, colors: Array, mat: Material, shadows := true, custom := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not custom
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		var c: Color = colors[k] if k < colors.size() else Color.WHITE
		if custom:
			mm.set_instance_custom_data(k, c)
		else:
			mm.set_instance_color(k, c)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if mat:
		mmi.material_override = mat
	if not shadows or Game.graphics < 2:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 320.0
	mmi.visibility_range_end_margin = 20.0
	root.add_child(mmi)
	scatter_count += xforms.size()
	return mmi


func _vmat(rough := 0.7, cull_off := false, clearcoat := 0.0) -> StandardMaterial3D:
	# Matte world: painted props read as soft satin, never glossy or wet. Gloss requests
	# are softened into a slightly lower roughness instead of a mirror-like clearcoat.
	rough = maxf(rough, 0.55) - clearcoat * 0.05
	return U.vcol_mat(snappedf(rough, 0.01), cull_off)


func _grass_mat(emission := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grass.gdshader")
	m.set_shader_parameter("emission", emission)
	# dry straw tips on daytime tufts only (neon night grass keeps its colour; snow tufts less)
	m.set_shader_parameter("dry_tips", 0.0 if emission > 0.0 or th["scenery"] == "night" else (0.2 if th["scenery"] == "snow" else 0.35))
	return m


func _label(text: String, size: int, px: float, col: Color, outline: Color, pos: Vector3, rot_y: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	lbl.font_size = size
	lbl.pixel_size = px
	lbl.outline_size = int(size * 0.16)
	lbl.modulate = col
	lbl.outline_modulate = outline
	lbl.position = pos
	lbl.rotation.y = rot_y
	return lbl


## Horizontal frame at a track sample: x = flat right, z = flat forward.
func _flat_frame(i: int) -> Basis:
	i = td.widx(i)
	var f := Vector3(td.fwd[i].x, 0, td.fwd[i].z).normalized()
	var r := f.cross(Vector3.UP).normalized()
	return Basis(r, Vector3.UP, -f)


func _ground_beside(i: int, lat: float) -> Vector3:
	var p := td.point_at(i, lat)
	var outside := absf(lat) > td.hw[td.widx(i)] + TrackData.SHOULDER + 2.0
	if outside:
		p.y = height_at(p.x, p.z)
	return p


# ------------------------------------------------------------------ scenery per theme

func _build_scenery() -> void:
	clump.seed = def.get("seed", 1) + 5
	clump.frequency = 0.018
	match th["scenery"]:
		"canyon":
			_scenery_canyon()
		"snow":
			_scenery_snow()
		"night":
			_scenery_night()
		_:
			_scenery_tropical()
	_build_grandstand()
	_build_chevrons()
	_build_bunting()
	_build_billboards()
	_build_tyre_walls()
	_build_fences()
	_build_flags()
	_build_spectators()
	_build_pits()
	_build_arches()
	if th["scenery"] != "night":
		_build_street_lamps()
	var bd = BACKDROP.new()
	bd.build(root, th, def["island_center"], noise_tex, def.get("seed", 1))


func _scenery_tropical() -> void:
	var fol := _foliage_mat(0.045, 0.4)
	var palm_mat := _foliage_mat(0.06, 0.45, 0.0, 2.5)
	var grass_m := _grass_mat()
	var palms := [P.palm(1, 7.5, 1.6), P.palm(2, 9.0, 2.4), P.palm(3, 6.2, 0.9, Color(0.6, 0.9, 0.3), Color(0.15, 0.55, 0.2))]
	for k in palms.size():
		_scatter(palms[k], 60, {"h": Vector2(0.3, 5.0), "s": Vector2(0.8, 1.25), "mat": palm_mat, "min_track": 22.0})
		if k < 2:   # two roadside palm sets are plenty (each set is ~10 draw buckets)
			_scatter(palms[k], 28, {"near": Vector2(22.0, 40.0), "h": Vector2(0.5, 9.0), "s": Vector2(0.85, 1.2), "mat": palm_mat})
	var leaf_sets := [[Color(0.42, 0.78, 0.28), Color(0.16, 0.42, 0.16)], [Color(0.55, 0.82, 0.3), Color(0.22, 0.5, 0.18)], [Color(0.3, 0.68, 0.32), Color(0.1, 0.36, 0.2)]]
	for k in 3:
		var ls: Array = leaf_sets[k]
		_scatter(P.broadleaf(10 + k, ls[0], ls[1], Color(0.45, 0.31, 0.2), 3.6 + k * 0.5), 170, {"h": Vector2(3.0, 80.0), "s": Vector2(0.8, 1.5), "mat": fol, "cluster": -0.15, "slope": 0.7, "min_track": 24.0})
		_scatter(P.broadleaf(20 + k, ls[0], ls[1]), 45, {"near": Vector2(22.0, 50.0), "h": Vector2(2.5, 80.0), "s": Vector2(0.9, 1.3), "mat": fol})
	for k in 2:
		_scatter(P.parasol(30 + k, Color(0.48, 0.8, 0.3), Color(0.18, 0.45, 0.18)), 45, {"h": Vector2(2.5, 40.0), "s": Vector2(0.9, 1.3), "mat": fol, "cluster": 0.0, "min_track": 26.0})
	_scatter(P.column_tree(40, Color(0.35, 0.65, 0.3), Color(0.1, 0.35, 0.2)), 60, {"h": Vector2(6.0, 90.0), "s": Vector2(0.8, 1.3), "mat": fol, "cluster": 0.1, "min_track": 26.0})
	_scatter(P.pine(41, Color(0.3, 0.6, 0.35), Color(0.08, 0.3, 0.2)), 200, {"h": Vector2(14.0, 120.0), "s": Vector2(0.9, 1.6), "mat": fol, "slope": 0.68, "min_track": 30.0})
	_scatter(P.rock_cluster(50, Color(0.64, 0.61, 0.57)), 40, {"h": Vector2(-2.0, 120.0), "s": Vector2(0.7, 2.0), "sink": 0.3, "mat": _vmat(0.85), "min_track": 19.0})
	# rocky outcrops on the steeper hillsides
	_scatter(P.rock_cluster(52, Color(0.7, 0.66, 0.6)), 90, {"h": Vector2(4.0, 120.0), "s": Vector2(1.5, 3.5), "sink": 0.6, "mat": _vmat(0.85), "slope_max": 0.9, "min_track": 30.0, "tries": 20})
	_scatter(P.boulder(51, Color(0.66, 0.63, 0.59)), 60, {"h": Vector2(-2.0, 120.0), "s": Vector2(0.6, 2.4), "sink": 0.25, "tilt": 0.3, "mat": _vmat(0.85)})
	var bush_c := [[Color(0.38, 0.72, 0.26), Color(0.14, 0.42, 0.16)], [Color(0.5, 0.78, 0.3), Color(0.2, 0.46, 0.18)]]
	for k in 2:
		_scatter(P.bush(60 + k, bush_c[k][0], bush_c[k][1]), 110, {"near": Vector2(19.0, 48.0), "h": Vector2(0.8, 80.0), "s": Vector2(0.7, 1.5), "mat": fol, "cluster": -0.25, "vis": 450.0})
	for fc in [Color(0.92, 0.36, 0.45), Color(0.95, 0.8, 0.32)]:
		_scatter(P.bush(70, Color(0.36, 0.7, 0.28), Color(0.12, 0.4, 0.16), fc, 14), 40, {"near": Vector2(19.0, 40.0), "h": Vector2(1.0, 80.0), "s": Vector2(0.8, 1.3), "mat": fol, "cluster": 0.0, "vis": 400.0})
	# ground cover: grass everywhere near the road, thick clumps, flowers in drifts
	var grass_a := P.grass(80, Color(0.3, 0.62, 0.2), Color(0.66, 0.9, 0.36))
	var grass_b := P.grass(81, Color(0.36, 0.66, 0.22), Color(0.82, 0.9, 0.42), 11, 0.35, 0.8)
	_scatter(grass_a, 5500, {"near": Vector2(17.0, 42.0), "h": Vector2(1.4, 80.0), "s": Vector2(0.8, 1.5), "mat": grass_m, "shadows": false, "vis": 240.0, "tries": 4})
	_scatter(grass_b, 3500, {"near": Vector2(17.0, 60.0), "h": Vector2(1.6, 80.0), "s": Vector2(0.9, 1.6), "mat": grass_m, "shadows": false, "vis": 240.0, "cluster": -0.1, "tries": 5})
	_scatter(grass_a, 3000, {"h": Vector2(1.8, 60.0), "s": Vector2(1.0, 1.8), "mat": grass_m, "shadows": false, "vis": 200.0, "tries": 4})
	for pal in [[Color(1.0, 0.97, 0.95), Color(1.0, 0.85, 0.2)], [Color(1.0, 0.42, 0.62), Color(1.0, 0.95, 0.5)], [Color(0.62, 0.55, 1.0), Color(1.0, 1.0, 0.9)], [Color(1.0, 0.72, 0.18), Color(0.95, 0.4, 0.1)], [Color(1.0, 0.3, 0.3), Color(1.0, 0.9, 0.4)]]:
		_scatter(P.flower(pal[0], pal[1]), 650, {"near": Vector2(17.5, 36.0), "h": Vector2(1.6, 80.0), "s": Vector2(0.9, 1.5), "mat": grass_m, "shadows": false, "vis": 180.0, "cluster": 0.15, "tries": 10})
	# beach: reeds at the waterline, umbrellas on the sand
	_scatter(P.reeds(82, Color(0.42, 0.55, 0.25), Color(0.85, 0.85, 0.5)), 500, {"h": Vector2(-0.3, 1.3), "s": Vector2(0.8, 1.4), "mat": grass_m, "shadows": false, "vis": 300.0, "cluster": -0.2, "min_track": 20.0})
	_scatter(P.umbrella(), 36, {"h": Vector2(0.5, 1.5), "s": Vector2(0.95, 1.1), "mat": _vmat(0.6, true), "colors": [Color(1.0, 0.3, 0.35), Color(0.2, 0.6, 1.0), Color(1.0, 0.8, 0.2), Color(0.3, 0.85, 0.5)], "min_track": 22.0, "tint": 0.0})
	var huts: Array = [P.hut(Color(0.98, 0.94, 0.86), Color(0.95, 0.45, 0.3)), P.hut(Color(0.96, 0.9, 0.78), Color(0.25, 0.6, 0.85))]
	for k in 2:
		_scatter(huts[k], 7, {"h": Vector2(1.8, 9.0), "s": Vector2(0.9, 1.2), "mat": _vmat(0.7), "slope": 0.92, "min_track": 30.0, "tint": 0.03, "dens": 1.0})
	_build_balloons()
	_build_boats()
	_build_lighthouse()
	_build_islands()


func _scenery_canyon() -> void:
	var rk: Color = th["rock"]
	var fol := _foliage_mat(0.02, 0.2, 0.0, 1.5, 0.75)
	var rock_m := _vmat(0.9)
	for k in 3:
		_scatter(P.spire(100 + k, rk.lightened(0.1), rk.lerp(Color(0.95, 0.75, 0.5), 0.35)), 10, {"h": Vector2(-1.0, 60.0), "s": Vector2(1.0, 2.2), "mat": rock_m, "min_track": 34.0, "slope": 0.8, "dens": 1.0})
	_scatter(P.rock_cluster(110, rk.lightened(0.08)), 110, {"h": Vector2(-3.0, 200.0), "s": Vector2(0.7, 2.6), "sink": 0.3, "mat": rock_m})
	_scatter(P.boulder(111, rk), 110, {"h": Vector2(-3.0, 200.0), "s": Vector2(0.8, 4.0), "sink": 0.3, "tilt": 0.35, "mat": rock_m})
	_scatter(P.boulder(112, rk.lightened(0.15), Vector3(1.6, 0.5, 1.1)), 90, {"near": Vector2(18.5, 45.0), "h": Vector2(-3.0, 200.0), "s": Vector2(0.4, 1.4), "sink": 0.15, "mat": rock_m})
	for k in 3:
		_scatter(P.saguaro(120 + k), 70, {"h": Vector2(-1.0, 200.0), "s": Vector2(0.8, 1.4), "mat": fol, "slope": 0.85, "min_track": 20.0})
	_scatter(P.saguaro(124), 55, {"near": Vector2(20.0, 45.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.9, 1.3), "mat": fol})
	_scatter(P.barrel_cactus(130), 80, {"near": Vector2(18.5, 50.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.7, 1.4), "mat": fol, "cluster": -0.1, "vis": 350.0})
	_scatter(P.barrel_cactus(131), 50, {"near": Vector2(18.5, 50.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.7, 1.4), "mat": fol, "cluster": -0.1, "vis": 350.0})
	_scatter(P.pad_cactus(132), 80, {"near": Vector2(18.5, 60.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.8, 1.5), "mat": fol, "cluster": 0.0, "vis": 350.0})
	_scatter(P.desert_shrub(140), 260, {"near": Vector2(18.5, 70.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.6, 1.4), "mat": fol, "vis": 350.0})
	_scatter(P.desert_shrub(141, Color(0.72, 0.6, 0.4)), 170, {"h": Vector2(-1.0, 200.0), "s": Vector2(0.7, 1.6), "mat": fol, "vis": 350.0})
	var dry := P.grass(150, Color(0.72, 0.55, 0.3), Color(0.98, 0.85, 0.55), 10, 0.3, 0.7)
	_scatter(dry, 4500, {"near": Vector2(17.0, 55.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.8, 1.6), "mat": _grass_mat(), "shadows": false, "vis": 220.0, "cluster": 0.05, "tries": 6})
	# oasis: palms and reeds round the pond
	var lc: Vector2 = def["lagoon_center"]
	var lr: float = def["lagoon_radius"]
	var pxf: Array = []
	var pcol: Array = []
	var rx: Array = []
	var rc: Array = []
	var palm := P.palm(160, 8.0, 1.8)
	for k in 22:
		var a := TAU * k / 22.0 + rng.randf_range(-0.1, 0.1)
		var rr := lr * rng.randf_range(0.95, 1.25)
		var x := lc.x + cos(a) * rr
		var z := lc.y + sin(a) * rr
		if track_dist_at(x, z) < 24.0:
			continue
		var s := rng.randf_range(0.8, 1.2)
		pxf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, height_at(x, z), z)))
		pcol.append(Color(1, 1, 1))
	for k in 160:
		var a := rng.randf() * TAU
		var rr := lr * rng.randf_range(0.7, 0.95)
		var x := lc.x + cos(a) * rr
		var z := lc.y + sin(a) * rr
		var s := rng.randf_range(0.8, 1.4)
		rx.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, height_at(x, z), z)))
		rc.append(Color(1, 1, 1))
	_multi(palm, pxf, pcol, _foliage_mat(0.05, 0.4, 0.0, 2.5))
	_multi(P.reeds(161, Color(0.35, 0.55, 0.25), Color(0.75, 0.85, 0.4)), rx, rc, _grass_mat(), false)
	# ranch windmills on the plain
	var wm := P.windmill()
	var wx: Array = []
	for k in 3:
		for t in 30:
			var a := rng.randf() * TAU
			var r := rng.randf_range(60.0, 300.0)
			var ic: Vector2 = def["island_center"]
			var x := ic.x + cos(a) * r
			var z := ic.y + sin(a) * r
			if track_dist_at(x, z) > 40.0 and slope_at(x, z) > 0.95:
				wx.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, height_at(x, z), z)))
				break
	_multi(wm, wx, [], _vmat(0.5))
	_build_balloons()
	_build_rock_arch()


func _scenery_snow() -> void:
	var fol := _foliage_mat(0.03, 0.25, 0.0, 2.0)
	var pines := [P.pine(200, Color(0.2, 0.5, 0.38), Color(0.05, 0.25, 0.2), 1.0, 5), P.pine(201, Color(0.25, 0.55, 0.4), Color(0.06, 0.28, 0.22), 1.0, 6), P.pine(202, Color(0.18, 0.45, 0.35), Color(0.04, 0.22, 0.18), 0.0, 5)]
	for k in pines.size():
		var cnt := 300 if k < 2 else 120
		_scatter(pines[k], cnt, {"h": Vector2(-1.0, 200.0), "s": Vector2(0.8, 2.0), "mat": fol, "cluster": -0.35, "slope": 0.66, "min_track": 21.0})
		_scatter(pines[k], 60, {"near": Vector2(20.0, 42.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.9, 1.6), "mat": fol})
	var rock_m := _vmat(0.85)
	_scatter(P.boulder(210, Color(0.5, 0.53, 0.6), Vector3(1.3, 0.75, 1.0), Color(0.96, 0.98, 1.0)), 110, {"h": Vector2(-2.0, 200.0), "s": Vector2(0.7, 3.0), "sink": 0.3, "tilt": 0.3, "mat": rock_m})
	_scatter(P.rock_cluster(211, Color(0.5, 0.53, 0.62)), 60, {"h": Vector2(-2.0, 200.0), "s": Vector2(0.8, 2.2), "sink": 0.3, "mat": rock_m})
	_scatter(P.bush(212, Color(0.92, 0.95, 1.0), Color(0.55, 0.62, 0.72)), 140, {"near": Vector2(18.5, 45.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.6, 1.4), "mat": fol, "vis": 350.0})
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.7, 0.88, 1.0)
	ice.roughness = 0.25
	ice.metallic = 0.1
	ice.rim_enabled = true
	ice.rim = 0.5
	ice.clearcoat_enabled = true
	ice.emission_enabled = true
	ice.emission = Color(0.25, 0.5, 0.8)
	ice.emission_energy_multiplier = 0.4
	_scatter(P.crystal(220), 40, {"near": Vector2(20.0, 60.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.6, 1.4), "sink": 0.3, "mat": ice, "tilt": 0.2})
	_scatter(P.grass(230, Color(0.55, 0.6, 0.45), Color(0.9, 0.92, 0.85), 8, 0.25, 0.5), 1500, {"near": Vector2(17.0, 40.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.8, 1.3), "mat": _grass_mat(), "shadows": false, "vis": 180.0, "cluster": 0.2, "tries": 8})
	_scatter(P.snowman(), 10, {"near": Vector2(19.0, 28.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.9, 1.15), "mat": _vmat(0.5), "slope": 0.9, "tint": 0.0, "dens": 1.0})
	_scatter(P.cabin(Color(0.6, 0.38, 0.22), Color(0.55, 0.15, 0.15)), 8, {"h": Vector2(1.0, 60.0), "s": Vector2(0.9, 1.1), "mat": _vmat(0.75), "slope": 0.93, "min_track": 32.0, "tint": 0.05, "dens": 1.0})
	_build_islands()


func _scenery_night() -> void:
	var crystal_m := _crystal_mat()
	_scatter(P.crystal(300), 120, {"h": Vector2(-3.0, 200.0), "s": Vector2(0.8, 2.6), "sink": 0.5, "tilt": 0.25, "mat": crystal_m, "shadows": false})
	_scatter(P.crystal(301), 70, {"near": Vector2(18.5, 34.0), "h": Vector2(-3.0, 200.0), "s": Vector2(0.6, 1.4), "sink": 0.3, "tilt": 0.2, "mat": crystal_m, "shadows": false})
	var fol := _foliage_mat(0.04, 0.3, 0.0, 1.5)
	_scatter(P.pine(310, Color(0.15, 0.35, 0.4), Color(0.04, 0.12, 0.18)), 220, {"h": Vector2(1.0, 200.0), "s": Vector2(0.9, 1.7), "mat": fol, "cluster": -0.2, "slope": 0.7, "min_track": 24.0})
	_scatter(P.palm(311, 7.0, 1.4, Color(0.2, 0.55, 0.55), Color(0.05, 0.2, 0.3)), 70, {"h": Vector2(0.4, 6.0), "s": Vector2(0.8, 1.2), "mat": _foliage_mat(0.06, 0.4, 0.0, 2.5), "min_track": 22.0})
	_scatter(P.boulder(320, Color(0.23, 0.21, 0.33)), 100, {"h": Vector2(-2.0, 200.0), "s": Vector2(0.8, 2.6), "sink": 0.3, "tilt": 0.3, "mat": _vmat(0.6)})
	# bioluminescent ground plants and glowing flowers
	var glow_grass := _grass_mat(0.6)
	_scatter(P.grass(330, Color(0.05, 0.25, 0.3), Color(0.25, 0.95, 0.9), 9, 0.3, 0.6), 3500, {"near": Vector2(17.0, 45.0), "h": Vector2(-1.0, 200.0), "s": Vector2(0.8, 1.5), "mat": glow_grass, "shadows": false, "vis": 220.0, "cluster": -0.1, "tries": 5})
	for pal in [[Color(1.0, 0.3, 0.85), Color(1.0, 0.9, 1.0)], [Color(0.3, 0.9, 1.0), Color(1.0, 1.0, 1.0)], [Color(0.7, 0.45, 1.0), Color(1.0, 0.8, 1.0)]]:
		_scatter(P.flower(pal[0], pal[1]), 600, {"near": Vector2(17.5, 36.0), "h": Vector2(-1.0, 200.0), "s": Vector2(1.0, 1.7), "mat": _grass_mat(1.4), "shadows": false, "vis": 200.0, "cluster": 0.1, "tries": 10})
	_build_lamps()
	_build_lighthouse()
	_build_islands()
	_build_boats()
	_build_buoys()


func _crystal_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.45, 0.75, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.35, 0.75, 1.0)
	m.emission_energy_multiplier = 2.2
	m.roughness = 0.15
	m.metallic = 0.3
	m.rim_enabled = true
	m.rim = 0.6
	return m


func _build_lamps() -> void:
	var post := MB.new()
	var heads := MB.new()
	var heads_b := MB.new()
	var i := 0
	var k := 0
	var arm_len := 2.4
	var sculpted: bool = P._has("lamp_arm") and P._has("lamp_head")
	var post_c := Color(0.16, 0.16, 0.24)
	while i < td.n:
		for side in [-1.0, 1.0]:
			var p := td.point_at(i, side * (td.hw[i] + TrackData.SHOULDER + 1.8))
			var r := Vector3(td.right[i].x, 0, td.right[i].z).normalized()
			var f := Vector3(td.fwd[i].x, 0, td.fwd[i].z).normalized()
			var target := heads if k % 2 == 0 else heads_b
			if sculpted:
				# rounded pole, curved arm and a soft housing (heads glow in their own mesh)
				var out: Vector3 = -r * side
				var arm_b := Basis(out, Vector3.UP, out.cross(Vector3.UP))
				P.setpiece_into(post, "lamp_pole", [post_c, post_c.lightened(0.2)], Transform3D(Basis().scaled(Vector3(1, 7.3, 1)), p - Vector3(0, 0.3, 0)))
				P.setpiece_into(post, "lamp_arm", [post_c], Transform3D(arm_b, p + Vector3(0, 7.0, 0)))
				P.setpiece_into(target, "lamp_head", [Color.WHITE, Color.WHITE], Transform3D(arm_b, p + Vector3(0, 7.0, 0)), 0.0, 0.0)
			else:
				_box(post, p + Vector3(0, 3.5, 0), r * 0.14, Vector3(0, 3.6, 0), f * 0.14, lin(post_c))
				var arm_end: Vector3 = p + Vector3(0, 7.0, 0) - r * side * arm_len
				_box(post, (p + Vector3(0, 7.0, 0) + arm_end) * 0.5, r * arm_len * 0.5, Vector3(0, 0.08, 0), f * 0.08, lin(post_c))
				_box(target, arm_end - Vector3(0, 0.12, 0), r * 0.5, Vector3(0, 0.1, 0), f * 0.22, Color.WHITE)
		if k % 3 == 0 and Game.graphics >= 1:
			var l := OmniLight3D.new()
			l.light_color = Color(0.4, 0.9, 1.0) if k % 2 == 0 else Color(1.0, 0.45, 0.9)
			l.light_energy = 2.5
			l.omni_range = 18.0
			l.position = td.point_at(i, 0.0) + Vector3(0, 6.0, 0)
			root.add_child(l)
		i += 40
		k += 1
	_add_mesh(post.commit(), _vmat(0.35), "LampPosts", true)
	_add_mesh(heads.commit(), U.emissive(Color(0.3, 1.0, 0.95), 6.0), "LampHeadsA", false)
	_add_mesh(heads_b.commit(), U.emissive(Color(1.0, 0.35, 0.85), 6.0), "LampHeadsB", false)


## Day tracks: a sparse row of galvanised lamp arms along the straights. They are a
## familiar-size object beside the road, so the far mesas / peaks read as huge, and
## the metal picks up sharp glints. One merged mesh: a handful of draw calls at most.
func _build_street_lamps() -> void:
	var mb := MB.new()
	var metal := lin(Color(0.62, 0.64, 0.68))
	var head := lin(Color(0.9, 0.9, 0.86))
	var sculpted: bool = P._has("lamp_arm") and P._has("lamp_head")
	var i := 180
	var k := 0
	while i < td.n - 140:
		var straight := true
		for d in range(-8, 9, 4):
			if absf(td.curv[td.widx(i + d)]) > 0.006:
				straight = false
		if not straight:
			i += 10
			continue
		var side := -1.0 if k % 2 == 0 else 1.0
		var lat := side * (td.hw[i] + TrackData.SHOULDER + 2.3)
		var p := td.point_at(i, lat)
		if track_dist_at(p.x, p.z) < td.hw[i] + TrackData.SHOULDER + 1.0:
			i += 10
			continue
		var r := Vector3(td.right[i].x, 0, td.right[i].z).normalized()
		var f := Vector3(td.fwd[i].x, 0, td.fwd[i].z).normalized()
		var g := minf(height_at(p.x, p.z), p.y) - 0.5
		var top := td.pts[i].y + 7.2
		if sculpted:
			# rounded pole to the ground, curved arm and a soft lamp housing with a pale lens
			var out: Vector3 = -r * side
			var arm_b := Basis(out, Vector3.UP, out.cross(Vector3.UP))
			var tp := Vector3(p.x, top, p.z)
			P.setpiece_into(mb, "lamp_pole", [Color(0.62, 0.64, 0.68), Color(0.5, 0.52, 0.56)], Transform3D(Basis().scaled(Vector3(1, top - g, 1)), Vector3(p.x, g, p.z)))
			P.setpiece_into(mb, "lamp_arm", [Color(0.62, 0.64, 0.68)], Transform3D(arm_b, tp))
			P.setpiece_into(mb, "lamp_head", [Color(0.7, 0.72, 0.76), Color(0.95, 0.95, 0.88)], Transform3D(arm_b, tp))
		else:
			var hh := (top - g) * 0.5
			_box(mb, Vector3(p.x, g + hh, p.z), r * 0.13, Vector3(0, hh, 0), f * 0.13, metal)
			var arm_end := Vector3(p.x, top, p.z) - r * side * 2.6
			_box(mb, (Vector3(p.x, top, p.z) + arm_end) * 0.5, r * 1.3, Vector3(0, 0.07, 0), f * 0.07, metal)
			_box(mb, arm_end - Vector3(0, 0.14, 0), r * 0.45, Vector3(0, 0.09, 0), f * 0.2, head)
		k += 1
		i += 75
	if k == 0:
		return
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.6
	m.roughness = 0.5
	_add_mesh(mb.commit(), m, "StreetLamps", true)


## Axis-aligned-ish box from centre and three half-axis vectors.
func _box(mb: MB, c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, col: Color) -> void:
	var nx := ax.normalized()
	var ny := ay.normalized()
	var nz := az.normalized()
	mb.flat_quad(c + ax - ay - az, c + ax + ay - az, c + ax + ay + az, c + ax - ay + az, nx, col)
	mb.flat_quad(c - ax - ay - az, c - ax - ay + az, c - ax + ay + az, c - ax + ay - az, -nx, col)
	mb.flat_quad(c - ax + ay - az, c - ax + ay + az, c + ax + ay + az, c + ax + ay - az, ny, col)
	mb.flat_quad(c - ax - ay - az, c + ax - ay - az, c + ax - ay + az, c - ax - ay + az, -ny, col)
	mb.flat_quad(c - ax - ay + az, c + ax - ay + az, c + ax + ay + az, c - ax + ay + az, nz, col)
	mb.flat_quad(c - ax - ay - az, c - ax + ay - az, c + ax + ay - az, c + ax - ay - az, -nz, col)


func _build_buoys() -> void:
	var ic: Vector2 = def["island_center"]
	var ir: float = def["island_radius"]
	var xf: Array = []
	var cols: Array = []
	for k in 90:
		var a := rng.randf() * TAU
		var r := rng.randf_range(ir - 40.0, ir + 260.0)
		var x := ic.x + cos(a) * r
		var z := ic.y + sin(a) * r
		if height_at(x, z) > -2.0:
			continue
		xf.append(Transform3D(Basis(), Vector3(x, 0.2, z)))
		cols.append(Color(0.3, 1.0, 0.95) if k % 2 == 0 else Color(1.0, 0.4, 0.9))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/glow_instance.gdshader")
	_multi(U.sphere(0.6, 10, 6), xf, cols, m, false)


func _build_billboards() -> void:
	# Made-up sponsor boards along the straights.
	var brands := [["ZOOMBERRY", Color(0.95, 0.2, 0.45)], ["TURBO TOAST", Color(1.0, 0.6, 0.1)], ["BLIPCOLA", Color(0.1, 0.55, 1.0)],
		["NOODLE NITRO", Color(0.3, 0.8, 0.3)], ["SKYWHALE AIR", Color(0.45, 0.3, 0.95)], ["COMET SOCKS", Color(0.1, 0.75, 0.75)]]
	var placed := 0
	var i := 60
	var night: bool = th["scenery"] == "night"
	var frame_m := U.mat(Color(0.92, 0.93, 0.96), 0.3, 0.6)
	var frame_bar := P.rounded_box(Vector3(11.5, 0.25, 0.55), 0.11, 12, 6)
	var stripe := P.rounded_box(Vector3(11.0, 0.35, 0.45), 0.12, 12, 6)
	# sculpted frame (rounded rails, posts, legs with feet, stripe) as one mesh, shared
	var frame: ArrayMesh = P.setpiece("billboard_frame", [Color(0.92, 0.93, 0.96), Color(1, 1, 1), Color(0.35, 0.36, 0.4)])
	var board_mesh := P.rounded_box(Vector3(11.0, 3.0, 0.4), 0.18)
	while i < td.n - 40 and placed < 10:
		if absf(td.curv[i]) < 0.004:
			var side := -1.0 if placed % 2 == 0 else 1.0
			var p := td.point_at(i, side * (td.hw[i] + TrackData.SHOULDER + 4.0))
			var b: Array = brands[placed % brands.size()]
			var holder := Node3D.new()
			root.add_child(holder)
			holder.global_position = p
			holder.look_at(p - td.right[i] * side, Vector3.UP)
			var col: Color = b[1]
			var board := U.mesh_node(board_mesh, U.emissive(col, 1.6) if night else U.mat(col, 0.35, 0.0, 0.6), Vector3(0, 3.6, 0))
			holder.add_child(board)
			if frame:
				var fm := U.mesh_node(frame, _vmat(0.45))
				holder.add_child(fm)
			else:
				holder.add_child(U.mesh_node(frame_bar, frame_m, Vector3(0, 5.2, 0)))
				holder.add_child(U.mesh_node(frame_bar, frame_m, Vector3(0, 2.0, 0)))
				holder.add_child(U.mesh_node(stripe, U.mat(Color(1, 1, 1), 0.4), Vector3(0, 2.4, 0)))
				for lx in [-4.5, 4.5]:
					holder.add_child(U.mesh_node(U.cyl(0.15, 0.15, 3.0, 8), frame_m, Vector3(lx, 1.0, 0)))
			holder.add_child(_label(b[0], 160, 0.012, Color.WHITE, col.darkened(0.6), Vector3(0, 3.75, -0.25), PI))
			holder.add_child(_label(b[0], 160, 0.012, Color.WHITE, col.darkened(0.6), Vector3(0, 3.75, 0.25), 0.0))
			placed += 1
			i += 140
		else:
			i += 10


# ------------------------------------------------------------------ track-side dressing

## Tyre walls behind the barrier on the outside of tight corners.
func _build_tyre_walls() -> void:
	var xf: Array = []
	var cols: Array = []
	var i := 30
	var n := 0
	while i < td.n - 30:
		var c := td.curv[i]
		if absf(c) > 0.021:
			var side := -1.0 if c > 0.0 else 1.0   # same side as the chevron boards
			var lat := side * (td.hw[i] + TrackData.SHOULDER + 1.5)
			var p := td.point_at(i, lat)
			p.y = minf(p.y, td.pts[i].y + absf(lat) * 0.3) - 0.15
			xf.append(Transform3D(Basis(Vector3.UP, float(n) * 1.7), p))
			cols.append(Color(1, 1, 1) if n % 2 == 0 else Color(0.95, 0.2, 0.25))
			n += 1
			i += 1
		else:
			i += 3
	if xf.is_empty():
		return
	var mmi := _multi(P.tyre_stack(4), xf, cols, _vmat(0.78))
	mmi.name = "TyreWalls"


## Catch fences along the start / finish straight.
func _build_fences() -> void:
	if th["scenery"] == "night":
		return
	var mb := MB.new()
	var posts := MB.new()
	var post_c := lin(Color(0.7, 0.72, 0.76))
	for side in [-1.0, 1.0]:
		var prev: Array[int] = []
		var along := 0.0
		for k in range(-150, 150, 2):
			var i := td.widx(k)
			# leave the grandstand side open so the crowd stays visible
			if side < 0.0 and k > 15 and k < 78:
				prev = []
				continue
			var lat: float = side * (td.hw[i] + TrackData.SHOULDER + 1.6)
			var p := td.point_at(i, lat)
			p.y -= 0.3
			var nrm: Vector3 = -Vector3(td.right[i].x, 0, td.right[i].z).normalized() * side
			var a := mb.add(p, nrm, Vector2(along, 0.0))
			var b := mb.add(p + Vector3.UP * 3.4, nrm, Vector2(along, 3.4))
			if not prev.is_empty():
				mb.quad(prev[0], a, b, prev[1])
			prev = [a, b]
			if k % 4 == 0:
				var r := Vector3(td.right[i].x, 0, td.right[i].z).normalized()
				var f := Vector3(td.fwd[i].x, 0, td.fwd[i].z).normalized()
				_box(posts, p + Vector3(0, 1.75, 0) - r * side * 0.12, r * 0.07, Vector3(0, 1.75, 0), f * 0.07, post_c)
			along += 2.0
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fence.gdshader")
	m.set_shader_parameter("band_color", th["barrier_b"])
	_add_mesh(mb.commit(), m, "CatchFence", true)
	# galvanised posts: small sharp glints (metal), not plain grey plastic
	var pm := StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.metallic = 0.7
	pm.roughness = 0.32
	_add_mesh(posts.commit(), pm, "FencePosts", true)


## Feather flags in clusters at corner exits and around the start.
func _build_flags() -> void:
	var xf: Array = []
	var cols: Array = []
	var palette := [Color(1.0, 0.25, 0.3), Color(1.0, 0.8, 0.15), Color(0.15, 0.6, 1.0), Color(0.3, 0.9, 0.45), Color(1.0, 0.5, 0.85), Color(1.0, 1.0, 1.0)]
	var last := -1000
	var i := 20
	while i < td.n - 10:
		var near_start := i < 40 or i > td.n - 60
		if (absf(td.curv[i]) > 0.02 and i - last > 70) or (near_start and i - last > 18):
			last = i
			var side := -1.0 if td.curv[i] > 0.0 else 1.0
			if near_start:
				side = 1.0
			for f in 4:
				var ii := i + f * 4
				var lat := side * (td.hw[td.widx(ii)] + TrackData.SHOULDER + 3.0 + rng.randf_range(0.0, 1.5))
				var p := _ground_beside(ii, lat)
				if absf(lat) < td.hw[td.widx(ii)] + TrackData.SHOULDER + 2.5:
					continue
				p.y = height_at(p.x, p.z)
				var face := -Vector3(td.right[td.widx(ii)].x, 0, td.right[td.widx(ii)].z).normalized() * side
				var b := Basis(Vector3.UP, atan2(face.x, face.z) + PI * 0.5 + rng.randf_range(-0.4, 0.4))
				xf.append(Transform3D(b, p))
				cols.append(lin(palette[rng.randi() % palette.size()]))
		i += 4
	var m := _foliage_mat(0.08, 0.5, 0.25 if th["scenery"] == "night" else 0.0, 1.0, 0.6, 0.1)
	_multi(P.feather_flag(), xf, cols, m)


## Groups of standing, cheering fans behind the barriers at the big corners.
func _build_spectators() -> void:
	var spots: Array[int] = []
	var cand: Array = []
	for i in range(40, td.n - 40, 6):
		cand.append([absf(td.curv[i]), i])
	cand.sort_custom(func(a, b): return a[0] > b[0])
	for cd in cand:
		var ok := true
		for s in spots:
			if absi(s - int(cd[1])) < 140:
				ok = false
		if ok:
			spots.append(int(cd[1]))
		if spots.size() >= 6:
			break
	var xf: Array = []
	var cols: Array = []
	var tents_xf: Array = []
	var palette := [Color(1, 0.35, 0.35), Color(1, 0.8, 0.2), Color(0.35, 0.75, 1), Color(0.55, 1, 0.5), Color(1, 0.55, 0.9), Color(0.75, 0.55, 1), Color(1, 0.6, 0.25), Color(0.95, 0.95, 0.95)]
	for s in spots:
		var side := -1.0 if td.curv[s] > 0.0 else 1.0
		for k in 34:
			var ii := s + rng.randi_range(-14, 14)
			var lat := side * (td.hw[td.widx(ii)] + TrackData.SHOULDER + rng.randf_range(4.0, 8.5))
			var p := td.point_at(ii, lat)
			p.y = height_at(p.x, p.z)
			if track_dist_at(p.x, p.z) < td.hw[td.widx(ii)] + TrackData.SHOULDER + 3.0:
				continue
			var face := -Vector3(td.right[td.widx(ii)].x, 0, td.right[td.widx(ii)].z).normalized() * side
			var yaw := atan2(face.x, face.z) + rng.randf_range(-0.5, 0.5)
			var sc := rng.randf_range(0.9, 1.1)
			xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), p))
			cols.append(lin(palette[rng.randi() % palette.size()]))
		var tp := td.point_at(s + 16, side * (td.hw[td.widx(s + 16)] + TrackData.SHOULDER + 11.0))
		tp.y = height_at(tp.x, tp.z)
		tents_xf.append(Transform3D(_flat_frame(s + 16), tp))
	var crowd_mat := ShaderMaterial.new()
	crowd_mat.shader = load("res://shaders/spectator.gdshader")
	# several fan poses (cheer, wave, clap, pennant, sign, fist pump), dealt out in turn
	var nv: int = P.spectator_variants()
	for v in nv:
		var vx: Array = []
		var vc: Array = []
		for k in range(v, xf.size(), nv):
			vx.append(xf[k])
			vc.append(cols[k])
		if not vx.is_empty():
			var mmi := _multi(P.spectator(v), vx, vc, crowd_mat, false, true)
			mmi.visibility_range_end = 240.0
	var tent_cols := [Color(1.0, 0.3, 0.3), Color(0.2, 0.6, 1.0), Color(1.0, 0.75, 0.15)]
	for k in tents_xf.size():
		_multi(P.tent(tent_cols[k % 3]), [tents_xf[k]], [Color.WHITE], _vmat(0.6))


## Pit garages along the start straight, opposite the grandstand.
func _build_pits() -> void:
	var n := 8
	var w := 7.0
	var depth := 8.0
	var hgt := 5.0
	var door_cols := [Color(1.0, 0.3, 0.3), Color(0.2, 0.6, 1.0), Color(1.0, 0.8, 0.2), Color(0.35, 0.85, 0.45), Color(0.75, 0.45, 1.0), Color(1.0, 0.55, 0.2)]
	if P._has("pit_bay"):
		# sculpted bays (bevelled box, slatted roller door, glass band, fascia): one mesh
		var bays := MB.new()
		for g in n:
			var i := td.widx(-26 + g * 7)
			var bas := _flat_frame(i)
			var p := td.point_at(i, td.hw[i] + TrackData.SHOULDER + 9.0)
			p.y = minf(p.y, td.pts[i].y) - 0.3
			var dc: Color = door_cols[g % door_cols.size()]
			P.setpiece_into(bays, "pit_bay", [Color(0.92, 0.92, 0.95), dc, Color(0.14, 0.22, 0.34), th["barrier_b"], Color(0.62, 0.64, 0.7), dc.darkened(0.25)],
				Transform3D(Basis(bas.x, Vector3.UP, -bas.z), p))
		_add_mesh(bays.commit(), _vmat(0.5, false, 0.3), "PitGarages", true)
	else:
		var mb := MB.new()
		var doors := MB.new()
		var glass := MB.new()
		var wall := lin(Color(0.92, 0.92, 0.95))
		var pillar := lin(Color(0.62, 0.64, 0.7))
		var trim := lin(th["barrier_b"])
		for g in n:
			var i := td.widx(-26 + g * 7)
			var bas := _flat_frame(i)
			var r := bas.x
			var f := -bas.z
			var lat0 := td.hw[i] + TrackData.SHOULDER + 9.0
			var p := td.point_at(i, lat0)
			p.y = minf(p.y, td.pts[i].y) - 0.3
			var c := p + r * (depth * 0.5) + Vector3(0, hgt * 0.5, 0)
			_box(mb, c, r * (depth * 0.5), Vector3(0, hgt * 0.5, 0), f * (w * 0.5), wall)
			_box(mb, p + r * (depth * 0.5 - 0.6) + Vector3(0, hgt + 0.25, 0), r * (depth * 0.5 + 0.6), Vector3(0, 0.3, 0), f * (w * 0.5), trim)
			_box(mb, p + f * (w * 0.5) + Vector3(0, hgt * 0.5, 0) - r * 0.15, r * 0.25, Vector3(0, hgt * 0.5, 0), f * 0.3, pillar)
			_box(doors, p - r * 0.04 + Vector3(0, 1.65, 0), r * 0.06, Vector3(0, 1.6, 0), f * (w * 0.38), lin(door_cols[g % door_cols.size()]))
			_box(glass, p - r * 0.03 + Vector3(0, 4.05, 0), r * 0.05, Vector3(0, 0.45, 0), f * (w * 0.46), lin(Color(0.12, 0.2, 0.32)))
		_add_mesh(mb.commit(), _vmat(0.5, false, 0.3), "PitGarages", true)
		_add_mesh(doors.commit(), _vmat(0.4, false, 0.5), "PitDoors", true)
		var gm := StandardMaterial3D.new()
		gm.vertex_color_use_as_albedo = true
		gm.roughness = 0.22
		gm.metallic = 0.4
		_add_mesh(glass.commit(), gm, "PitGlass", false)
	var mid := td.widx(-26 + (n - 1) * 7 / 2)
	var sp := td.point_at(mid, td.hw[mid] + TrackData.SHOULDER + 7.6) + Vector3(0, hgt + 0.25, 0)
	sp.y = minf(sp.y, td.pts[mid].y + hgt + 0.25 - 0.3)
	var holder := Node3D.new()
	root.add_child(holder)
	holder.global_position = sp
	holder.basis = _flat_frame(mid) * Basis(Vector3.UP, -PI * 0.5)
	holder.add_child(_label("PIT LANE", 120, 0.01, Color.WHITE, (th["barrier_b"] as Color).darkened(0.5), Vector3.ZERO, 0.0))


## Big inflatable / neon arches over a couple of straights, plus the night hoops.
func _build_arches() -> void:
	var brands := [["FIZZWAVE", Color(1.0, 0.35, 0.2), Color(1.0, 0.85, 0.2)], ["ROCKET RAMEN", Color(0.2, 0.55, 1.0), Color(1.0, 1.0, 1.0)]]
	var night: bool = th["scenery"] == "night"
	var spots: Array[int] = []
	var i := int(td.n * 0.22)
	while i < td.n - 80 and spots.size() < (6 if night else 2):
		var straight := true
		for k in range(-12, 13, 4):
			if absf(td.curv[td.widx(i + k)]) > 0.006:
				straight = false
		if straight:
			var clash := false
			for f in def.get("item_rows", []):
				if absi(int(f * td.n) - i) < 25:
					clash = true
			if not clash:
				spots.append(i)
				i += int(td.n * (0.11 if night else 0.3))
				continue
		i += 7
	var k := 0
	for s in spots:
		var radius := td.hw[s] + TrackData.SHOULDER + 2.6
		var bas := _flat_frame(s)
		var c := td.pts[s]
		var mb := MB.new()
		# inflatable: pinched every few rings into soft pillows, with weighted pods at the feet
		var seg := 28 if night else 42
		var sides := 10 if night else 14
		var tube := 1.15 if not night else 0.45
		var b: Array = brands[k % brands.size()]
		var rows: Array = []
		for a in seg + 1:
			var t := float(a) / seg
			var ang := PI * t
			var centre := c + bas.x * cos(ang) * radius + Vector3.UP * (sin(ang) * radius * 0.92 - 0.6)
			var tangent := (bas.x * -sin(ang) + Vector3.UP * cos(ang)).normalized()
			var nx := (bas.x * cos(ang) + Vector3.UP * sin(ang)).normalized()
			var nz := bas.z
			var ring: Array[int] = []
			var col := lin(b[1] if (a / 2) % 2 == 0 else b[2])
			var rt := tube
			if night:
				col = Color(1, 1, 1)
			else:
				col = lin(b[1] if (a / 3) % 2 == 0 else b[2])
				rt = tube * (0.86 + 0.16 * sin(PI * float(a % 3) / 3.0))
			for sdx in sides + 1:
				var th_a := TAU * sdx / sides
				var nrm := (nx * cos(th_a) + nz * sin(th_a)).normalized()
				ring.append(mb.add(centre + nrm * rt, nrm, Vector2.ZERO, col))
			rows.append(ring)
		for a in seg:
			for sdx in sides:
				mb.quad(rows[a][sdx], rows[a + 1][sdx], rows[a + 1][sdx + 1], rows[a][sdx + 1])
		if not night:
			# soft ballast pods the legs stand in
			var pod := lin(Color(0.24, 0.25, 0.28))
			for sd in [-1.0, 1.0]:
				var pc: Vector3 = c + bas.x * sd * radius + Vector3.UP * 0.05
				var prow: Array = []
				for r in 7:
					var v := PI * r / 6.0
					var ring2: Array[int] = []
					for sdx in 13:
						var h := TAU * sdx / 12.0
						var dn := Vector3(sin(v) * cos(h), cos(v), sin(v) * sin(h))
						var pp := pc + Vector3(dn.x * tube * 1.6, dn.y * tube * 0.7, dn.z * tube * 1.6)
						var nn := Vector3(dn.x / 1.6, dn.y / 0.7, dn.z / 1.6).normalized()
						ring2.append(mb.add(pp, nn, Vector2.ZERO, pod))
					prow.append(ring2)
				for r in 6:
					for sdx in 12:
						mb.quad(prow[r][sdx], prow[r + 1][sdx], prow[r + 1][sdx + 1], prow[r][sdx + 1])
		var mat: Material = _vmat(0.35, false, 0.8)
		if night:
			mat = U.emissive(Color(0.3, 1.0, 0.95) if k % 2 == 0 else Color(1.0, 0.35, 0.85), 4.0)
		_add_mesh(mb.commit(), mat, "Arch%d" % k, true)
		if not night:
			var holder := Node3D.new()
			root.add_child(holder)
			holder.global_position = c + Vector3.UP * (radius * 0.92 - 0.6)
			holder.basis = bas
			for face in [-1.0, 1.0]:
				var lab := _label(b[0], 200, 0.014, Color.WHITE, (b[1] as Color).darkened(0.55), Vector3(0, 0, face * (tube + 0.05)), 0.0 if face > 0 else PI)
				holder.add_child(lab)
		k += 1


func _build_rock_arch() -> void:
	# A natural sandstone arch spanning the track on a straight (desert landmark).
	var best := -1
	var i := int(td.n * 0.5)
	while i < td.n - 60:
		var straight := true
		for k in range(-16, 17, 4):
			if absf(td.curv[td.widx(i + k)]) > 0.005:
				straight = false
		if straight:
			best = i
			break
		i += 9
	if best < 0:
		return
	var radius := td.hw[best] + TrackData.SHOULDER + 6.0
	var bas := _flat_frame(best)
	var c := td.pts[best]
	var rk: Color = th["rock"]
	var m := _shader_mat("res://shaders/terrain.gdshader")
	m.set_shader_parameter("rock_a", lin(rk.lightened(0.12)))
	m.set_shader_parameter("rock_b", lin(rk.darkened(0.2)))
	m.set_shader_parameter("strata", 1.0)
	m.set_shader_parameter("slope_lo", 2.0)
	m.set_shader_parameter("slope_hi", 3.0)
	m.set_shader_parameter("blade", 0.0)
	# sculpted arch (fused boulders, soft shelves, banded strata) modelled for radius 15
	var sculpt: ArrayMesh = P.rock_arch(rk, Transform3D(bas * Basis().scaled(Vector3.ONE * (radius / 15.0)), c))
	if sculpt:
		_add_mesh(sculpt, m, "RockArch", true)
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 16
	for a in seg + 1:
		var t := float(a) / seg
		var ang := PI * t
		var p := c + bas.x * cos(ang) * radius + Vector3.UP * (sin(ang) * radius * 1.05 - 1.0)
		var thick := lerpf(4.2, 2.6, sin(ang))
		var col := rk.lightened(0.1) if a % 3 == 0 else (rk if a % 3 == 1 else rk.lerp(Color(0.95, 0.72, 0.5), 0.3))
		var lm := U.lumpy_sphere(1.0, 0.25, 500 + a, 9, 6)
		var arrays := lm.surface_get_arrays(0)
		var xf := Transform3D(Basis(Vector3.UP, a * 0.7).scaled(Vector3(thick, thick * 0.9, thick * 1.2)), p)
		U.append_colored(st, lm, xf, lin(col))
	# base boulders so the legs sit on the ground
	for s in [-1.0, 1.0]:
		var p2: Vector3 = c + bas.x * s * radius
		U.append_colored(st, U.lumpy_sphere(1.0, 0.3, 560 + int(s), 10, 7), Transform3D(Basis().scaled(Vector3(5.5, 4.0, 6.0)), p2 + Vector3(0, -1.0, 0)), lin(rk.darkened(0.1)))
	_add_mesh(st.commit(), m, "RockArch", true)


func _build_grandstand() -> void:
	var ci := 45
	var b := td.basis_at(ci)
	var fwd := Vector3(b.z.x, 0, b.z.z).normalized() * -1.0
	var right := Vector3(b.x.x, 0, b.x.z).normalized()
	var base_lat := -(td.hw[ci] + TrackData.SHOULDER + 3.0)
	var origin_p := td.pts[ci] + right * base_lat
	var stand := Node3D.new()
	stand.name = "Grandstand"
	# local: +X toward track, -Z along track direction
	stand.transform = Transform3D(Basis(right, Vector3.UP, -fwd), origin_p)
	root.add_child(stand)
	var length := 54.0
	var tiers := 6
	var seat_cols := [Color(0.1, 0.55, 0.95), Color(0.98, 0.98, 0.98)]
	var gs: ArrayMesh = P.setpiece("grandstand", [Color(0.86, 0.86, 0.9), seat_cols[0], seat_cols[1], Color(1.0, 0.45, 0.3),
		Color(0.9, 0.9, 0.95), Color(0.96, 0.96, 0.98), (th["barrier_b"] as Color).lerp(Color(0.86, 0.86, 0.9), 0.35)])
	if gs:
		# one sculpted mesh: bevelled steps, rounded benches, thick roof, pillars, end walls
		var mi := MeshInstance3D.new()
		mi.name = "Stand"
		mi.mesh = gs
		mi.material_override = _vmat(0.6)
		stand.add_child(mi)
	else:
		var concrete := U.mat(Color(0.86, 0.86, 0.9), 0.8)
		for t in tiers:
			var depth := 1.6
			var x := -t * depth - depth * 0.5
			var h := t * 0.9 + 0.5
			stand.add_child(U.mesh_node(U.box(Vector3(depth, h + 4.0, length)), concrete, Vector3(x, h * 0.5 - 2.0, 0)))
			stand.add_child(U.mesh_node(U.box(Vector3(0.5, 0.35, length)), U.mat(seat_cols[t % 2], 0.4, 0.0, 0.5), Vector3(x - 0.3, h + 0.17, 0)))
		var roof_m := U.mat(Color(1.0, 0.45, 0.3), 0.35, 0.0, 0.6)
		stand.add_child(U.mesh_node(U.box(Vector3(12.0, 0.4, length + 2.0)), roof_m, Vector3(-5.5, 9.8, 0), Vector3(0, 0, -0.1)))
		for z in range(-24, 25, 8):
			stand.add_child(U.mesh_node(U.cyl(0.18, 0.18, 9.0, 8), U.mat(Color(0.9, 0.9, 0.95), 0.3, 0.6), Vector3(-10.5, 5.0, z)))
	# crowd (same fans as at the corners: shirt colour per instance)
	var people: Array = []
	var colors: Array = []
	var palette := [Color(1, 0.4, 0.4), Color(1, 0.8, 0.2), Color(0.4, 0.8, 1), Color(0.6, 1, 0.5), Color(1, 0.6, 0.9), Color(0.8, 0.6, 1), Color(1, 0.6, 0.3), Color(0.95, 0.95, 0.95)]
	for t in tiers:
		var x := -t * 1.6 - 0.9
		var h := t * 0.9 + 0.5
		var z := -length * 0.5 + 0.8
		while z < length * 0.5 - 0.8:
			if rng.randf() < 0.7:
				var s := rng.randf_range(0.85, 1.05)
				people.append(Transform3D(Basis(Vector3.UP, PI * 0.5 + rng.randf_range(-0.3, 0.3)).scaled(Vector3(s, s, s)), Vector3(x + rng.randf_range(-0.2, 0.2), h, z)))
				colors.append(lin(palette[rng.randi() % palette.size()]))
			z += rng.randf_range(0.9, 1.2)
	var crowd_mat := ShaderMaterial.new()
	crowd_mat.shader = load("res://shaders/spectator.gdshader")
	var nv: int = P.spectator_variants()
	for v in nv:
		var vx: Array = []
		var vc: Array = []
		for k in range(v, people.size(), nv):
			vx.append(people[k])
			vc.append(colors[k])
		if vx.is_empty():
			continue
		var mmi := _multi(P.spectator(v), vx, vc, crowd_mat, false, true)
		root.remove_child(mmi)
		stand.add_child(mmi)
	# big screen / banner on the roof edge
	var sign := Label3D.new()
	sign.text = String(def.get("name", "Sunset Lagoon")).to_upper()
	sign.font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	sign.font_size = 160
	sign.pixel_size = 0.01
	sign.outline_size = 28
	sign.modulate = Color(1, 1, 1)
	sign.outline_modulate = Color(0.95, 0.35, 0.25)
	sign.position = Vector3(0.9 if gs else 0.6, 9.2, 0)
	sign.rotation = Vector3(0, PI / 2, 0)
	stand.add_child(sign)


func _build_chevrons() -> void:
	# All boards of one direction share one MultiMesh (was one node per board).
	var xfs := {1.0: [], -1.0: []}
	var i := 0
	var last := -100
	while i < td.n:
		var c := td.curv[i]
		if absf(c) > 0.024 and i - last > 9:
			last = i
			var side := -1.0 if c > 0.0 else 1.0   # outside of the turn
			var lat := side * (td.hw[i] + TrackData.SHOULDER + 0.35)
			var p := td.point_at(i, lat) + td.up[i] * 1.0
			# board faces the road
			var face := -td.right[i] * side
			var bb := Basis(face.cross(Vector3.UP).normalized() * -1.0, Vector3.UP, face).orthonormalized()
			(xfs[1.0 if c > 0.0 else -1.0] as Array).append(Transform3D(bb, p))
		i += 1
	for d in [1.0, -1.0]:
		var arr: Array = xfs[d]
		if arr.is_empty():
			continue
		var mmi := _multi(_chevron_mesh(d), arr, [], _vmat(0.5), false)
		mmi.name = "Chevrons"


func _chevron_mesh(dir: float) -> ArrayMesh:
	# Rounded yellow board with two raised dark chevrons and a round post (one surface).
	var y := lin(Color(1.0, 0.82, 0.1))
	var k := lin(Color(0.06, 0.06, 0.08))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	U.append_colored(st, P.rounded_box(Vector3(2.0, 1.1, 0.12), 0.05, 8, 4), Transform3D(Basis(), Vector3(0, 0.55, -0.04)), y)
	var bar := P.rounded_box(Vector3(0.15, 0.52, 0.05), 0.02, 4, 2)
	for c in 2:
		var x0 := (-0.45 + c * 0.6) * dir + 0.08 * dir
		var tip := x0 - 0.3 * dir
		for s in [1.0, -1.0]:
			# upper bar runs from (x0, 0.95) to the tip at 0.55, lower bar mirrors it
			var a := Vector3(x0, 0.55 + 0.4 * s, 0.03)
			var b := Vector3(tip, 0.55, 0.03)
			var yax := (b - a).normalized()
			var b3 := Basis(yax.cross(Vector3.BACK), yax, Vector3.BACK)
			U.append_colored(st, bar, Transform3D(b3, (a + b) * 0.5), k)
	U.append_colored(st, U.cyl(0.06, 0.06, 1.2, 8), Transform3D(Basis(), Vector3(0, -0.5, -0.14)), lin(Color(0.8, 0.8, 0.85)))
	return st.commit()


func _build_balloons() -> void:
	var palettes := [[Color(1.0, 0.3, 0.35), Color(1.0, 0.85, 0.2)], [Color(0.25, 0.6, 1.0), Color(1, 1, 1)],
		[Color(0.6, 0.35, 1.0), Color(0.4, 1.0, 0.8)], [Color(1.0, 0.55, 0.15), Color(1.0, 0.95, 0.8)], [Color(0.3, 0.85, 0.4), Color(1.0, 0.4, 0.7)]]
	var spots := [Vector3(-120, 70, -60), Vector3(60, 85, -150), Vector3(-260, 95, 60), Vector3(40, 60, 120), Vector3(-200, 110, -290)]
	var sculpted: bool = P._has("balloon")
	var env_mat: StandardMaterial3D = U.vcol_mat(0.62).duplicate()
	env_mat.rim_enabled = true
	env_mat.rim = 0.3
	for k in spots.size():
		var bal := Node3D.new()
		bal.name = "Balloon%d" % k
		bal.position = spots[k]
		if sculpted:
			# soft gored envelope, mouth band, ropes and a padded wicker basket in one mesh
			var c1: Color = palettes[k][0]
			var c2: Color = palettes[k][1]
			var e := U.mesh_node(P.setpiece("balloon", [c1, c2, c1.darkened(0.55), Color(0.3, 0.25, 0.2), Color(0.62, 0.44, 0.26), Color(0.42, 0.28, 0.16)]), env_mat)
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bal.add_child(e)
		else:
			var env_mesh := _balloon_mesh(palettes[k][0], palettes[k][1])
			var e := MeshInstance3D.new()
			e.mesh = env_mesh
			bal.add_child(e)
			bal.add_child(U.mesh_node(U.box(Vector3(1.6, 1.2, 1.6)), U.mat(Color(0.6, 0.42, 0.25), 0.9), Vector3(0, -9.5, 0)))
			for c in 4:
				var a := TAU * c / 4.0 + PI / 4
				var top := Vector3(cos(a) * 3.0, -5.6, sin(a) * 3.0)
				var bot := Vector3(cos(a) * 0.75, -8.9, sin(a) * 0.75)
				var rope := U.mesh_node(U.cyl(0.03, 0.03, top.distance_to(bot), 4), U.mat(Color(0.3, 0.25, 0.2), 0.9), (top + bot) * 0.5)
				rope.look_at_from_position((top + bot) * 0.5, top, Vector3(1, 0, 0))
				rope.rotate_object_local(Vector3.RIGHT, PI / 2)
				bal.add_child(rope)
		bal.set_meta("anim", "balloon")
		bal.set_meta("phase", k * 1.7)
		bal.set_meta("base", spots[k])
		root.add_child(bal)
		animated.append(bal)


func _balloon_mesh(c1: Color, c2: Color) -> ArrayMesh:
	var mb := MB.new()
	var gores := 12
	var rings := 14
	var rows: Array = []
	for r in rings + 1:
		var t := float(r) / rings
		var ang := t * PI
		var y := cos(ang) * 6.5
		var rad := sin(ang) * 5.6
		if t > 0.7:
			rad *= lerpf(1.0, 0.25, smoothstep(0.7, 1.0, t))
		var row: Array[int] = []
		rows.append(row)
	# Build gores with hard colour edges: separate vertices per gore.
	for g in gores:
		var col := lin(c1 if g % 2 == 0 else c2)
		var a0 := TAU * g / gores
		var a1 := TAU * (g + 1) / gores
		var prev: Array[int] = []
		for r in rings + 1:
			var t := float(r) / rings
			var ang := t * PI
			var y := cos(ang) * 6.5
			var rad := sin(ang) * 5.6
			if t > 0.7:
				rad *= lerpf(1.0, 0.35, smoothstep(0.7, 1.0, t))
			var n0 := Vector3(cos(a0) * sin(ang), cos(ang), sin(a0) * sin(ang)).normalized()
			var n1 := Vector3(cos(a1) * sin(ang), cos(ang), sin(a1) * sin(ang)).normalized()
			var i0 := mb.add(Vector3(cos(a0) * rad, y, sin(a0) * rad), n0, Vector2(0, t), col)
			var i1 := mb.add(Vector3(cos(a1) * rad, y, sin(a1) * rad), n1, Vector2(1, t), col)
			if not prev.is_empty():
				mb.quad(prev[0], i0, i1, prev[1])
			prev = [i0, i1]
	var m := mb.commit()
	var mat := U.vcol_mat(0.62).duplicate()
	mat.rim_enabled = true
	mat.rim = 0.3
	m.surface_set_material(0, mat)
	return m


func _build_boats() -> void:
	var ic: Vector2 = def["island_center"]
	var ir: float = def["island_radius"]
	var lc: Vector2 = def["lagoon_center"]
	var spots: Array[Vector2] = [lc + Vector2(-20, 10), lc + Vector2(25, -15)]
	for k in 6:
		var a := TAU * k / 6.0 + 0.4
		spots.append(ic + Vector2(cos(a), sin(a)) * (ir + 110.0 + k * 25.0))
	var sail_cols := [Color(1, 1, 1), Color(1.0, 0.45, 0.35), Color(0.35, 0.7, 1.0), Color(1.0, 0.85, 0.3)]
	var meshes := {}
	for k in spots.size():
		var boat := Node3D.new()
		boat.position = Vector3(spots[k].x, 0.0, spots[k].y)
		boat.rotation.y = rng.randf() * TAU
		var sc: Color = sail_cols[k % sail_cols.size()]
		if P._has("boat"):
			# sculpted: rounded hull with a stripe, deck, mast and boom, billowing sail (one mesh)
			var key := k % sail_cols.size()
			if not meshes.has(key):
				var stripe_c: Color = Color(0.2, 0.35, 0.65) if key == 0 else sc.darkened(0.15)
				meshes[key] = P.setpiece("boat", [Color(0.97, 0.97, 1.0), Color(0.7, 0.5, 0.3), stripe_c, Color(0.85, 0.85, 0.9), sc])
			boat.add_child(U.mesh_node(meshes[key], _vmat(0.5)))
		else:
			boat.add_child(U.mesh_node(U.capsule(0.9, 6.0), U.mat(Color(0.97, 0.97, 1.0), 0.3, 0.0, 0.6), Vector3(0, 0.1, 0), Vector3(PI / 2, 0, 0), Vector3(1, 0.55, 1)))
			boat.add_child(U.mesh_node(U.box(Vector3(1.4, 0.15, 3.6)), U.mat(Color(0.7, 0.5, 0.3), 0.8), Vector3(0, 0.55, 0)))
			boat.add_child(U.mesh_node(U.cyl(0.06, 0.08, 6.0, 6), U.mat(Color(0.85, 0.85, 0.9), 0.4), Vector3(0, 3.5, -0.4)))
			var mb := MB.new()
			var lsc := lin(sc)
			var a0 := mb.add(Vector3(0, 1.0, -0.3), Vector3(1, 0, 0), Vector2.ZERO, lsc)
			var a1 := mb.add(Vector3(0, 6.3, -0.35), Vector3(1, 0, 0), Vector2.ZERO, lsc)
			var a2 := mb.add(Vector3(0.3, 1.0, 2.6), Vector3(1, 0, 0), Vector2.ZERO, lsc)
			mb.tri(a0, a1, a2)
			var sail := mb.commit()
			sail.surface_set_material(0, U.vcol_mat(0.7, true))
			var smi := MeshInstance3D.new()
			smi.mesh = sail
			boat.add_child(smi)
		boat.set_meta("anim", "boat")
		boat.set_meta("phase", k * 2.1)
		boat.set_meta("base", boat.position)
		root.add_child(boat)
		animated.append(boat)


func _build_lighthouse() -> void:
	var p2: Vector2 = def["lighthouse"]
	var base_h := height_at(p2.x, p2.y)
	var lh := Node3D.new()
	lh.name = "Lighthouse"
	lh.position = Vector3(p2.x, base_h, p2.y)
	root.add_child(lh)
	var bands := 6
	var top_y := bands * 3.0
	var body: ArrayMesh = P.setpiece("lighthouse", [Color(0.96, 0.96, 0.98), Color(0.92, 0.18, 0.2), Color(0.55, 0.52, 0.5), Color(0.2, 0.2, 0.24), Color(0.25, 0.3, 0.42)])
	if body:
		# sculpted: rocky base, banded tower, gallery deck with rail, red dome, lantern glass
		lh.add_child(U.mesh_node(body, _vmat(0.55)))
		lh.add_child(U.mesh_node(P.setpiece("lighthouse_lamp", [Color.WHITE]), U.emissive(Color(1.0, 0.9, 0.55), 4.0)))
	else:
		lh.add_child(U.mesh_node(U.lumpy_sphere(9.0, 2.0, 77, 12, 8, lin(Color(0.55, 0.52, 0.5))), U.vcol_mat(0.9), Vector3(0, -3.0, 0), Vector3.ZERO, Vector3(1, 0.6, 1)))
		for b in bands:
			var r0 := lerpf(2.2, 1.5, float(b) / bands)
			var r1 := lerpf(2.2, 1.5, float(b + 1) / bands)
			var col := Color(0.96, 0.96, 0.98) if b % 2 == 0 else Color(0.92, 0.18, 0.2)
			lh.add_child(U.mesh_node(U.cyl(r1, r0, 3.0, 20), U.mat(col, 0.45, 0.0, 0.4), Vector3(0, 1.5 + b * 3.0, 0)))
		lh.add_child(U.mesh_node(U.cyl(2.0, 2.0, 0.4, 20), U.mat(Color(0.15, 0.15, 0.18), 0.5), Vector3(0, top_y + 0.2, 0)))
		lh.add_child(U.mesh_node(U.cyl(1.2, 1.2, 2.0, 16), U.emissive(Color(1.0, 0.9, 0.55), 4.0), Vector3(0, top_y + 1.4, 0)))
		lh.add_child(U.mesh_node(U.cyl(0.0, 1.6, 1.6, 16), U.mat(Color(0.92, 0.18, 0.2), 0.4), Vector3(0, top_y + 3.2, 0)))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.5)
	light.light_energy = 3.0
	light.omni_range = 25.0
	light.position = Vector3(0, top_y + 1.4, 0)
	lh.add_child(light)
	var beam := Node3D.new()
	beam.position = Vector3(0, top_y + 1.4, 0)
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/flame.gdshader")
	bm.set_shader_parameter("core", Color(1.0, 0.95, 0.8))
	bm.set_shader_parameter("outer", Color(1.0, 0.8, 0.4))
	bm.set_shader_parameter("power", 0.25)
	for s in [-1.0, 1.0]:
		var cone := U.mesh_node(U.cyl(0.2, 3.5, 40.0, 16), bm, Vector3(s * 20.0, 0, 0), Vector3(0, 0, -s * PI / 2))
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.add_child(cone)
	beam.set_meta("anim", "spin")
	lh.add_child(beam)
	animated.append(beam)


func _build_islands() -> void:
	var ic: Vector2 = def["island_center"]
	var isl_mat := ShaderMaterial.new()
	isl_mat.shader = load("res://shaders/backdrop.gdshader")
	isl_mat.set_shader_parameter("noise_tex", noise_tex)
	var haze: Color = (th["sky_horizon"] as Color).lerp(th["fog"], 0.35)
	if th["scenery"] == "night":
		haze = (th["sky_horizon"] as Color).lerp(th["sky_mid"], 0.5) * 0.7
	isl_mat.set_shader_parameter("haze_color", haze)
	isl_mat.set_shader_parameter("haze_start", 300.0)
	isl_mat.set_shader_parameter("haze_end", 2200.0)
	isl_mat.set_shader_parameter("haze_max", 0.86)
	isl_mat.set_shader_parameter("base_haze", 0.35)
	isl_mat.set_shader_parameter("base_height", 40.0)
	isl_mat.set_shader_parameter("rock_amount", 0.6)
	for k in 9:
		var a := TAU * k / 9.0 + rng.randf_range(-0.2, 0.2)
		var dist := rng.randf_range(950.0, 1500.0)
		var r := rng.randf_range(90.0, 220.0)
		var lm := U.lumpy_sphere(1.0, 0.25, 100 + k, 18, 10)
		var arrays := lm.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		cols.resize(verts.size())
		for vi in verts.size():
			var y := verts[vi].y
			var low := Color(0.30, 0.50, 0.30)
			var high := Color(0.48, 0.58, 0.44)
			if th["scenery"] == "snow":
				low = Color(0.2, 0.36, 0.32)
				high = Color(0.95, 0.97, 1.0)
			elif th["scenery"] == "night":
				low = Color(0.1, 0.1, 0.2)
				high = Color(0.16, 0.14, 0.3)
			cols[vi] = lin(Color(0.95, 0.85, 0.6) if y < 0.08 else (low if y < 0.6 else high))
		arrays[Mesh.ARRAY_COLOR] = cols
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = isl_mat
		mi.position = Vector3(ic.x + cos(a) * dist, -r * 0.12, ic.y + sin(a) * dist)
		mi.scale = Vector3(r, r * rng.randf_range(0.3, 0.55), r * rng.randf_range(0.7, 1.1))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


func _build_bunting() -> void:
	var cols := [Color(1, 0.3, 0.35), Color(1, 0.85, 0.2), Color(0.3, 0.7, 1), Color(0.5, 0.95, 0.5), Color(1, 0.55, 0.85)]
	var mb := MB.new()
	var pole_m := U.mat(Color(0.95, 0.95, 0.98), 0.4, 0.3)
	for side in [-1.0, 1.0]:
		var i := 80
		while i < 165:
			var j := i + 16
			var lat_i = side * (td.hw[i] + TrackData.SHOULDER + 1.6)
			var lat_j = side * (td.hw[j] + TrackData.SHOULDER + 1.6)
			var a := td.point_at(i, lat_i) + Vector3.UP * 5.0
			var b := td.point_at(j, lat_j) + Vector3.UP * 5.0
			root.add_child(U.mesh_node(U.cyl(0.08, 0.1, 5.6, 6), pole_m, td.point_at(i, lat_i) + Vector3.UP * 2.4))
			var flags := 14
			for f in flags:
				var t0 := float(f) / flags
				var t1 := float(f + 0.8) / flags
				var sag0 := sin(t0 * PI) * 0.9
				var sag1 := sin(t1 * PI) * 0.9
				var p0 := a.lerp(b, t0) - Vector3.UP * sag0
				var p1 := a.lerp(b, t1) - Vector3.UP * sag1
				var tip := (p0 + p1) * 0.5 - Vector3.UP * 0.7
				var nrm := (b - a).cross(Vector3.UP).normalized()
				var c := lin(cols[(f + int(side + 1.0)) % cols.size()])
				mb.tri(mb.add(p0, nrm, Vector2.ZERO, c), mb.add(p1, nrm, Vector2.ZERO, c), mb.add(tip, nrm, Vector2.ZERO, c))
			i = j
	var m := mb.commit()
	m.surface_set_material(0, U.vcol_mat(0.6, true))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	root.add_child(mi)
