extends RefCounted
## Procedural low-poly-but-rich scenery meshes: varied trees with layered canopies,
## palms, pines, bushes, rocks, cacti, crystals, grass, flowers and track-side props.
## Every mesh is a single surface with vertex colours (so one MultiMesh = one draw call);
## the caller assigns a material (usually the foliage shader, which adds wind sway).
## Colours passed in are sRGB; they are converted to linear here.

static func lin(c: Color) -> Color:
	return c.srgb_to_linear()


static func _put(st: SurfaceTool, mesh: Mesh, xf: Transform3D, c: Color) -> void:
	U.append_colored(st, mesh, xf, lin(c))


## Lumpy faceted blob with a vertical light gradient baked into the vertex colours
## (lighter crown, darker underside) so canopies read as volumes.
static func _blob(st: SurfaceTool, r: float, lump: float, seed_val: int, xf: Transform3D, top: Color, bottom: Color, segs := 10, rings := 7, flat := false) -> void:
	if not flat:
		segs = int(segs * 1.4)
		rings = int(rings * 1.4)
	var lm := U.lumpy_sphere(r, lump, seed_val, segs, rings, Color.WHITE, flat)
	var arrays := lm.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var order := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		order = arrays[Mesh.ARRAY_INDEX]
	if order.is_empty():
		order.resize(verts.size())
		for i in verts.size():
			order[i] = i
	var basis_n := xf.basis.inverse().transposed()
	var lt := lin(top)
	var lb := lin(bottom)
	for i in order:
		var t := clampf(verts[i].y / r * 0.5 + 0.5, 0.0, 1.0)
		st.set_color(lb.lerp(lt, t))
		st.set_normal((basis_n * norms[i]).normalized())
		st.add_vertex(xf * verts[i])


static func _branch(st: SurfaceTool, from: Vector3, to: Vector3, r0: float, r1: float, c: Color, segs := 6) -> void:
	var d := to - from
	var len := d.length()
	var y := d / len
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var b := Basis(x, y, z)
	_put(st, U.cyl(r1, r0, len, segs), Transform3D(b, from + d * 0.5), c)


## SurfaceTool holding an (indexed) mesh as plain triangles, ready for more vertices.
static func _deindexed(m: Mesh) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(m, 0, Transform3D())
	st.deindex()
	return st


static func _caps(r: float, h: float, segs := 8, rings := 3) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = rings
	return c


static func _finish(st: SurfaceTool) -> ArrayMesh:
	return st.commit()


# ------------------------------------------------------------------ sculpted library
## Smooth, sculpted prop shapes made in Blender (tools/blender/props_scenery.py). Their
## vertex colours hold data, not colours: R = part id / 8, G = height gradient in the part,
## B = baked ambient occlusion, A = pattern (cactus ribs, rock bands). _lib_mesh() turns
## them into ordinary vertex-coloured meshes with the palette each track asks for.
## If the .glb is missing the older procedural meshes (_proc_*) are used instead.

const LIB_PATH := "res://assets/models/props/scenery.glb"
## Track-side set pieces (tools/blender/props_setpieces.py): the same data colours, but the
## part id is stored as R = part / 16 and painted from a palette (see setpiece()).
const SP_PATH := "res://assets/models/props/setpieces.glb"
static var _lib := {}
static var _lib_div := {}
static var _lib_loaded := false


static func _lib_arrays(lib_name: String) -> Array:
	if not _lib_loaded:
		_lib_loaded = true
		for path in [LIB_PATH, SP_PATH]:
			if not ResourceLoader.exists(path):
				continue
			var ps := load(path) as PackedScene
			if ps == null:
				continue
			var n := ps.instantiate()
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var m: Mesh = (mi as MeshInstance3D).mesh
				if m and m.get_surface_count() > 0:
					var a := m.surface_get_arrays(0)
					if a[Mesh.ARRAY_COLOR] != null:
						_lib[String(mi.name)] = a
						_lib_div[String(mi.name)] = 16.0 if path == SP_PATH else 8.0
			n.free()
	return _lib.get(lib_name, [])


static func _has(lib_name: String) -> bool:
	return not _lib_arrays(lib_name).is_empty()


## Copy a library mesh into `mb`, colouring every vertex with paint(part, grad, ao, pat, pos, nrm)
## (returns a linear Color). xf places it; uv_fn(part) -> Vector2 sets UVs (spectator shirt flag).
static func _lib_into(mb: MB, lib_name: String, paint: Callable, xf := Transform3D(), uv_fn := Callable()) -> void:
	var a := _lib_arrays(lib_name)
	if a.is_empty():
		return
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bn := xf.basis.inverse().transposed()
	var flip := xf.basis.determinant() < 0.0
	var base := mb.v.size()
	var div: float = _lib_div.get(lib_name, 8.0)
	for i in verts.size():
		var d := cols[i]
		var part := int(round(d.r * div))
		var p := xf * verts[i]
		var n := (bn * norms[i]).normalized()
		var uv := Vector2.ZERO
		if uv_fn.is_valid():
			uv = uv_fn.call(part)
		mb.add(p, n, uv, paint.call(part, d.g, d.b, d.a, p, n))
	# keep the source winding (MB.tri would re-orient by normals; the import is already right)
	for t in range(0, idx.size(), 3):
		if flip:
			mb.idx.append(base + idx[t]); mb.idx.append(base + idx[t + 2]); mb.idx.append(base + idx[t + 1])
		else:
			mb.idx.append(base + idx[t]); mb.idx.append(base + idx[t + 1]); mb.idx.append(base + idx[t + 2])


## Append any primitive mesh to an MB with one colour (smooth normals kept).
static func _mb_put(mb: MB, mesh: Mesh, xf: Transform3D, c: Color) -> void:
	var a := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bn := xf.basis.inverse().transposed()
	var base := mb.v.size()
	for i in verts.size():
		mb.add(xf * verts[i], (bn * norms[i]).normalized(), Vector2.ZERO, c)
	if a[Mesh.ARRAY_INDEX] != null and (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			mb.tri(base + idx[t], base + idx[t + 1], base + idx[t + 2])
	else:
		for t in range(0, verts.size(), 3):
			mb.tri(base + t, base + t + 1, base + t + 2)


## Occlusion term: crevices between fused lumps and undersides read darker.
static func _occ(ao: float, strength := 0.5) -> float:
	return lerpf(1.0 - strength, 1.0, clampf(ao, 0.0, 1.0))


static func _shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)


## Wood: darker roots, lighter up the trunk, occluded under the canopy.
static func _wood(trunk: Color, grad: float, ao: float) -> Color:
	return _shade(lin(trunk.darkened(0.18).lerp(trunk.lightened(0.08), smoothstep(0.0, 0.6, grad))), _occ(ao, 0.55))


## Foliage: dark underside to sunlit crown, with the lump crevices darkened.
static func _leaf(light: Color, dark: Color, grad: float, ao: float) -> Color:
	var c := dark.darkened(0.12).lerp(light, smoothstep(0.08, 0.92, grad))
	return _shade(lin(c), _occ(ao, 0.5))


## Revolve a profile (Vector2(radius, y), listed top to bottom along the surface) around Y.
## col_fn(i, k) -> linear Color per profile point i and segment k; rad_fn(i, k) -> radius scale.
## Normals come from the profile, so the result shades smoothly with few segments.
static func _lathe(mb: MB, prof: Array, segs: int, col_fn: Callable, rad_fn := Callable(), xf := Transform3D(), twist := 0.0) -> void:
	var rows: Array = []
	var bn := xf.basis.inverse().transposed()
	for i in prof.size():
		var pt: Vector2 = prof[i]
		var prev: Vector2 = prof[maxi(i - 1, 0)]
		var nxt: Vector2 = prof[mini(i + 1, prof.size() - 1)]
		var tg := (nxt - prev).normalized()
		var n2 := Vector2(-tg.y, tg.x)   # outward for a top-to-bottom profile
		var row: Array[int] = []
		if pt.x < 0.0005:
			var up := Vector3(0, signf(n2.y) if absf(n2.y) > 0.01 else 1.0, 0)
			row.append(mb.add(xf * Vector3(0, pt.y, 0), (bn * up).normalized(), Vector2.ZERO, col_fn.call(i, 0)))
		else:
			for k in segs:
				var a := TAU * k / segs + twist * i
				var rs: float = rad_fn.call(i, k) if rad_fn.is_valid() else 1.0
				var dir := Vector3(cos(a), 0, sin(a))
				var p := dir * pt.x * rs + Vector3(0, pt.y, 0)
				var n := (dir * n2.x + Vector3.UP * n2.y).normalized()
				row.append(mb.add(xf * p, (bn * n).normalized(), Vector2.ZERO, col_fn.call(i, k)))
		rows.append(row)
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		if r0.size() == 1 and r1.size() == 1:
			continue
		for k in segs:
			var k1 := (k + 1) % segs
			if r0.size() == 1:
				mb.tri(r0[0], r1[k], r1[k1])
			elif r1.size() == 1:
				mb.tri(r0[k], r0[k1], r1[0])
			else:
				mb.quad(r0[k], r0[k1], r1[k1], r1[k])


# ------------------------------------------------------------------ trees

## Round broadleaf tree: forked trunk and a crown of 6-9 faceted blobs.
static func _proc_broadleaf(seed_val: int, light: Color, dark: Color, trunk := Color(0.45, 0.31, 0.2), height := 4.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(rng.randf_range(-0.3, 0.3), height, rng.randf_range(-0.3, 0.3))
	_branch(st, Vector3(0, -0.3, 0), top, 0.42, 0.24, trunk, 8)
	for k in 3:
		var a := TAU * k / 3.0 + rng.randf() * 0.6
		var tip := top + Vector3(cos(a) * 1.4, rng.randf_range(0.6, 1.4), sin(a) * 1.4)
		_branch(st, top - Vector3(0, 0.6, 0), tip, 0.2, 0.1, trunk.darkened(0.1), 6)
	var blobs := rng.randi_range(6, 9)
	for k in blobs:
		var a := TAU * k / blobs + rng.randf_range(-0.3, 0.3)
		var rr := rng.randf_range(0.9, 1.9) if k > 0 else 0.0
		var r := rng.randf_range(1.2, 1.9) if k > 0 else 2.3
		var c := top + Vector3(cos(a) * rr, rng.randf_range(0.5, 2.0) if k > 0 else 1.6, sin(a) * rr)
		var shade := rng.randf_range(-0.08, 0.08)
		_blob(st, r, r * 0.22, seed_val * 13 + k, Transform3D(Basis().scaled(Vector3(1, 0.85, 1)), c), light.lightened(shade), dark.darkened(0.15), 10, 7)
	return _finish(st)


## Flat-topped "parasol" tree with stacked canopy layers (tropical / savanna look).
static func _proc_parasol(seed_val: int, light: Color, dark: Color, trunk := Color(0.5, 0.36, 0.24)) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := rng.randf_range(5.0, 6.5)
	var lean := Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
	var mid := Vector3(0, h * 0.55, 0) + lean * 0.4
	var top := Vector3(0, h, 0) + lean
	_branch(st, Vector3(0, -0.3, 0), mid, 0.36, 0.26, trunk, 8)
	_branch(st, mid, top, 0.26, 0.16, trunk, 7)
	_branch(st, mid, mid + Vector3(1.8, 1.6, 0.4), 0.16, 0.08, trunk, 6)
	_branch(st, mid, mid + Vector3(-1.5, 1.8, -0.8), 0.16, 0.08, trunk, 6)
	var layers := [[top + Vector3(0, 0.2, 0), 3.2], [top + Vector3(0.6, 1.0, 0.2), 2.4], [top + Vector3(-0.4, 1.6, -0.3), 1.6]]
	var k := 0
	for l in layers:
		var r: float = l[1]
		_blob(st, r, r * 0.18, seed_val + k * 7, Transform3D(Basis().scaled(Vector3(1.0, 0.32, 1.0)), l[0]), light, dark, 12, 6)
		k += 1
	# side tufts on the low branches
	_blob(st, 1.2, 0.25, seed_val + 40, Transform3D(Basis().scaled(Vector3(1, 0.5, 1)), mid + Vector3(1.8, 1.7, 0.4)), light, dark, 9, 5)
	_blob(st, 1.1, 0.25, seed_val + 41, Transform3D(Basis().scaled(Vector3(1, 0.5, 1)), mid + Vector3(-1.5, 1.9, -0.8)), light, dark, 9, 5)
	return _finish(st)


## Tall narrow tree (poplar / cypress style).
static func _proc_column_tree(seed_val: int, light: Color, dark: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_branch(st, Vector3(0, -0.3, 0), Vector3(0, 2.0, 0), 0.28, 0.2, Color(0.42, 0.3, 0.2), 7)
	_blob(st, 1.5, 0.3, seed_val, Transform3D(Basis().scaled(Vector3(1, 2.6, 1)), Vector3(0, 5.0, 0)), light, dark, 10, 9)
	_blob(st, 1.0, 0.25, seed_val + 1, Transform3D(Basis().scaled(Vector3(1, 1.8, 1)), Vector3(0.3, 8.2, 0.1)), light.lightened(0.05), dark, 9, 7)
	return _finish(st)


## Conifer with drooping, jagged tiers. snow > 0 adds snow caps on each tier.
static func _proc_pine(seed_val: int, light: Color, dark: Color, snow := 0.0, tiers := 5) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_branch(st, Vector3(0, -0.3, 0), Vector3(0, 2.4, 0), 0.3, 0.2, Color(0.42, 0.28, 0.18), 7)
	var y := 1.6
	for t in tiers:
		var f := float(t) / tiers
		var r := lerpf(2.9, 0.9, f) * rng.randf_range(0.92, 1.08)
		var h := lerpf(2.6, 1.7, f)
		var col := dark.lerp(light, f * 0.8 + 0.1)
		var segs := 9
		# skirt: cone with alternating long / short rim points for a jagged edge
		var st_c := SurfaceTool.new()
		st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_c.set_smooth_group(-1)
		var apex := Vector3(0, y + h, 0)
		var rim: Array[Vector3] = []
		for s in segs * 2:
			var a := TAU * s / (segs * 2) + t * 0.4
			var rr := r * (1.0 if s % 2 == 0 else 0.72)
			var droop := -0.35 if s % 2 == 0 else 0.0
			rim.append(Vector3(cos(a) * rr, y + droop, sin(a) * rr))
		for s in rim.size():
			var p0 := rim[s]
			var p1 := rim[(s + 1) % rim.size()]
			st_c.set_color(lin(col))
			st_c.add_vertex(apex)
			st_c.set_color(lin(col.darkened(0.12)))
			st_c.add_vertex(p0)
			st_c.add_vertex(p1)
			# underside
			st_c.set_color(lin(dark.darkened(0.35)))
			st_c.add_vertex(Vector3(0, y + 0.35, 0))
			st_c.add_vertex(p1)
			st_c.add_vertex(p0)
		st_c.generate_normals()
		st.append_from(st_c.commit(), 0, Transform3D())
		if snow > 0.0:
			_put(st, U.cyl(0.0, r * 0.62, h * 0.42, segs), Transform3D(Basis(Vector3.UP, t * 0.5), Vector3(0, y + h * 0.68, 0)), Color(0.96, 0.98, 1.0))
			_put(st, U.cyl(r * 0.62, r * 0.8, 0.22, segs), Transform3D(Basis(Vector3.UP, t * 0.5), Vector3(0, y + h * 0.42, 0)), Color(0.9, 0.94, 1.0))
		y += h * 0.62
	return _finish(st)


## Curved palm with segmented trunk, folded drooping fronds and coconuts.
static func _proc_palm(seed_val: int, height := 7.5, bend := 1.6, frond_light := Color(0.5, 0.85, 0.25), frond_dark := Color(0.12, 0.5, 0.18)) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mb := MB.new()
	var segs := 10
	var sides := 8
	var rows: Array = []
	for s in segs + 1:
		var t := float(s) / segs
		var center := Vector3(bend * t * t, height * t - 0.3, 0)
		var r := lerpf(0.34, 0.19, t)
		var ring: Array[int] = []
		var col := lin(Color(0.52, 0.36, 0.22) if s % 2 == 0 else Color(0.7, 0.52, 0.32))
		for k in sides + 1:
			var a := TAU * k / sides
			var nrm := Vector3(cos(a), 0, sin(a))
			var bulge := 1.0 + (0.12 if s % 2 == 1 else 0.0)
			ring.append(mb.add(center + nrm * r * bulge, nrm, Vector2(float(k) / sides, t), col))
		rows.append(ring)
	for s in segs:
		for k in sides:
			mb.quad(rows[s][k], rows[s + 1][k], rows[s + 1][k + 1], rows[s][k + 1])
	var top := Vector3(bend, height - 0.3, 0)
	var fronds := rng.randi_range(9, 12)
	for f in fronds:
		var a := TAU * f / fronds + rng.randf_range(-0.15, 0.15)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var length := rng.randf_range(3.4, 4.4)
		var lift := rng.randf_range(0.6, 1.3)
		var droop := rng.randf_range(2.2, 3.2)
		var prev: Array[int] = []
		var steps := 8
		for s in steps + 1:
			var t := float(s) / steps
			var pos := top + dir * length * t + Vector3.UP * (lift * t - droop * t * t)
			var w := sin(minf(t * 1.15, 1.0) * PI) * 0.85 + 0.04
			var c := lin(frond_dark.lerp(frond_light, t * 0.9))
			var nrm := (Vector3.UP + dir * (t * 1.2)).normalized()
			# folded leaf: edges lower than the rib (V cross-section)
			var l := mb.add(pos - side * w - Vector3.UP * w * 0.35, (nrm - side * 0.5).normalized(), Vector2(0, t), c.darkened(0.08))
			var r := mb.add(pos + side * w - Vector3.UP * w * 0.35, (nrm + side * 0.5).normalized(), Vector2(1, t), c.darkened(0.08))
			var m := mb.add(pos, nrm, Vector2(0.5, t), c.lightened(0.05))
			if not prev.is_empty():
				mb.quad(prev[0], l, m, prev[2])
				mb.quad(prev[2], m, r, prev[1])
			prev = [l, r, m]
	var st := _deindexed(mb.commit())
	for k in 4:
		var a := TAU * k / 4.0 + 0.3
		_put(st, U.sphere(0.24, 8, 5), Transform3D(Basis(), top + Vector3(cos(a) * 0.32, -0.35, sin(a) * 0.32)), Color(0.45, 0.32, 0.14))
	return _finish(st)


## Bush: cluster of faceted blobs; flowers > 0 sprinkles coloured blossoms on top.
static func _proc_bush(seed_val: int, light: Color, dark: Color, flower := Color(0, 0, 0, 0), flowers := 0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rng.randi_range(3, 5)
	var tops: Array[Vector3] = []
	for k in n:
		var a := TAU * k / n + rng.randf() * 0.8
		var rr := 0.0 if k == 0 else rng.randf_range(0.45, 0.8)
		var r := 0.85 if k == 0 else rng.randf_range(0.5, 0.7)
		var c := Vector3(cos(a) * rr, r * 0.65, sin(a) * rr)
		_blob(st, r, r * 0.22, seed_val * 7 + k, Transform3D(Basis().scaled(Vector3(1, 0.8, 1)), c), light, dark, 9, 6)
		tops.append(c + Vector3(0, r * 0.7, 0))
	for f in flowers:
		var a := rng.randf() * TAU
		var t: Vector3 = tops[f % tops.size()]
		var p := t + Vector3(cos(a) * rng.randf_range(0.1, 0.5), rng.randf_range(-0.15, 0.1), sin(a) * rng.randf_range(0.1, 0.5))
		_put(st, U.sphere(0.12, 6, 4), Transform3D(Basis(), p), flower)
	return _finish(st)


# ------------------------------------------------------------------ rocks & desert

## Faceted boulder; cap > 0 adds a snow cap.
static func _proc_boulder(seed_val: int, c: Color, stretch := Vector3(1.3, 0.75, 1.0), cap := Color(0, 0, 0, 0)) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blob(st, 1.0, 0.38, seed_val, Transform3D(Basis().scaled(stretch), Vector3(0, 0.25, 0)), c.lightened(0.12), c.darkened(0.25), 9, 6, true)
	if cap.a > 0.0:
		_blob(st, 0.85, 0.2, seed_val + 1, Transform3D(Basis().scaled(Vector3(stretch.x, 0.3, stretch.z)), Vector3(0, 0.25 + stretch.y * 0.72, 0)), cap, cap.darkened(0.08), 9, 5)
	return _finish(st)


## Group of 3-4 boulders of different sizes.
static func _proc_rock_cluster(seed_val: int, c: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var s := 1.0 if k == 0 else rng.randf_range(0.35, 0.65)
		var a := rng.randf() * TAU
		var o := Vector3.ZERO if k == 0 else Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.0, 1.6)
		_blob(st, s, s * 0.4, seed_val * 3 + k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.2, rng.randf_range(0.6, 1.1), 1.0)), o + Vector3(0, s * 0.3, 0)), c.lightened(0.1), c.darkened(0.3), 9, 6, true)
	return _finish(st)


## Stacked hoodoo / rock spire (desert landmark), banded colours.
static func _proc_spire(seed_val: int, a: Color, b: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.0
	var r := rng.randf_range(2.2, 2.8)
	for k in 5:
		var h := rng.randf_range(2.4, 3.6)
		var col := a if k % 2 == 0 else b
		_blob(st, 1.0, 0.18, seed_val + k, Transform3D(Basis(Vector3.UP, k).scaled(Vector3(r, h * 0.6, r * 0.9)), Vector3(0, y + h * 0.5, 0)), col.lightened(0.08), col.darkened(0.2), 10, 6, true)
		y += h * 0.85
		r *= rng.randf_range(0.72, 0.9)
	# cap stone
	_blob(st, 1.0, 0.2, seed_val + 9, Transform3D(Basis().scaled(Vector3(r * 1.6, 0.9, r * 1.5)), Vector3(0, y + 0.4, 0)), b.lightened(0.1), b.darkened(0.2), 9, 5, true)
	return _finish(st)


static func _proc_saguaro(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := Color(0.33, 0.6, 0.3)
	var h := rng.randf_range(3.6, 5.2)
	_ribbed(st, Vector3(0, -0.2, 0), Vector3(0, h, 0), 0.46, g)
	var arms := rng.randi_range(1, 3)
	for k in arms:
		var s := -1.0 if k % 2 == 0 else 1.0
		var ay := rng.randf_range(1.4, h - 1.2)
		var a := rng.randf_range(-0.6, 0.6) + (0.0 if s > 0 else PI)
		var out := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.8, 1.1)
		_ribbed(st, Vector3(0, ay, 0), Vector3(0, ay, 0) + out, 0.3, g)
		_ribbed(st, Vector3(0, ay, 0) + out, Vector3(0, ay + rng.randf_range(1.0, 1.8), 0) + out, 0.3, g)
	# a few pink blossoms on top
	for k in 3:
		var a := TAU * k / 3.0
		_put(st, U.sphere(0.1, 6, 4), Transform3D(Basis(), Vector3(cos(a) * 0.25, h + 0.35, sin(a) * 0.25)), Color(1.0, 0.45, 0.65))
	return _finish(st)


## Ribbed capsule-ish limb between two points (cactus).
static func _ribbed(st: SurfaceTool, a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var d := b - a
	var len := d.length()
	var y := d / len
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var basis := Basis(x, y, z)
	var ribs := 10
	var rows := 4
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows:
		var t0 := float(row) / rows
		var t1 := float(row + 1) / rows
		for k in ribs:
			var a0 := TAU * k / ribs
			var a1 := TAU * (k + 1) / ribs
			var r0 := r * (1.0 if k % 2 == 0 else 0.86)
			var r1 := r * (1.0 if (k + 1) % 2 == 0 else 0.86)
			var p00 := Vector3(cos(a0) * r0, t0 * len, sin(a0) * r0)
			var p01 := Vector3(cos(a1) * r1, t0 * len, sin(a1) * r1)
			var p10 := Vector3(cos(a0) * r0, t1 * len, sin(a0) * r0)
			var p11 := Vector3(cos(a1) * r1, t1 * len, sin(a1) * r1)
			var col := lin(c if k % 2 == 0 else c.darkened(0.15))
			for p in [p00, p11, p10, p00, p01, p11]:
				st2.set_color(col)
				st2.add_vertex(p)
	# rounded cap
	st2.generate_normals()
	var m := st2.commit()
	st.append_from(m, 0, Transform3D(basis, a))
	_put(st, U.sphere(r * 0.95, 10, 5), Transform3D(basis, b), c)


static func _proc_barrel_cactus(seed_val: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbed(st, Vector3(0, -0.1, 0), Vector3(0, 0.6, 0), 0.5, Color(0.3, 0.55, 0.28))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for k in 5:
		var a := TAU * k / 5.0
		_put(st, U.sphere(0.09, 6, 4), Transform3D(Basis(), Vector3(cos(a) * 0.18, 1.08, sin(a) * 0.18)), Color(1.0, 0.75, 0.15) if seed_val % 2 == 0 else Color(1.0, 0.4, 0.55))
	return _finish(st)


static func _proc_pad_cactus(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := Color(0.42, 0.66, 0.32)
	var pads := [[Vector3(0, 0.55, 0), 0.0, 0.0]]
	for k in 5:
		var parent: Array = pads[rng.randi_range(0, pads.size() - 1)]
		var a := rng.randf_range(-0.9, 0.9)
		var p: Vector3 = parent[0] + Vector3(sin(a) * 0.5, 0.65, cos(a) * 0.12)
		pads.append([p, a, rng.randf() * TAU])
	for pd in pads:
		var b := Basis(Vector3.UP, pd[2]) * Basis(Vector3.BACK, pd[1])
		_blob(st, 0.45, 0.04, seed_val + int(pd[2] * 10.0), Transform3D(b.scaled(Vector3(1.0, 1.25, 0.28)), pd[0]), g.lightened(0.1), g.darkened(0.2), 8, 6)
		_put(st, U.sphere(0.07, 5, 3), Transform3D(Basis(), pd[0] + b * Vector3(0, 0.6, 0)), Color(1.0, 0.85, 0.25))
	return _finish(st)


## Dry desert shrub: sparse twigs with small olive tufts.
static func _proc_desert_shrub(seed_val: int, c := Color(0.62, 0.62, 0.32)) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := rng.randf() * TAU
		var tip := Vector3(cos(a) * rng.randf_range(0.4, 0.9), rng.randf_range(0.5, 1.0), sin(a) * rng.randf_range(0.4, 0.9))
		_branch(st, Vector3(0, -0.05, 0), tip, 0.05, 0.02, Color(0.45, 0.33, 0.22), 4)
		_blob(st, 0.28, 0.08, seed_val + k, Transform3D(Basis().scaled(Vector3(1, 0.7, 1)), tip), c.lightened(0.1), c.darkened(0.2), 7, 4)
	return _finish(st)


static func crystal(seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := rng.randi_range(4, 7)
	for k in n:
		var a := rng.randf() * TAU
		var tilt := rng.randf_range(0.05, 0.5) * (0.0 if k == 0 else 1.0)
		var b := Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), tilt) * Basis(Vector3.UP, rng.randf() * TAU)
		var h := rng.randf_range(1.6, 4.2) * (1.3 if k == 0 else 1.0)
		var r := h * rng.randf_range(0.13, 0.2)
		var off := Vector3(cos(a), 0, sin(a)) * (0.0 if k == 0 else rng.randf_range(0.3, 0.8))
		# hexagonal prism with pointed tip
		var c := Color(1, 1, 1).lerp(Color(0.75, 0.85, 1.0), rng.randf())
		U.append_colored(st, U.cyl(r, r, h * 0.7, 6), Transform3D(b, off + b * Vector3(0, h * 0.35 - 0.3, 0)), c)
		U.append_colored(st, U.cyl(0.0, r, h * 0.3, 6), Transform3D(b, off + b * Vector3(0, h * 0.85 - 0.3, 0)), c)
	st.generate_normals()
	return st.commit()


# ------------------------------------------------------------------ ground cover

## Grass tuft. UV.y = 0 at the root, 1 at the tip (grass shader shades by it).
static func grass(seed_val: int, base: Color, tip: Color, blades := 9, h_min := 0.3, h_max := 0.65) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mb := MB.new()
	for b in blades:
		var a := TAU * b / blades + rng.randf() * 0.6
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var h := rng.randf_range(h_min, h_max)
		var lean := dir * rng.randf_range(0.08, 0.28)
		var root := dir * rng.randf_range(0.0, 0.12)
		var c := lin(base.lerp(tip, rng.randf() * 0.5))
		var ct := lin(tip)
		var n := (Vector3.UP + dir * 0.6).normalized()
		var w := rng.randf_range(0.04, 0.07)
		var p0 := mb.add(root - side * w, n, Vector2(0, 0), c)
		var p1 := mb.add(root + side * w, n, Vector2(1, 0), c)
		var p2 := mb.add(root + Vector3.UP * h * 0.55 + lean * 0.4 + side * w * 0.6, n, Vector2(1, 0.55), c.lerp(ct, 0.5))
		var p3 := mb.add(root + Vector3.UP * h * 0.55 + lean * 0.4 - side * w * 0.6, n, Vector2(0, 0.55), c.lerp(ct, 0.5))
		var p4 := mb.add(root + Vector3.UP * h + lean, n, Vector2(0.5, 1), ct)
		mb.quad(p0, p1, p2, p3)
		mb.tri(p3, p2, p4)
	return mb.commit()


static func flower(petal: Color, center: Color, h := 0.42) -> ArrayMesh:
	var mb := MB.new()
	var stem := lin(Color(0.3, 0.62, 0.2))
	for k in 2:
		var side := Vector3(1, 0, 0) if k == 0 else Vector3(0, 0, 1)
		var n := side.cross(Vector3.UP)
		var a := mb.add(-side * 0.018, n, Vector2(0, 0), stem)
		var b := mb.add(side * 0.018, n, Vector2(1, 0), stem)
		var c := mb.add(Vector3.UP * h, n, Vector2(0.5, 0.9), stem)
		mb.tri(a, b, c)
	# two leaves
	for k in 2:
		var d := Vector3(1, 0, 0.3).normalized() * (1.0 if k == 0 else -1.0)
		var s := Vector3(-d.z, 0, d.x)
		var l0 := mb.add(Vector3.UP * 0.08, Vector3.UP, Vector2(0.5, 0.2), stem)
		var l1 := mb.add(Vector3.UP * 0.14 + d * 0.12 + s * 0.04, Vector3.UP, Vector2(0.5, 0.4), stem)
		var l2 := mb.add(Vector3.UP * 0.12 + d * 0.16, Vector3.UP, Vector2(0.5, 0.4), stem)
		var l3 := mb.add(Vector3.UP * 0.12 + d * 0.1 - s * 0.04, Vector3.UP, Vector2(0.5, 0.4), stem)
		mb.quad(l0, l1, l2, l3)
	var top := Vector3.UP * h
	var pc := lin(petal)
	for p in 6:
		var a := TAU * p / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x)
		var i0 := mb.add(top, Vector3.UP, Vector2(0.5, 1), pc)
		var i1 := mb.add(top + d * 0.07 + s * 0.055 + Vector3.UP * 0.03, Vector3.UP, Vector2(0.5, 1), pc)
		var i2 := mb.add(top + d * 0.13 + Vector3.UP * 0.01, Vector3.UP, Vector2(0.5, 1), pc)
		var i3 := mb.add(top + d * 0.07 - s * 0.055 + Vector3.UP * 0.03, Vector3.UP, Vector2(0.5, 1), pc)
		mb.quad(i0, i1, i2, i3)
	var cc := lin(center)
	for p in 5:
		var a := TAU * p / 5.0
		var a2 := TAU * (p + 1) / 5.0
		var i0 := mb.add(top + Vector3.UP * 0.045, Vector3.UP, Vector2(0.5, 1), cc)
		var i1 := mb.add(top + Vector3(cos(a), 0, sin(a)) * 0.04 + Vector3.UP * 0.035, Vector3.UP, Vector2(0.5, 1), cc)
		var i2 := mb.add(top + Vector3(cos(a2), 0, sin(a2)) * 0.04 + Vector3.UP * 0.035, Vector3.UP, Vector2(0.5, 1), cc)
		mb.tri(i0, i1, i2)
	return mb.commit()


## Tall reeds / beach grass for shorelines.
static func reeds(seed_val: int, base: Color, tip: Color) -> ArrayMesh:
	return grass(seed_val, base, tip, 12, 0.9, 1.7)


# ------------------------------------------------------------------ props

## Stack of tyres; the instance colour tints the painted band.
static func _proc_tyre_stack(levels := 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in levels:
		var t := U.torus(0.3, 0.62)
		t.rings = 10
		t.ring_segments = 6
		var c := Color(0.08, 0.08, 0.09) if k % 2 == 0 else Color(0.95, 0.95, 0.95)
		_put(st, t, Transform3D(Basis().scaled(Vector3(1, 1.25, 1)), Vector3(0, 0.2 + k * 0.38, 0)), c)
	return st.commit()


## Feather flag on a pole. Flag colour comes from the instance colour (vertex colour white).
static func feather_flag() -> ArrayMesh:
	var mb := MB.new()
	var steps := 8
	var prev: Array[int] = []
	for s in steps + 1:
		var t := float(s) / steps
		var y := 0.6 + t * 3.6
		var w := 0.85 * sin(minf(t * 1.25, 1.0) * PI * 0.5) * (1.0 - smoothstep(0.85, 1.0, t) * 0.6)
		var curve := sin(t * PI) * 0.12
		var a := mb.add(Vector3(0.05, y, 0), Vector3(0, 0, 1), Vector2(0, t), Color.WHITE)
		var b := mb.add(Vector3(0.05 + w, y - t * t * 0.2, curve), Vector3(0, 0, 1), Vector2(1, t), Color.WHITE)
		if not prev.is_empty():
			mb.quad(prev[0], a, b, prev[1])
		prev = [a, b]
	var st := _deindexed(mb.commit())
	_put(st, U.cyl(0.035, 0.05, 4.4, 6), Transform3D(Basis(), Vector3(0, 2.2, 0)), Color(0.25, 0.25, 0.28))
	return st.commit()


## Beach umbrella (striped). Instance colour tints the stripes.
static func _proc_umbrella() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var segs := 10
	var apex := Vector3(0, 2.5, 0)
	for s in segs:
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		var c := Color.WHITE if s % 2 == 0 else Color(0.25, 0.25, 0.25)
		var p0 := Vector3(cos(a0) * 1.4, 1.95, sin(a0) * 1.4)
		var p1 := Vector3(cos(a1) * 1.4, 1.95, sin(a1) * 1.4)
		for p in [apex, p1, p0, apex, p0, p1]:
			st.set_color(c)
			st.add_vertex(p)
	st.generate_normals()
	var m := st.commit()
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	st2.append_from(m, 0, Transform3D())
	_put(st2, U.cyl(0.03, 0.03, 2.5, 5), Transform3D(Basis(), Vector3(0, 1.25, 0)), Color(0.9, 0.9, 0.9))
	# towel on the sand
	_put(st2, U.box(Vector3(0.8, 0.02, 1.7)), Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.9, 0.02, 0.4)), Color(0.95, 0.95, 0.95))
	return st2.commit()


## Standing spectator. UV.x = 1 marks the shirt (tinted per instance by the spectator
## shader through INSTANCE_CUSTOM); skin, trousers and hair keep their own colours.
static func _proc_spectator() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := lin(Color(1.0, 0.82, 0.66))
	var pants := lin(Color(0.2, 0.25, 0.42))
	_put_uv(st, _caps(0.11, 0.85, 5, 1), Transform3D(Basis(), Vector3(-0.12, 0.42, 0)), pants, 0.0)
	_put_uv(st, _caps(0.11, 0.85, 5, 1), Transform3D(Basis(), Vector3(0.12, 0.42, 0)), pants, 0.0)
	_put_uv(st, _caps(0.26, 0.75, 8, 2), Transform3D(Basis(), Vector3(0, 1.05, 0)), Color.WHITE, 1.0)
	_put_uv(st, U.sphere(0.21, 8, 5), Transform3D(Basis(), Vector3(0, 1.6, 0)), skin, 0.0)
	_put_uv(st, U.sphere(0.215, 6, 3), Transform3D(Basis().scaled(Vector3(1.0, 0.55, 1.0)), Vector3(0, 1.7, -0.02)), lin(Color(0.3, 0.2, 0.12)), 0.0)
	_put_uv(st, _caps(0.08, 0.62, 4, 1), Transform3D(Basis(Vector3.BACK, 2.6), Vector3(0.32, 1.5, 0)), Color.WHITE, 1.0)
	_put_uv(st, _caps(0.08, 0.62, 4, 1), Transform3D(Basis(Vector3.BACK, -2.4), Vector3(-0.32, 1.45, 0)), Color.WHITE, 1.0)
	return st.commit()


static func _put_uv(st: SurfaceTool, mesh: Mesh, xf: Transform3D, c: Color, u: float) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var basis_n := xf.basis.inverse().transposed()
	var order: PackedInt32Array = idx
	if order.is_empty():
		order.resize(verts.size())
		for i in verts.size():
			order[i] = i
	for i in order:
		st.set_color(c)
		st.set_uv(Vector2(u, 0.0))
		st.set_normal((basis_n * norms[i]).normalized())
		st.add_vertex(xf * verts[i])


## Small pop-up tent (pyramid canopy on four legs).
static func _proc_tent(c: Color, size := 3.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 2.3
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_put(st, U.cyl(0.04, 0.04, h, 5), Transform3D(Basis(), Vector3(s.x * size * 0.5, h * 0.5, s.y * size * 0.5)), Color(0.85, 0.85, 0.88))
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	roof.set_smooth_group(-1)
	var corners := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	var apex := Vector3(0, h + 1.0, 0)
	for k in 4:
		var a: Vector3 = corners[k] * size * 0.55 + Vector3(0, h, 0)
		var b: Vector3 = corners[(k + 1) % 4] * size * 0.55 + Vector3(0, h, 0)
		var col := lin(c if k % 2 == 0 else c.lerp(Color.WHITE, 0.75))
		for p in [apex, b, a, apex, a, b]:
			roof.set_color(col)
			roof.add_vertex(p)
		# valance strip
		var dn := Vector3(0, -0.35, 0)
		for p in [a, b, b + dn, a, b + dn, a + dn, a, b + dn, b, a, a + dn, b + dn]:
			roof.set_color(col)
			roof.add_vertex(p)
	roof.generate_normals()
	st.append_from(roof.commit(), 0, Transform3D())
	return st.commit()


## Simple snowman (generic winter decoration).
static func _proc_snowman() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(0.97, 0.98, 1.0)
	_put(st, U.sphere(0.8, 14, 8), Transform3D(Basis(), Vector3(0, 0.7, 0)), w)
	_put(st, U.sphere(0.58, 14, 8), Transform3D(Basis(), Vector3(0, 1.75, 0)), w)
	_put(st, U.sphere(0.4, 12, 7), Transform3D(Basis(), Vector3(0, 2.5, 0)), w)
	_put(st, U.cyl(0.0, 0.08, 0.4, 6), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 2.5, 0.52)), Color(1.0, 0.55, 0.1))
	_put(st, U.torus(0.36, 0.5), Transform3D(Basis().scaled(Vector3(1, 1.4, 1)), Vector3(0, 2.15, 0)), Color(0.9, 0.15, 0.25))
	_put(st, U.cyl(0.3, 0.32, 0.4, 10), Transform3D(Basis(), Vector3(0, 2.92, 0)), Color(0.15, 0.2, 0.45))
	for k in 3:
		_put(st, U.sphere(0.06, 5, 3), Transform3D(Basis(), Vector3(0, 1.55 + k * 0.2, 0.56 - absf(k - 1) * 0.04)), Color(0.1, 0.1, 0.12))
	return st.commit()


## Log cabin with a snowy pitched roof and chimney.
static func _proc_cabin(wall: Color, roof: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		_put(st, U.cyl(0.25, 0.25, 6.4, 8), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.25 + k * 0.42, 2.2)), wall if k % 2 == 0 else wall.darkened(0.12))
		_put(st, U.cyl(0.25, 0.25, 6.4, 8), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.25 + k * 0.42, -2.2)), wall if k % 2 == 1 else wall.darkened(0.12))
		_put(st, U.cyl(0.25, 0.25, 4.8, 8), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(3.0, 0.46 + k * 0.42, 0)), wall)
		_put(st, U.cyl(0.25, 0.25, 4.8, 8), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-3.0, 0.46 + k * 0.42, 0)), wall)
	_put(st, U.box(Vector3(5.8, 2.8, 4.2)), Transform3D(Basis(), Vector3(0, 1.5, 0)), wall.darkened(0.3))
	# gable roof (two slabs) with snow
	for s in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, s * 0.62)
		_put(st, U.box(Vector3(7.4, 0.3, 3.4)), Transform3D(b, Vector3(0, 4.05, s * 1.3)), roof)
		_put(st, U.box(Vector3(7.5, 0.25, 3.3)), Transform3D(b, Vector3(0, 4.3, s * 1.32)), Color(0.96, 0.98, 1.0))
	_put(st, U.box(Vector3(5.6, 1.8, 0.2)), Transform3D(Basis(), Vector3(0, 3.7, 0)), wall)
	_put(st, U.box(Vector3(0.8, 2.2, 0.8)), Transform3D(Basis(), Vector3(2.0, 4.8, -0.8)), Color(0.55, 0.5, 0.5))
	# warm windows
	for x in [-1.6, 1.6]:
		_put(st, U.box(Vector3(1.0, 0.9, 0.1)), Transform3D(Basis(), Vector3(x, 1.7, 2.5)), Color(1.0, 0.8, 0.4))
	_put(st, U.box(Vector3(1.1, 2.0, 0.1)), Transform3D(Basis(), Vector3(0, 1.0, 2.5)), Color(0.4, 0.25, 0.15))
	return st.commit()


## Desert water tower / windmill pump (generic ranch prop).
static func _proc_windmill() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := Color(0.75, 0.75, 0.78)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_branch(st, Vector3(s.x * 1.6, 0, s.y * 1.6), Vector3(s.x * 0.25, 11.0, s.y * 0.25), 0.09, 0.06, m, 5)
	for k in 4:
		var y := 2.0 + k * 2.4
		var r := lerpf(1.6, 0.25, y / 11.0)
		_put(st, U.box(Vector3(r * 2.0, 0.08, 0.08)), Transform3D(Basis(), Vector3(0, y, r)), m)
		_put(st, U.box(Vector3(r * 2.0, 0.08, 0.08)), Transform3D(Basis(), Vector3(0, y, -r)), m)
		_put(st, U.box(Vector3(0.08, 0.08, r * 2.0)), Transform3D(Basis(), Vector3(r, y, 0)), m)
		_put(st, U.box(Vector3(0.08, 0.08, r * 2.0)), Transform3D(Basis(), Vector3(-r, y, 0)), m)
	var hub := Vector3(0, 11.3, 0.5)
	for k in 14:
		var a := TAU * k / 14.0
		var blade_c := Color(0.92, 0.92, 0.95) if k % 2 == 0 else Color(0.85, 0.3, 0.25)
		_put(st, U.box(Vector3(0.35, 2.0, 0.04)), Transform3D(Basis(Vector3.BACK, a), hub + Vector3(cos(a + PI / 2), sin(a + PI / 2), 0) * 1.2), blade_c)
	_put(st, U.box(Vector3(0.2, 0.3, 3.2)), Transform3D(Basis(), Vector3(0, 11.3, -1.2)), m)
	_put(st, U.box(Vector3(0.05, 1.4, 1.6)), Transform3D(Basis(), Vector3(0, 11.5, -2.6)), Color(0.85, 0.3, 0.25))
	_put(st, U.cyl(1.8, 1.8, 2.0, 16), Transform3D(Basis(), Vector3(3.6, 1.0, 0)), Color(0.55, 0.6, 0.65))
	return st.commit()


## Simple house / hut with a coloured roof (generic village filler).
static func _proc_hut(wall: Color, roof: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_put(st, rounded_box(Vector3(4.0, 2.8, 3.4), 0.3, 12, 6), Transform3D(Basis(), Vector3(0, 1.4, 0)), wall)
	_put(st, U.cyl(0.0, 3.4, 2.2, 4), Transform3D(Basis(Vector3.UP, PI / 4), Vector3(0, 3.9, 0)), roof)
	_put(st, U.box(Vector3(0.9, 1.7, 0.1)), Transform3D(Basis(), Vector3(0, 0.85, 1.71)), wall.darkened(0.45))
	_put(st, U.box(Vector3(0.7, 0.7, 0.1)), Transform3D(Basis(), Vector3(1.2, 1.7, 1.71)), Color(0.6, 0.85, 1.0))
	return st.commit()


# ------------------------------------------------------------------ sculpted props (public)
# Each picks a sculpted variant from the seed and paints it; falls back to _proc_* without the .glb.

## Round broadleaf tree: flared trunk with roots, a crown of a few big fused lumps.
static func broadleaf(seed_val: int, light: Color, dark: Color, trunk := Color(0.45, 0.31, 0.2), height := 4.0) -> ArrayMesh:
	var lib := "broadleaf_%d" % posmod(seed_val, 4)
	if not _has(lib):
		return _proc_broadleaf(seed_val, light, dark, trunk, height)
	var s := height / 4.0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var sh := rng.randf_range(-0.06, 0.06)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		return _wood(trunk, g, ao) if part == 0 else _leaf(light.lightened(sh), dark, g, ao),
		Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3.ZERO))
	return _with_lods(mb.commit())


## Flat-topped "parasol" tree with soft stacked canopy shelves.
static func parasol(seed_val: int, light: Color, dark: Color, trunk := Color(0.5, 0.36, 0.24)) -> ArrayMesh:
	var lib := "parasol_%d" % posmod(seed_val, 2)
	if not _has(lib):
		return _proc_parasol(seed_val, light, dark, trunk)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		return _wood(trunk, g, ao) if part == 0 else _leaf(light, dark, g, ao))
	return _with_lods(mb.commit())


## Tall narrow tree (poplar / cypress style).
static func column_tree(seed_val: int, light: Color, dark: Color) -> ArrayMesh:
	if not _has("column"):
		return _proc_column_tree(seed_val, light, dark)
	var mb := MB.new()
	_lib_into(mb, "column", func(part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		return _wood(Color(0.42, 0.3, 0.2), g, ao) if part == 0 else _leaf(light, dark, g, ao))
	return _with_lods(mb.commit())


## Bush: a few fused soft lumps; flowers > 0 sprinkles blossoms over the top.
static func bush(seed_val: int, light: Color, dark: Color, flower := Color(0, 0, 0, 0), flowers := 0) -> ArrayMesh:
	var lib := "bush_%d" % posmod(seed_val, 4)
	if not _has(lib):
		return _proc_bush(seed_val, light, dark, flower, flowers)
	var mb := MB.new()
	_lib_into(mb, lib, func(_part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		return _leaf(light, dark, g, ao))
	if flowers > 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_val
		var tops: Array[int] = []
		var n0 := mb.v.size()
		for i in n0:
			if mb.nm[i].y > 0.45 and mb.v[i].y > 0.55:
				tops.append(i)
		var fc := lin(flower)
		var blossom := U.sphere(0.11, 5, 3)
		for f in mini(flowers, tops.size()):
			var i: int = tops[rng.randi() % tops.size()]
			_mb_put(mb, blossom, Transform3D(Basis().scaled(Vector3(1, 0.7, 1)), mb.v[i] + mb.nm[i] * 0.04), fc)
	return _with_lods(mb.commit())


## Soft rounded boulder; cap > 0 paints a snow cap on the upward faces.
static func boulder(seed_val: int, c: Color, stretch := Vector3(1.3, 0.75, 1.0), cap := Color(0, 0, 0, 0)) -> ArrayMesh:
	var lib := "boulder_%d" % posmod(seed_val, 4)
	if not _has(lib):
		return _proc_boulder(seed_val, c, stretch, cap)
	var lo := c.darkened(0.25)
	var hi := c.lightened(0.12)
	var capc := cap.darkened(0.04)
	var mb := MB.new()
	_lib_into(mb, lib, func(_part: int, g: float, ao: float, _pat: float, _p: Vector3, n: Vector3) -> Color:
		var col := lo.lerp(hi, smoothstep(0.0, 0.85, g))
		if cap.a > 0.0:
			col = col.lerp(capc, smoothstep(0.45, 0.75, n.y) * smoothstep(0.35, 0.65, g))
		return _shade(lin(col), _occ(ao, 0.45)),
		Transform3D(Basis().scaled(Vector3(stretch.x, stretch.y / 0.8, stretch.z)), Vector3.ZERO))
	return _with_lods(mb.commit())


## Group of soft boulders of different sizes.
static func rock_cluster(seed_val: int, c: Color) -> ArrayMesh:
	var lib := "rocks_%d" % posmod(seed_val, 2)
	if not _has(lib):
		return _proc_rock_cluster(seed_val, c)
	var lo := c.darkened(0.3)
	var hi := c.lightened(0.1)
	var mb := MB.new()
	_lib_into(mb, lib, func(_part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		return _shade(lin(lo.lerp(hi, smoothstep(0.0, 0.7, g))), _occ(ao, 0.5)))
	return _with_lods(mb.commit())


## Stacked hoodoo / rock spire (desert landmark), soft shelves with banded colours.
static func spire(seed_val: int, a: Color, b: Color) -> ArrayMesh:
	var lib := "spire_%d" % posmod(seed_val, 3)
	if not _has(lib):
		return _proc_spire(seed_val, a, b)
	var mb := MB.new()
	_lib_into(mb, lib, func(_part: int, g: float, ao: float, pat: float, _p: Vector3, _n: Vector3) -> Color:
		var col := a.lerp(b, smoothstep(0.25, 0.75, pat))
		col = col.darkened(0.18).lerp(col.lightened(0.08), smoothstep(0.0, 0.5, g))
		return _shade(lin(col), _occ(ao, 0.5)))
	return _with_lods(mb.commit())


## Smooth saguaro with curved arms, soft rib stripes and blossoms.
static func saguaro(seed_val: int) -> ArrayMesh:
	var lib := "saguaro_%d" % posmod(seed_val * 3 + (seed_val >> 2), 4)
	if not _has(lib):
		return _proc_saguaro(seed_val)
	var g0 := Color(0.33, 0.6, 0.3)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, pat: float, _p: Vector3, _n: Vector3) -> Color:
		if part == 2:
			return lin(Color(1.0, 0.45, 0.65))
		var col := g0.darkened(0.12).lerp(g0.lightened(0.06), smoothstep(0.0, 0.8, g))
		col = col.darkened(0.2 * (1.0 - pat))
		return _shade(lin(col), _occ(ao, 0.45)))
	return _with_lods(mb.commit())


## Prickly-pear: fused soft pads with yellow blossoms.
static func pad_cactus(seed_val: int) -> ArrayMesh:
	var lib := "pad_%d" % posmod(seed_val, 2)
	if not _has(lib):
		return _proc_pad_cactus(seed_val)
	var g0 := Color(0.42, 0.66, 0.32)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		if part == 2:
			return lin(Color(1.0, 0.85, 0.25))
		return _shade(lin(g0.darkened(0.2).lerp(g0.lightened(0.1), smoothstep(0.0, 0.9, g))), _occ(ao, 0.5)))
	return _with_lods(mb.commit())


## Chibi fans: big round head with eyes, cheeks and a mouth, soft pear body, mitten hands.
## Six poses (0 cheer, 1 wave, 2 clap in a bobble hat and scarf, 3 round-eared critter with a
## pennant, 4 holding a star sign, 5 fist pump in a cap), each with its own skin, hair and
## trousers. UV.x = 1 marks the shirt, sleeves, pennant and sign frame (tinted per instance by
## the spectator shader through INSTANCE_CUSTOM). Faces +Z like the old one.
const FAN_LOOKS := [
	# skin, hair / hat, trousers, shoes
	[Color(1.0, 0.82, 0.66), Color(0.3, 0.2, 0.12), Color(0.2, 0.25, 0.42), Color(0.42, 0.22, 0.16)],
	[Color(0.86, 0.62, 0.45), Color(0.72, 0.32, 0.16), Color(0.3, 0.45, 0.68), Color(0.94, 0.94, 0.96)],
	[Color(1.0, 0.86, 0.76), Color(0.16, 0.62, 0.66), Color(0.42, 0.42, 0.5), Color(0.45, 0.26, 0.18)],
	[Color(0.96, 0.74, 0.44), Color(0.96, 0.74, 0.44), Color(0.36, 0.3, 0.26), Color(0.5, 0.33, 0.2)],
	[Color(0.56, 0.36, 0.25), Color(0.12, 0.1, 0.12), Color(0.24, 0.27, 0.36), Color(0.85, 0.25, 0.25)],
	[Color(0.98, 0.76, 0.58), Color(1.0, 0.55, 0.16), Color(0.34, 0.4, 0.3), Color(0.94, 0.94, 0.96)],
]


static func spectator_variants() -> int:
	return FAN_LOOKS.size() if _has("fan_%d" % (FAN_LOOKS.size() - 1)) else 2


static func spectator(variant := 0) -> ArrayMesh:
	var lib := "fan_%d" % posmod(variant, spectator_variants())
	if not _has(lib):
		return _proc_spectator()
	var look: Array = FAN_LOOKS[posmod(variant, FAN_LOOKS.size())]
	var skin: Color = look[0]
	var blush := skin.lerp(Color(1.0, 0.42, 0.5), 0.55)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, _pat: float, _p: Vector3, n: Vector3) -> Color:
		var col := Color.WHITE
		match part:
			0:
				col = blush
			1:
				col = Color(0.95, 0.95, 0.95)
			2:
				col = (look[1] as Color).lightened(0.1 * smoothstep(0.3, 0.9, n.y))
			3:
				col = skin
			4:
				col = (look[2] as Color).darkened(0.3 * (1.0 - smoothstep(0.0, 0.25, g)))
			5:
				return lin(Color(0.1, 0.07, 0.09))
			6:
				return lin(Color(0.98, 0.98, 0.96))
			7:
				col = look[3]
		return _shade(lin(col), _occ(ao, 0.4)),
		Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO),
		func(part: int) -> Vector2: return Vector2(1.0 if part == 1 else 0.0, 0.0))
	return _with_lods(mb.commit())


## Gives a built mesh automatic distance LODs (the same simplifier Godot runs on imported
## models), so instanced props far from the camera draw only a fraction of their triangles.
## LODs keep the source vertices, so the data painted into colours and UVs survives.
static func _with_lods(m: ArrayMesh) -> ArrayMesh:
	if m == null or m.get_surface_count() == 0:
		return m
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		im.add_surface(m.surface_get_primitive_type(s), m.surface_get_arrays(s), [], {}, m.surface_get_material(s))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## Conifer: soft stacked skirts with scalloped, drooping rims and smooth normals.
## snow > 0 paints the upper part of each tier white (no extra geometry).
static func _lathe_pine(seed_val: int, light: Color, dark: Color, snow := 0.0, tiers := 5) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mb := MB.new()
	var bark := Color(0.42, 0.28, 0.18)
	_lathe(mb, [Vector2(0.17, 2.6), Vector2(0.21, 1.0), Vector2(0.3, 0.05), Vector2(0.42, -0.3)], 6,
		func(i: int, _k: int) -> Color: return lin(bark.darkened(0.1 * i)))
	var y := 1.6
	var snow_c := Color(0.96, 0.98, 1.0)
	for t in tiers:
		var f := float(t) / tiers
		var r := lerpf(2.8, 0.95, f) * rng.randf_range(0.92, 1.08)
		var h := lerpf(2.6, 1.7, f)
		var col := dark.lerp(light, f * 0.8 + 0.1)
		var segs := 10
		var prof := [Vector2(0.0, y + h), Vector2(r * 0.5, y + h * 0.45), Vector2(r, y - 0.22), Vector2(r * 0.25, y + 0.2)]
		var cols := [col.lightened(0.12), col, col.darkened(0.12), dark.darkened(0.4)]
		if snow > 0.0:
			cols[0] = cols[0].lerp(snow_c, snow)
			cols[1] = cols[1].lerp(snow_c.darkened(0.03), snow * 0.9)
		var ph := rng.randf() * TAU
		_lathe(mb, prof, segs,
			func(i: int, k: int) -> Color:
				var c: Color = cols[i]
				if i == 2 and k % 2 == 1:
					c = c.darkened(0.08)
				return lin(c),
			func(i: int, k: int) -> float:
				# scalloped rim: every other rim point tucks in and lifts
				if i == 2:
					return 1.0 if k % 2 == 0 else 0.84
				return 1.0,
			Transform3D(Basis(Vector3.UP, ph), Vector3.ZERO))
		y += h * 0.62
	return mb.commit()


## Squat ribbed barrel cactus with a crown of blossoms (smooth lathe).
static func _lathe_barrel(seed_val: int) -> ArrayMesh:
	var mb := MB.new()
	var g0 := Color(0.3, 0.55, 0.28)
	var prof := [Vector2(0.0, 1.02), Vector2(0.24, 0.97), Vector2(0.45, 0.8), Vector2(0.54, 0.52), Vector2(0.53, 0.22), Vector2(0.44, -0.1)]
	_lathe(mb, prof, 24,
		func(i: int, k: int) -> Color:
			var c := g0.darkened(0.15).lerp(g0.lightened(0.08), float(prof.size() - 1 - i) / (prof.size() - 1))
			return lin(c.darkened(0.18) if k % 2 == 1 else c),
		func(i: int, k: int) -> float: return 0.88 if k % 2 == 1 and i > 0 else 1.0)
	var fc := Color(1.0, 0.75, 0.15) if seed_val % 2 == 0 else Color(1.0, 0.4, 0.55)
	var blossom := U.sphere(0.09, 6, 4)
	for k in 5:
		var a := TAU * k / 5.0
		_mb_put(mb, blossom, Transform3D(Basis().scaled(Vector3(1, 0.75, 1)), Vector3(cos(a) * 0.17, 1.0, sin(a) * 0.17)), lin(fc))
	return mb.commit()


## Stack of soft rounded tyres (one smooth lathe); the instance colour tints the painted bands.
static func _lathe_tyre_stack(levels := 4) -> ArrayMesh:
	var mb := MB.new()
	var prof: Array = []
	var cols: Array = []
	var dy := 0.4
	var top := levels * dy + 0.02
	# top: inner hole edge, then down the outside tyre by tyre
	prof.append(Vector2(0.38, top - 0.25))
	cols.append(Color(0.03, 0.03, 0.035))
	prof.append(Vector2(0.44, top - 0.02))
	cols.append(Color(0.06, 0.06, 0.07))
	for k in range(levels - 1, -1, -1):
		var yc := 0.02 + k * dy + dy * 0.5
		var c := Color(0.08, 0.08, 0.09) if k % 2 == 0 else Color(0.95, 0.95, 0.95)
		for q in [[0.66, 0.2], [0.86, 0.15], [0.93, 0.0], [0.86, -0.15], [0.66, -0.2]]:
			if k < levels - 1 and q[1] > 0.19:
				continue   # shared crease with the tyre above
			prof.append(Vector2(q[0], yc + q[1] * dy / 0.4))
			cols.append(c)
	_lathe(mb, prof, 12, func(i: int, _k: int) -> Color: return lin(cols[i]))
	return mb.commit()


## Beach umbrella: smooth domed striped canopy (instance colour tints the stripes), pole, towel.
static func _lathe_umbrella() -> ArrayMesh:
	var mb := MB.new()
	var segs := 12
	var prof := [Vector2(0.0, 2.55), Vector2(0.75, 2.42), Vector2(1.25, 2.16), Vector2(1.45, 1.98)]
	for s in segs:
		# each stripe gets its own vertices so the colours stay crisp
		var c := Color.WHITE if s % 2 == 0 else Color(0.25, 0.25, 0.25)
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		var rows: Array = []
		for i in prof.size():
			var pt: Vector2 = prof[i]
			var row: Array[int] = []
			for a in [a0, a1]:
				var dir := Vector3(cos(a), 0, sin(a))
				var n := (Vector3.UP + dir * (pt.x / 1.45) * 0.9).normalized()
				row.append(mb.add(dir * pt.x + Vector3(0, pt.y, 0), n, Vector2.ZERO, c))
			rows.append(row)
		for i in prof.size() - 1:
			mb.quad(rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0])
	_mb_put(mb, U.cyl(0.03, 0.03, 2.5, 6), Transform3D(Basis(), Vector3(0, 1.25, 0)), Color(0.9, 0.9, 0.9))
	_mb_put(mb, U.box(Vector3(0.8, 0.02, 1.7)), Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.9, 0.02, 0.4)), Color(0.95, 0.95, 0.95))
	return mb.commit()


## Box with softly rounded edges and corners (radius r), smooth normals. Built from a UV
## sphere whose octants are pushed out to the box corners, so it costs 2*segs*rings triangles.
static func rounded_box(size: Vector3, r: float, segs := 16, rings := 8, c := Color.WHITE) -> ArrayMesh:
	var half := size * 0.5
	r = minf(r, minf(half.x, minf(half.y, half.z)) * 0.98)
	var inner := half - Vector3(r, r, r)
	var mb := MB.new()
	# quarter-sphere patches per quadrant; doubled equator row and quadrant columns become the flat faces
	var cols_per_q := segs >> 2
	var rows_per_h := rings >> 1
	var grid: Array = []
	for i in rows_per_h * 2 + 2:
		var hemi := 1.0 if i <= rows_per_h else -1.0
		var j := i if i <= rows_per_h else i - 1
		var lat := PI * 0.5 - PI * float(j) / rings
		var row: Array[int] = []
		for q in 4:
			for kq in cols_per_q + 1:
				var lon := TAU * float(q * cols_per_q + kq) / segs
				var d := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
				var sx := 1.0 if q == 0 or q == 3 else -1.0
				var sz := 1.0 if q < 2 else -1.0
				var p := Vector3(inner.x * sx, inner.y * hemi, inner.z * sz) + d * r
				row.append(mb.add(p, d.normalized(), Vector2.ZERO, c))
		grid.append(row)
	var w := 4 * (cols_per_q + 1)
	for i in grid.size() - 1:
		var r0: Array = grid[i]
		var r1: Array = grid[i + 1]
		for k in w:
			var k1 := (k + 1) % w
			mb.quad(r0[k], r0[k1], r1[k1], r1[k])
	# flat top and bottom caps between the four corner points
	for row in [grid[0], grid[grid.size() - 1]]:
		var cq: Array = []
		for q in 4:
			cq.append(row[q * (cols_per_q + 1)])
		mb.quad(cq[0], cq[1], cq[2], cq[3])
	return mb.commit()


## Pop-up tent: puffy rounded canopy (square-ish lathe) with a white valance on four legs.
static func _lathe_tent(c: Color, size := 3.0) -> ArrayMesh:
	var mb := MB.new()
	var h := 2.3
	for sv in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_mb_put(mb, U.cyl(0.045, 0.045, h, 6), Transform3D(Basis(), Vector3(sv.x * size * 0.5, h * 0.5, sv.y * size * 0.5)), lin(Color(0.85, 0.85, 0.88)))
	var r := size * 0.55
	var prof := [Vector2(0.0, h + 1.05), Vector2(r * 0.2, h + 1.0), Vector2(r * 0.55, h + 0.68), Vector2(r * 0.9, h + 0.22), Vector2(r * 1.02, h + 0.02), Vector2(r * 1.02, h - 0.34)]
	var lc := lin(c)
	var lw := lin(c.lerp(Color.WHITE, 0.85))
	_lathe(mb, prof, 16,
		func(i: int, k: int) -> Color:
			if i >= 4:
				return lw if k % 2 == 0 else lc
			return _shade(lc, 1.0 + 0.08 * float(4 - i) / 4.0),
		func(_i: int, k: int) -> float:
			var a := TAU * k / 16.0 + PI * 0.25
			return 1.0 / maxf(absf(cos(a)), absf(sin(a))),
		Transform3D(Basis(Vector3.UP, -PI * 0.25), Vector3.ZERO))
	return mb.commit()


# ------------------------------------------------------------------ sculpted conifers, palms, desert plants

## Conifer: stacked soft skirts with drooping lobed rims on a flared trunk. snow > 0 paints
## snow where it would settle (the mesh's A channel marks upward faces open to the sky).
static func pine(seed_val: int, light: Color, dark: Color, snow := 0.0, tiers := 5) -> ArrayMesh:
	var v := 1 if tiers <= 4 else (2 if tiers >= 6 else posmod(seed_val, 2) * 2)
	var lib := "pine_%d" % v
	if not _has(lib):
		return _lathe_pine(seed_val, light, dark, snow, tiers)
	var bark := Color(0.42, 0.28, 0.18)
	var snow_c := Color(0.96, 0.98, 1.0)
	var snow_shade := Color(0.78, 0.84, 0.95)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, pat: float, _p: Vector3, n: Vector3) -> Color:
		if part == 0:
			return _wood(bark, g, ao)
		# lighter where the skirts face up, darker on the undersides
		var c := dark.darkened(0.15).lerp(light, smoothstep(0.0, 1.0, g) * 0.6 + smoothstep(-0.2, 0.7, n.y) * 0.4)
		if snow > 0.0:
			var m := smoothstep(0.12, 0.6, pat) * snow
			c = c.lerp(snow_shade.lerp(snow_c, smoothstep(0.3, 0.9, n.y)), m)
		return _shade(lin(c), _occ(ao, 0.5)))
	return _with_lods(mb.commit())


const PALM_SHAPES := [Vector2(7.5, 1.6), Vector2(9.0, 2.4), Vector2(6.5, 0.9)]


## Curved palm: ringed trunk that swells at each node, chunky lobed fronds and coconuts.
static func palm(seed_val: int, height := 7.5, bend := 1.6, frond_light := Color(0.5, 0.85, 0.25), frond_dark := Color(0.12, 0.5, 0.18)) -> ArrayMesh:
	var v := 0
	for k in PALM_SHAPES.size():
		if absf((PALM_SHAPES[k] as Vector2).y - bend) < absf((PALM_SHAPES[v] as Vector2).y - bend):
			v = k
	var lib := "palm_%d" % v
	if not _has(lib):
		return _proc_palm(seed_val, height, bend, frond_light, frond_dark)
	var s := height / (PALM_SHAPES[v] as Vector2).x
	var ring_a := Color(0.5, 0.35, 0.22)
	var ring_b := Color(0.72, 0.55, 0.36)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, pat: float, _p: Vector3, n: Vector3) -> Color:
		match part:
			0:
				var c := ring_a.lerp(ring_b, smoothstep(0.2, 0.9, pat)).lerp(ring_b.lightened(0.1), g * 0.3)
				return _shade(lin(c), _occ(ao, 0.55))
			2:
				return _shade(lin(Color(0.45, 0.32, 0.15)), _occ(ao, 0.5))
		var c := frond_dark.lerp(frond_light, smoothstep(0.0, 0.85, g) * 0.5 + smoothstep(-0.3, 0.8, n.y) * 0.5)
		return _shade(lin(c), _occ(ao, 0.45)),
		Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3.ZERO))
	return _with_lods(mb.commit())


## Squat ribbed barrel cactus with a crown of blossoms.
static func barrel_cactus(seed_val: int) -> ArrayMesh:
	var lib := "barrel_%d" % posmod(seed_val, 2)
	if not _has(lib):
		return _lathe_barrel(seed_val)
	var g0 := Color(0.3, 0.55, 0.28)
	var fc := Color(1.0, 0.75, 0.15) if seed_val % 2 == 0 else Color(1.0, 0.4, 0.55)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, pat: float, _p: Vector3, _n: Vector3) -> Color:
		if part == 2:
			return lin(fc)
		var c := g0.darkened(0.15).lerp(g0.lightened(0.08), smoothstep(0.0, 0.9, g))
		c = c.darkened(0.22 * (1.0 - smoothstep(0.2, 0.8, pat)))
		return _shade(lin(c), _occ(ao, 0.45)))
	return _with_lods(mb.commit())


## Dry desert shrub: twiggy stems with soft fused puffs.
static func desert_shrub(seed_val: int, c := Color(0.62, 0.62, 0.32)) -> ArrayMesh:
	var lib := "shrub_%d" % posmod(seed_val, 2)
	if not _has(lib):
		return _proc_desert_shrub(seed_val, c)
	var mb := MB.new()
	_lib_into(mb, lib, func(part: int, g: float, ao: float, _pat: float, _p: Vector3, n: Vector3) -> Color:
		if part == 0:
			return _wood(Color(0.45, 0.33, 0.22), g, ao)
		var col := c.darkened(0.22).lerp(c.lightened(0.12), smoothstep(0.0, 1.0, g) * 0.5 + smoothstep(-0.2, 0.8, n.y) * 0.5)
		return _shade(lin(col), _occ(ao, 0.5)))
	return _with_lods(mb.commit())

# ------------------------------------------------------------------ sculpted set pieces
# Built in Blender (tools/blender/props_setpieces.py) with bevelled, rounded, smooth-shaded
# forms; painted here from a palette indexed by part id. Each falls back to the older
# procedural mesh when assets/models/props/setpieces.glb is missing.

## Paint a set piece into `mb`: pal[part] is an sRGB colour; AO darkens crevices, and the
## height gradient adds a gentle light-at-the-top falloff (shade 0 = flat colour).
static func setpiece_into(mb: MB, lib_name: String, pal: Array, xf := Transform3D(), ao_k := 0.45, shade := 0.12) -> void:
	var lp: Array = []
	for c in pal:
		lp.append(lin(c))
	_lib_into(mb, lib_name, func(part: int, g: float, ao: float, _pat: float, _p: Vector3, _n: Vector3) -> Color:
		var c: Color = lp[clampi(part, 0, lp.size() - 1)]
		return _shade(c, _occ(ao, ao_k) * (1.0 - shade + shade * g)),
		xf)


## A whole set piece as its own mesh (null when the library lacks it).
static func setpiece(lib_name: String, pal: Array, xf := Transform3D(), lods := false) -> ArrayMesh:
	if not _has(lib_name):
		return null
	var mb := MB.new()
	setpiece_into(mb, lib_name, pal, xf)
	return _with_lods(mb.commit()) if lods else mb.commit()


## Sculpted sandstone arch (legs at local x = +-15, crown about 15 m up) with soft strata bands,
## placed by xf. Returns null when the library lacks it.
static func rock_arch(rk: Color, xf: Transform3D) -> ArrayMesh:
	if not _has("rock_arch"):
		return null
	var a := lin(rk.lightened(0.1))
	var b := lin(rk)
	var sand := lin(rk.lerp(Color(0.95, 0.72, 0.5), 0.3))
	var mb := MB.new()
	_lib_into(mb, "rock_arch", func(_part: int, g: float, ao: float, pat: float, _p: Vector3, n: Vector3) -> Color:
		var col := a.lerp(b, smoothstep(0.3, 0.7, pat)).lerp(sand, smoothstep(0.55, 0.9, n.y) * 0.6)
		col = col.darkened(0.1 * (1.0 - g))
		return _shade(col, _occ(ao, 0.5)),
		xf)
	return mb.commit()


## Stack of four fat rounded tyres; the instance colour tints the white tyres.
static func tyre_stack(levels := 4) -> ArrayMesh:
	if levels != 4 or not _has("tyre_stack"):
		return _lathe_tyre_stack(levels)
	return setpiece("tyre_stack", [Color(0.07, 0.07, 0.08), Color(0.95, 0.95, 0.95)], Transform3D(), true)


## Beach umbrella: scalloped striped dome (instance colour tints the stripes), pole, towel.
static func umbrella() -> ArrayMesh:
	if not _has("umbrella"):
		return _lathe_umbrella()
	return setpiece("umbrella", [Color.WHITE, Color(0.25, 0.25, 0.25), Color(0.9, 0.9, 0.9), Color(0.95, 0.85, 0.4)], Transform3D(), true)


## Pop-up gazebo: puffy canopy in colour c, scalloped valance, rounded legs, weighted feet.
static func tent(c: Color, size := 3.0) -> ArrayMesh:
	if not _has("tent"):
		return _lathe_tent(c, size)
	var k := size / 3.0
	return setpiece("tent", [c, c.lerp(Color.WHITE, 0.85), Color(0.85, 0.85, 0.88), Color(0.3, 0.3, 0.34)], Transform3D(Basis().scaled(Vector3(k, 1, k)), Vector3.ZERO))


## Snowman with a scarf, bobble hat, carrot nose and twig arms.
static func snowman() -> ArrayMesh:
	if not _has("snowman"):
		return _proc_snowman()
	return setpiece("snowman", [Color(0.97, 0.98, 1.0), Color(1.0, 0.55, 0.12), Color(0.9, 0.18, 0.25), Color(0.16, 0.24, 0.5), Color(0.1, 0.1, 0.12), Color(0.42, 0.28, 0.18)])


## Log cabin with a snowy roof, stone chimney and warm windows.
static func cabin(wall: Color, roof: Color) -> ArrayMesh:
	if not _has("cabin"):
		return _proc_cabin(wall, roof)
	return setpiece("cabin", [wall, roof, Color(0.96, 0.98, 1.0), Color(0.55, 0.52, 0.52), Color(1.0, 0.8, 0.42), wall.darkened(0.45), wall.lightened(0.25)])


## Ranch wind pump with a bladed wheel, tail vane and water tank.
static func windmill() -> ArrayMesh:
	if not _has("windmill"):
		return _proc_windmill()
	return setpiece("windmill", [Color(0.75, 0.75, 0.78), Color(0.94, 0.94, 0.96), Color(0.85, 0.3, 0.25), Color(0.55, 0.6, 0.65)])


## Village hut: rounded walls, puffy roof, door and windows.
static func hut(wall: Color, roof: Color) -> ArrayMesh:
	if not _has("hut"):
		return _proc_hut(wall, roof)
	return setpiece("hut", [wall, roof, wall.darkened(0.5), Color(0.6, 0.85, 1.0), wall.darkened(0.12)])
