extends TrackBuilder
## Opt-in renderer for proposed tracks only. The production TrackBuilder stays intact.
## These overrides omit surfaces across airborne spans and keep roadside scenery clear.
const Sections = preload("res://scripts/tracks/horizons/sections.gd")
var spans: Sections
var building_sites: Array[Rect2] = []

class HorizonBackdrop extends "res://scripts/scenery_backdrop.gd":
	func _skyline() -> void:
		if th.get("skyline", true):
			super()

func build(parent: Node3D, track: TrackData, definition: Dictionary) -> void:
	spans = Sections.new(definition.crossings, track.n)
	building_sites.clear()
	super(parent, track, definition)
	# Standalone geometry checks and editor previews may have no environment.
	var course: int = definition.get("marquee", -1)
	if course in [0, 1, 2]:
		for child in parent.get_children():
			if child is WorldEnvironment and child.environment != null:
				_light_course(parent, child.environment, course)
				break

func _light_course(parent: Node3D, env: Environment, course: int) -> void:
	match course:
		0:
			env.adjustment_color_correction = null
			env.adjustment_contrast = 1.04
			env.adjustment_saturation = 1.04
			env.tonemap_exposure = .99
			env.fog_aerial_perspective = .33
			env.fog_sun_scatter = .14
			env.glow_bloom = 0.
			env.glow_intensity = .32
		1:
			preload("res://scripts/tracks/platinum/frostlight/winter.gd").install(parent, env)
		2:
			preload("res://scripts/tracks/platinum/riviera/lighting.gd").install(parent, env)


func _water_mat() -> ShaderMaterial:
	var water := super()
	if th.get("sunburst",false):
		water.set_shader_parameter("bay",true)
		water.set_shader_parameter("harbor",load("res://assets/tracks/tour/port.webp"))
		water.set_shader_parameter("deep_color",Color("075087"))
		water.set_shader_parameter("shallow_color",Color("1eaba4"))
	return water


func _build_road() -> void:
	# Split into chunks so frustum culling works.
	var chunk := 120
	var start := 0
	var mat := _shader_mat("res://assets/tracks/horizons/road.gdshader")
	mat.set_shader_parameter("polished", Game.graphics == 2 and not Game.light_gpu())
	preload("res://scripts/tracks/reflections.gd").bind_road(mat, def)
	mat.set_shader_parameter("riviera", def.get("marquee",-1) == 2)
	if th.get("sunburst",false):
		mat.set_shader_parameter("grain_amount",.42)
	mat.set_shader_parameter("vale", def.get("marquee",-1) == 0)
	mat.set_shader_parameter("palace", def.get("marquee",-1) == 1)
	mat.set_shader_parameter("base_color", th["road"])
	mat.set_shader_parameter("line_color", th["line"])
	mat.set_shader_parameter("edge_tint", _curb_color())
	mat.set_shader_parameter("glow_a", th["barrier_a"])
	mat.set_shader_parameter("glow_b", th["barrier_b"])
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
			var vc := Color(clampf(absf(cv) * 32.0 - 0.15, 0.0, 1.0), 0.0 if cv > 0.0 else 1.0, smoothstep(.1,4.,spans.depths[ii]))
			for c in cols:
				var p = td.pts[ii] + td.right[ii] * (c * td.hw[ii])
				row.append(mb.add(p, td.up[ii], Vector2(c, vcoord), vc))
			# skirts
			var l_top := mb.add(td.pts[ii] - td.right[ii] * td.hw[ii], -td.right[ii], Vector2(-1, vcoord), vc)
			var l_bot := mb.add(td.pts[ii] - td.right[ii] * td.hw[ii] - td.up[ii] * 0.6, -td.right[ii], Vector2(-1, vcoord), vc)
			var r_top := mb.add(td.pts[ii] + td.right[ii] * td.hw[ii], td.right[ii], Vector2(1, vcoord), vc)
			var r_bot := mb.add(td.pts[ii] + td.right[ii] * td.hw[ii] - td.up[ii] * 0.6, td.right[ii], Vector2(1, vcoord), vc)
			row.append(l_top); row.append(l_bot); row.append(r_top); row.append(r_bot)
			if not prev_row.is_empty() and not spans.in_gap(i-1):
				for k in cols.size() - 1:
					mb.quad(prev_row[k], row[k], row[k + 1], prev_row[k + 1])
				mb.quad(prev_row[6], row[6], row[7], prev_row[7])
				mb.quad(prev_row[8], row[8], row[9], prev_row[9])
			prev_row = row
		if mb.is_empty():
			start = end
			continue
		var mi := _add_mesh(mb.commit(), mat, "Road%d" % start, false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		start = end


func _curb_color() -> Color:
	# The darker barrier colour contrasts against the ivory kerb blocks.
	var a: Color = th.barrier_a
	var z: Color = th.barrier_b
	return a if a.get_luminance() < z.get_luminance() else z


func _build_curbs() -> void:
	var mb := MB.new()
	var stripe := lin(_curb_color())
	var white := lin(Color(0.91, 0.9, 0.87))
	# rounded rumble-kerb profile (lateral offset from the road edge, height); normals are
	# averaged per profile point so the hump shades smoothly with no visible facets
	var prof := [Vector2(0.0, 0.012), Vector2(0.12, 0.05), Vector2(0.3, 0.092), Vector2(0.55, 0.116), Vector2(0.95, 0.12), Vector2(1.2, 0.1), Vector2(TrackData.CURB, 0.03)]
	var pn := _profile_normals(prof)
	for i in td.n:
		if spans.in_gap(i) or not (_curb_on(i) or _curb_on(i + 1)):
			continue
		var j := td.widx(i + 1)
		var color := stripe if (i / 3) % 2 == 0 else white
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


func _build_verges() -> void:
	var mat := _verge_mat()
	var stone: bool = th.get("sunburst", false)
	var grass_in := lin(Color("bd9c89") if stone else th["g1"])
	var grass_out := lin((th["g2"] as Color).lerp(th["sand"], 0.3))
	if stone:
		grass_out = lin(Color("d6b79b"))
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
			if not prev.is_empty() and not spans.in_gap(i-1):
				for s in 2:
					var o := s * 3
					mb.quad(prev[o], row[o], row[o + 1], prev[o + 1])
					mb.quad(prev[o + 1], row[o + 1], row[o + 2], prev[o + 2])
			prev = row
		if not stone:
			_verge_tufts(mb, start, end, trng)
		if mb.is_empty():
			start = end
			continue
		_add_mesh(mb.commit(), mat, "Verge%d" % start, false)
		start = end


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
		if spans.in_gap(i): continue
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
			if spans.in_gap(i): continue
			var seg := i / 3
			var tight := absf(td.curv[i]) > 0.02
			for side in [-1.0, 1.0]:
				var c1 := red if tight else teal
				var col := white if seg % 2 == 0 else c1
				if seg % 2 == 1 and tight and side * td.curv[i] < 0.0:
					col = yellow
				var corniche: bool = th.get("sunburst",false) and i >= 82 and i < 283
				if corniche:
					col = lin(Color("f4d5b2") if seg%2 else Color("eac6a8"))
				for k in prof.size() - 1:
					var p0: Vector2 = prof[k]
					var p1: Vector2 = prof[k + 1]
					if corniche and side < 0.:
						p0.y *= .43
						p1.y *= .43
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
		if mb.is_empty():
			start = end
			continue
		_add_mesh(mb.commit(), wall_mat, "Barrier%d" % start, true)
		start = end


func _build_terrain() -> void:
	var ic: Vector2 = def["island_center"]
	origin = ic - Vector2(HALF_EXTENT, HALF_EXTENT)
	gx = int(HALF_EXTENT * 2.0 / GRID) + 1
	var count := gx * gx
	heights.resize(count)
	near_d.resize(count)
	var ravine := PackedFloat32Array()
	ravine.resize(count)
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
	var bay := bool(th.get("sunburst", false))
	var reach := TrackData.SHOULDER + (20.0 if bay else 34.0)
	var i := 0
	while i < td.n:
		var c := td.pts[i]
		var span := spans.launch_at(i)
		var cut := 0.
		if not span.is_empty():
			cut = smoothstep(0.,10.,minf(i-span[1],span[1]+span[2]-i)) * (39. if span[0]!="jump" else 26.)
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
					ravine[k] = cut * (1.-smoothstep(18.,43.,d))
					wall_d[k] = wd
		i += 2
	for zi in gx:
		var wz := origin.y + zi * GRID
		for xi in gx:
			var wx := origin.x + xi * GRID
			var k := zi * gx + xi
			# Low sea cliffs outside the barriers open sight lines across the
			# water. The original spline and collision surface remain intact.
			var h := natural_height(wx, wz, _far_dist(wx, wz))
			if bay:
				var cape := smoothstep(70., 172., -wx) * smoothstep(18., 110., wz)
				h = lerpf(-6., minf(h, 14.), cape)
			var d := near_d[k]
			if d < 1e8:
				var wd2 := wall_d[k]
				if d < wd2 + 1.5:
					h = track_h[k] - 0.8
				else:
					var t := smoothstep(wd2 + 1.5, wd2 + reach, d)
					h = lerpf(track_h[k] + 0.1, h, t)
			heights[k] = h - ravine[k]
	_terrain_meshes()


# Avoid placing the generic offshore rocks in front of the painted port.
func _build_islands() -> void:
	if not th.get("sunburst", false):
		super()


func _density() -> float:
	if def.has("marquee") or def.has("finale") or def.has("tour"):
		return [.055,.08,.105][clampi(Game.graphics,0,2)]
	if def.has("wayfarer"):
		return [.08,.12,.15][clampi(Game.graphics,0,2)]
	# The reef fans replace most of the inland trees.
	if def.name == "Coral Canopy":
		return [0.15, 0.26, 0.34][clampi(Game.graphics, 0, 2)]
	return [0.25, 0.45, 0.7][clampi(Game.graphics, 0, 2)]


func _occupied(point: Vector2) -> bool:
	for site in building_sites:
		if site.has_point(point):
			return true
	return false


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
		# Keep the random sequence for the rest of the course stable.
		if _occupied(Vector2(x, z)):
			placed += 1
			continue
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


func _build_scenery() -> void:
	preload("res://scripts/tracks/horizons/crossings.gd").new().build(self)
	if def.has("tour"):
		preload("res://scripts/tracks/tour/scenery.gd").new().build(self)
	elif def.has("finale"):
		preload("res://scripts/tracks/finale/landmarks.gd").new().build(self)
	elif def.has("marquee"):
		preload("res://scripts/tracks/horizons/marquee_props.gd").new().build(self)
	elif def.has("wayfarer"):
		preload("res://scripts/tracks/horizons/wayfarer_props.gd").new().build(self)
	elif def.has("district"):
		preload("res://scripts/tracks/horizons/districts.gd").new().build(self)
	elif def.name in ["Coral Canopy", "Sunstone Steps", "Lantern Hollow", "Encore Avenue"]:
		preload("res://scripts/tracks/horizons/landmarks.gd").new().build(self)
	else:
		preload("res://scripts/tracks/horizons/festival.gd").new().build(self)
	preload("res://scripts/tracks/horizons/atmosphere.gd").build(self)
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
	if th.get("sunburst",false):
		preload("res://scripts/tracks/tour/riviera.gd").new().build(self)
	else:
		_build_grandstand()
	_build_chevrons()
	if not th.get("sunburst",false):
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
	if th.get("sunburst", false):
		return # The bay has its own panoramic horizon.
	var bd = HorizonBackdrop.new()
	bd.build(root, th, def["island_center"], noise_tex, def.get("seed", 1))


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
		if spans.in_gap(i,15):
			i += 40
			continue
		# The illuminated arch replaces the lamp pair at the line.
		if i == 0 or td.n - i < 12:
			i += 40
			k += 1
			continue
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


func _build_street_lamps() -> void:
	var mb := MB.new()
	var metal := lin(Color(0.62, 0.64, 0.68))
	var head := lin(Color(0.9, 0.9, 0.86))
	var sculpted: bool = P._has("lamp_arm") and P._has("lamp_head")
	var i := 180
	var k := 0
	while i < td.n - 140:
		if spans.in_gap(i,15):
			i += 15
			continue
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


func _build_billboards() -> void:
	# Made-up sponsor boards along the straights.
	var brands := [[Branding.title_case(), Color("bf2140")], ["Turbo Toast", Color(1.0, 0.6, 0.1)], ["Blip Cola", Color(0.1, 0.55, 1.0)],
		["Noodle Nitro", Color(0.3, 0.8, 0.3)], ["Skywhale Air", Color(0.45, 0.3, 0.95)], ["Comet Socks", Color(0.1, 0.75, 0.75)]]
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
		if spans.in_gap(i,15):
			i += 20
			continue
		if absf(td.curv[i]) < 0.004:
			var side := -1.0 if placed % 2 == 0 else 1.0
			var p := td.point_at(i, side * (td.hw[i] + TrackData.SHOULDER + 4.0))
			var b: Array = brands[placed % brands.size()]
			var holder := Node3D.new()
			root.add_child(holder)
			holder.global_position = p
			holder.look_at(p - td.right[i] * side, Vector3.UP)
			var col: Color = b[1]
			var board := U.mesh_node(board_mesh, U.emissive(col, 1.1) if night else U.mat(col, 0.35, 0.0, 0.3), Vector3(0, 3.6, 0))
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


func _build_tyre_walls() -> void:
	var xf: Array = []
	var cols: Array = []
	var i := 30
	var n := 0
	while i < td.n - 30:
		if spans.in_gap(i,15):
			i += 10
			continue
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


func _build_flags() -> void:
	var xf: Array = []
	var cols: Array = []
	var palette := [Color(1.0, 0.25, 0.3), Color(1.0, 0.8, 0.15), Color(0.15, 0.6, 1.0), Color(0.3, 0.9, 0.45), Color(1.0, 0.5, 0.85), Color(1.0, 1.0, 1.0)]
	var last := -1000
	var i := 20
	while i < td.n - 10:
		if spans.in_gap(i,15):
			i += 16
			continue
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


func _build_spectators() -> void:
	var spots: Array[int] = []
	var cand: Array = []
	for i in range(40, td.n - 40, 6):
		if spans.in_gap(i,15):
			continue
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


func _build_arches() -> void:
	var brands := [["Fizzwave", Color(1.0, 0.35, 0.2), Color(1.0, 0.85, 0.2)], ["Rocket Ramen", Color(0.2, 0.55, 1.0), Color(1.0, 1.0, 1.0)]]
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
			if not clash and not spans.in_gap(i,32):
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


func _build_chevrons() -> void:
	# All boards of one direction share one MultiMesh (was one node per board).
	var xfs := {1.0: [], -1.0: []}
	var i := 0
	var last := -100
	while i < td.n:
		var c := td.curv[i]
		if not spans.in_gap(i) and absf(c) > 0.020 and i - last > 12:
			last = i
			var side := -1.0 if c > 0.0 else 1.0   # outside of the turn
			var lat := side * (td.hw[i] + TrackData.SHOULDER + 0.35)
			var p := td.point_at(i, lat) + td.up[i] * 1.0
			# board faces the road
			var face := (-td.right[i] * side - td.fwd[i] * .7).slide(Vector3.UP).normalized()
			var bb := Basis(face.cross(Vector3.UP).normalized() * -1.0, Vector3.UP, face).orthonormalized()
			(xfs[1.0 if c > 0.0 else -1.0] as Array).append(Transform3D(bb, p))
		i += 1
	for d in [1.0, -1.0]:
		var arr: Array = xfs[d]
		if arr.is_empty():
			continue
		var mmi := _multi(_chevron_mesh(d), arr, [], _vmat(0.5), false)
		mmi.name = "Chevrons"
