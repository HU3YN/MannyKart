class_name KartModel
extends Node3D
## Kart + driver. Karts are assembled from sculpted Blender parts
## (assets/models/karts, tools/blender/kart_*.py) and racers load from
## assets/models/racers/<name>.glb; both are baked at load into ONE shared
## vertex-coloured material (colour, roughness, metalness, surface kind, sheen
## and glow travel per vertex, kart paint slots come from a per-kart uniform), so
## every moving part is a single surface with runtime LODs. Racers without a
## .glb (and BLOOP_PROCEDURAL=1) use the procedural _drv_* / _kart_* builders.

const NUM_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
const SW_TILT := 1.15
const SW_R := 0.15

var wheel_fl: Node3D
var wheel_fr: Node3D
var wheel_rl: Node3D
var wheel_rr: Node3D
var steer_fl: Node3D
var steer_fr: Node3D
var body_root: Node3D
var driver: Node3D
var head: Node3D
var exhaust_points: Array[Node3D] = []
var rear_wheel_points: Array[Node3D] = []
var steering_wheel: Node3D
## Cockpit anchors for drivers (added at the end of build(); read-only for driver rigs).
## seat_anchor: seat contact point under body_root, -Z forward, +Y up. It moves with the
## rendered body (drift slide, roll, pitch, squash, spin-out) but not with the built-in
## driver's own lean. wheel_anchor: steering wheel pivot (tilted, does not turn).
## grip_l / grip_r: hand grips on the rim; they turn with the steering wheel.
var seat_anchor: Marker3D
var wheel_anchor: Marker3D
var grip_l: Marker3D
var grip_r: Marker3D
## Animated driver from assets/drivers/<driver_key>/driver.tscn, or null.
var driver_rig: DriverRig
var racer_name := ""

var wheel_spin := 0.0
var _rolling := -1.  # Ensure the first stationary frame initializes the material.

# layout, filled in by the chassis builders
var _wheel_defs: Array = []
var _seat := Vector3.ZERO
var _sw_pos := Vector3.ZERO
var _d: Dictionary = {}

# looks (colour + surface type) for the racer being built
var m_paint: Look
var m_paint2: Look
var m_second: Look
var m_trim: Look
var m_chrome: Look
var m_metal: Look
var m_dark: Look
var m_carbon: Look
var m_tire: Look
var m_rim: Look
var m_white: Look
var m_black: Look
var m_hl: Look
var m_tl: Look
var m_seat: Look
var m_frame: Look
var m_mouth: Look
var m_spark: Look
var m_gloss: Look

# animation state
var _t := 0.0
var _bike := false
var _wr: Array[float] = [0.3, 0.3, 0.35, 0.35]
var _head_base := Vector3.ZERO
var _wood_rim := false
var grid_gaze := Vector3.ZERO  # directed glance during the skippable grid portrait
var _head_rot0 := Vector3.ZERO
var _driver_rot := Vector3.ZERO
var _sp := Vector2.ZERO
var _sv := Vector2.ZERO
var _last_speed := 0.0
var _lean := 0.0
var _hlead := 0.0          # smoothed corner amount for the head's sideways lead
var _eyes: Array[Node3D] = []
var _blink_t := 2.0
var _wob: Array[Dictionary] = []
var _style: Dictionary = {}
# reactions and life (see animate / react)
var _drv_base := Vector3.ZERO
var _drift := 0.0          # 0..1 blend while drifting; side in _drift_side
var _drift_side := 0.0
var _joy := 0.0            # seconds left of a happy reaction
var _joy_len := 1.0
var _joy_amp := 0.0
var _cheer := false        # finished the race: celebrate every so often
var _cheer_t := 0.0
var _dizzy := 0.0          # seconds left of seeing stars
var _look := 0.0           # look-back blend
var _glance := Vector2.ZERO
var _glance_to := Vector2.ZERO
var _glance_t := 1.5
var _react_cd := 0.0
var _prev := {}            # last seen kart state (boost, spin, place, finished)
# own random stream for idle glances, so cosmetic animation never shifts the game's RNG
static var _rng := RandomNumberGenerator.new()

static var _geo: Dictionary = {}
static var _looks: Dictionary = {}
static var _mat: ShaderMaterial

## Per-material shading for every kart and racer surface (enamel paint,
## soft cloth, skin and fur, metal glints, matte tyres); the vertex format is described there.
const SHADER := preload("res://shaders/kart_model.gdshader")
const SCATTER := preload("res://shaders/driver_scatter.gdshader")


## Surface kinds: each one has its own light signature and fine detail in
## shaders/kart_model.gdshader (packed per vertex as UV2.x = coat + 2 * kind).
enum { K_GEN, K_PAINT, K_PLASTIC, K_METAL, K_RUBBER, K_TREAD, K_WALL, K_FABRIC, K_SKIN, K_FUR, K_GLOSS, K_GLOW, K_MOUTH }


## A surface look: colour plus how light sits on it.
class Look:
	var col: Color
	var p: Vector2
	var q: Vector2


## rough is the roughness of the sun highlight; kind -1 guesses the kind from the values.
static func L(col: Color, rough := 0.55, metal := 0.0, coat := 0.0, rim := 0.0, emit := 0.0, kind := -1) -> Look:
	if kind < 0:
		kind = _guess_kind(rough, metal, coat, rim, emit)
	var key := "%s|%.2f|%.2f|%.2f|%.2f|%.2f|%d" % [col.to_html(false), rough, metal, coat, rim, emit, kind]
	if _looks.has(key):
		return _looks[key]
	var lk := Look.new()
	lk.col = Color(col.r, col.g, col.b, clampf(emit / 4.0, 0.0, 1.0))
	lk.p = Vector2(rough, metal)
	lk.q = Vector2(coat + 2.0 * kind, rim)
	_looks[key] = lk
	return lk


static func _guess_kind(rough: float, metal: float, coat: float, rim: float, emit: float) -> int:
	if emit > 0.0:
		return K_GLOW
	if coat >= 0.5:
		return K_GLOSS
	if metal >= 0.5:
		return K_METAL
	if rough >= 0.88:
		return K_RUBBER
	if rim >= 0.2:
		return K_FABRIC
	return K_PLASTIC


static func LE(col: Color, energy := 2.0) -> Look:
	return L(col, 0.4, 0.0, 0.0, 0.0, energy)


## Soft cloth / felt: broad soft light, no hotspot, fine woven grain.
static func fabric(col: Color, rough := 0.85, sheen := 0.3) -> Look:
	return L(col, maxf(rough, 0.8), 0.0, 0.0, maxf(sheen, 0.22), 0.0, K_FABRIC)


## Skin: soft and velvety, broad light-to-shade transition.
static func skin(col: Color, rough := 0.8, sheen := 0.35) -> Look:
	return L(col, maxf(rough, 0.75), 0.0, 0.0, maxf(sheen, 0.25), 0.0, K_SKIN)


## Fur and hair: soft, with fine strands that follow the form.
static func fur_look(col: Color, rough := 0.82, sheen := 0.3) -> Look:
	return L(col, maxf(rough, 0.7), 0.0, 0.0, maxf(sheen, 0.22), 0.0, K_FUR)


## Kart enamel. The clearcoat reflection is added by the course material.
static func lacquer(col: Color, rough := 0.3) -> Look:
	return L(col, clampf(rough + 0.05, 0.3, 0.42), 0.0, 0.0, 0.06, 0.0, K_PAINT)


## Toy plastic: soft satin, between paint and cloth.
static func plastic(col: Color, rough := 0.4) -> Look:
	return L(col, clampf(rough + 0.15, 0.46, 0.62), 0.0, 0.0, 0.06, 0.0, K_PLASTIC)


## Metal fittings: small sharp flashes, tinted by the metal's own colour.
static func metal(col: Color, rough := 0.15) -> Look:
	return L(col, clampf(rough + 0.04, 0.14, 0.3), 1.0, 0.0, 0.0, 0.0, K_METAL)


static func shared_material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
	# SceneTree review scripts compile before autoload names are available.
	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	var scatter: bool = game != null and game.ultra_lighting()
	var target := SCATTER if scatter else SHADER
	if _mat.shader != target:
		_mat.shader = target
	return _mat


# ============================================================ mesh merging

class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()

	func add(p: Vector3, nn: Vector3) -> int:
		v.append(p)
		n.append(nn)
		return v.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		var nn := n[a] + n[b] + n[c]
		if (v[b] - v[a]).cross(v[c] - v[a]).dot(nn) > 0.0:
			idx.append(a)
			idx.append(c)
			idx.append(b)
		else:
			idx.append(a)
			idx.append(b)
			idx.append(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func arrays() -> Array:
		return [v, n, PackedVector2Array(), idx]


class Group:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func append(geo: Array, t: Transform3D, lk: Look) -> void:
		var gv: PackedVector3Array = geo[0]
		var gn: PackedVector3Array = geo[1]
		var gi: PackedInt32Array = geo[3]
		var base := v.size()
		var cnt_v := gv.size()
		v.append_array(t * gv)
		var nb := t.basis.inverse().transposed()
		for nn: Vector3 in gn:
			n.append((nb * nn).normalized())
		if geo.size() > 4:
			var gc: PackedColorArray = geo[4]
			for c: Color in gc:
				col.append(Color(lk.col.r * c.r, lk.col.g * c.g, lk.col.b * c.b, lk.col.a))
		else:
			var tc := PackedColorArray()
			tc.resize(cnt_v)
			tc.fill(lk.col)
			col.append_array(tc)
		var tp := PackedVector2Array()
		tp.resize(cnt_v)
		tp.fill(lk.p)
		uv.append_array(tp)
		tp.fill(lk.q)
		uv2.append_array(tp)
		var flip := t.basis.determinant() < 0.0
		var cnt := gi.size()
		for k in range(0, cnt, 3):
			idx.append(gi[k] + base)
			if flip:
				idx.append(gi[k + 2] + base)
				idx.append(gi[k + 1] + base)
			else:
				idx.append(gi[k + 1] + base)
				idx.append(gi[k + 2] + base)


	func append_raw(gv: PackedVector3Array, gn: PackedVector3Array, gi: PackedInt32Array, t: Transform3D, c: Color, p: Vector2, q: Vector2) -> void:
		var base := v.size()
		var cnt_v := gv.size()
		v.append_array(t * gv)
		var nb := t.basis.inverse().transposed()
		if gn.size() == cnt_v:
			for nn: Vector3 in gn:
				n.append((nb * nn).normalized())
		else:
			for i in cnt_v:
				n.append(Vector3.UP)
		var tc := PackedColorArray()
		tc.resize(cnt_v)
		tc.fill(c)
		col.append_array(tc)
		var tp := PackedVector2Array()
		tp.resize(cnt_v)
		tp.fill(p)
		uv.append_array(tp)
		tp.fill(q)
		uv2.append_array(tp)
		var flip := t.basis.determinant() < 0.0
		for k in range(0, gi.size(), 3):
			idx.append(gi[k] + base)
			if flip:
				idx.append(gi[k + 2] + base)
				idx.append(gi[k + 1] + base)
			else:
				idx.append(gi[k + 1] + base)
				idx.append(gi[k + 2] + base)


class Batch:
	var g := Group.new()
	var stack: Array[Transform3D] = [Transform3D.IDENTITY]

	func push(t: Transform3D) -> void:
		stack.append(stack[stack.size() - 1] * t)

	func pop() -> void:
		stack.pop_back()

	func add(geo: Array, m: Look, t := Transform3D.IDENTITY) -> void:
		g.append(geo, stack[stack.size() - 1] * t, m)

	func is_empty() -> bool:
		return g.idx.is_empty()

	func commit() -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = build_mesh()
		return mi

	func build_mesh() -> ArrayMesh:
		var am := ArrayMesh.new()
		if g.idx.is_empty():
			return am
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		arr[Mesh.ARRAY_COLOR] = g.col
		arr[Mesh.ARRAY_TEX_UV] = g.uv
		arr[Mesh.ARRAY_TEX_UV2] = g.uv2
		arr[Mesh.ARRAY_INDEX] = g.idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, KartModel.shared_material())
		return am


# ============================================================ geometry helpers

static func T(p: Vector3, r := Vector3.ZERO, s := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(r) * Basis.from_scale(s), p)


## Transform whose local +Y points along dir.
static func TA(p: Vector3, dir: Vector3, s := Vector3.ONE) -> Transform3D:
	var dn := dir.normalized()
	var q := Quaternion(Vector3.UP, dn) if dn.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	return Transform3D(Basis(q) * Basis.from_scale(s), p)


static func _arr(m: Mesh) -> Array:
	var a := m.surface_get_arrays(0)
	return [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX]]


static func sph(r: float, seg := 20, rings := 10) -> Array:
	var key := "s%.4f_%d_%d" % [r, seg, rings]
	if not _geo.has(key):
		_geo[key] = _arr(U.sphere(r, seg, rings))
	return _geo[key]


static func bx(size: Vector3) -> Array:
	var key := "x%s" % size
	if not _geo.has(key):
		_geo[key] = _arr(U.box(size))
	return _geo[key]


static func cyl(rt: float, rb: float, h: float, seg := 16) -> Array:
	var key := "c%.4f_%.4f_%.4f_%d" % [rt, rb, h, seg]
	if not _geo.has(key):
		_geo[key] = _arr(U.cyl(rt, rb, h, seg))
	return _geo[key]


static func tor(inner: float, outer: float, rings := 24, rs := 8) -> Array:
	var key := "t%.4f_%.4f_%d_%d" % [inner, outer, rings, rs]
	if not _geo.has(key):
		var t := TorusMesh.new()
		t.inner_radius = inner
		t.outer_radius = outer
		t.rings = rings
		t.ring_segments = rs
		_geo[key] = _arr(t)
	return _geo[key]


static func _rc(h: float, inner: float, k: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rr := h - inner
	for i in range(k, -1, -1):
		out.append(-(inner + rr * sin(float(i) / k * PI * 0.5)))
	var mids := int(inner * 2.0 / 0.22)
	for i in range(1, mids):
		out.append(-inner + 2.0 * inner * float(i) / mids)
	for i in range(0, k + 1):
		out.append(inner + rr * sin(float(i) / k * PI * 0.5))
	return out


## Rounded box with smooth normals. taper scales x/y towards the front (-Z),
## keeping the bottom face flat.
static func rbox(size: Vector3, r: float, taper := Vector2.ONE, k := 3) -> Array:
	var key := "b%s_%.4f_%s_%d" % [size, r, taper, k]
	if _geo.has(key):
		return _geo[key]
	var g := Geo.new()
	var h := size * 0.5
	r = clampf(r, 0.002, minf(h.x, minf(h.y, h.z)))
	var inner := h - Vector3.ONE * r
	for axis in 3:
		var ua := (axis + 1) % 3
		var va := (axis + 2) % 3
		var us := _rc(h[ua], inner[ua], k)
		var vs := _rc(h[va], inner[va], k)
		for sgn: float in [-1.0, 1.0]:
			var base := g.v.size()
			for i in us.size():
				for j in vs.size():
					var p := Vector3.ZERO
					p[axis] = sgn * h[axis]
					p[ua] = us[i]
					p[va] = vs[j]
					var c := p.clamp(-inner, inner)
					var nn := (p - c).normalized()
					var q := c + nn * r
					if taper != Vector2.ONE:
						var f := clampf(0.5 - q.z / (2.0 * h.z), 0.0, 1.0)
						var sx := lerpf(1.0, taper.x, f)
						var sy := lerpf(1.0, taper.y, f)
						q.x *= sx
						q.y = -h.y + (q.y + h.y) * sy
						nn = Vector3(nn.x / sx, nn.y / sy, nn.z).normalized()
					g.add(q, nn)
			var m := vs.size()
			for i in us.size() - 1:
				for j in m - 1:
					var a := base + i * m + j
					g.quad(a, a + 1, a + m + 1, a + m)
	var out := g.arrays()
	_geo[key] = out
	return out


## Surface of revolution around Y from a (radius, height) profile, written
## bottom to top (or counter-clockwise when closed).
static func lathe(prof: PackedVector2Array, segs := 20, a0 := 0.0, a1 := TAU, closed := false) -> Array:
	var g := Geo.new()
	var m := prof.size()
	var pn := PackedVector2Array()
	for i in m:
		var ia := (i - 1 + m) % m if closed else maxi(i - 1, 0)
		var ib := (i + 1) % m if closed else mini(i + 1, m - 1)
		var t := (prof[ib] - prof[ia]).normalized()
		pn.append(Vector2(t.y, -t.x))
	for s in segs + 1:
		var ang := lerpf(a0, a1, float(s) / segs)
		var ca := cos(ang)
		var sa := sin(ang)
		for i in m:
			g.add(Vector3(prof[i].x * ca, prof[i].y, prof[i].x * sa), Vector3(pn[i].x * ca, pn[i].y, pn[i].x * sa).normalized())
	var rows := m if closed else m - 1
	for s in segs:
		for i in rows:
			var a := s * m + i
			var b := s * m + (i + 1) % m
			g.quad(a, b, b + m, a + m)
	return g.arrays()


## Tube swept along a polyline (parallel-transport frames).
static func tube(pts: PackedVector3Array, radii: PackedFloat32Array, sides := 8, caps := true) -> Array:
	var g := Geo.new()
	var m := pts.size()
	var prev := Vector3.ZERO
	var w := sides + 1
	for i in m:
		var t := (pts[mini(i + 1, m - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm: Vector3
		if i == 0:
			var up := Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
			nrm = t.cross(up).normalized()
		else:
			nrm = (prev - t * prev.dot(t)).normalized()
		prev = nrm
		var bn := t.cross(nrm)
		var rad: float = radii[mini(i, radii.size() - 1)]
		for s in w:
			var a := TAU * s / sides
			var dd := nrm * cos(a) + bn * sin(a)
			g.add(pts[i] + dd * rad, dd)
	for i in m - 1:
		for s in sides:
			var a := i * w + s
			g.quad(a, a + 1, a + w + 1, a + w)
	if caps:
		for e in 2:
			var i := 0 if e == 0 else m - 1
			var t := (pts[mini(i + 1, m - 1)] - pts[maxi(i - 1, 0)]).normalized() * (-1.0 if e == 0 else 1.0)
			var c := g.add(pts[i], t)
			var first := g.v.size()
			for s in w:
				g.add(g.v[i * w + s], t)
			for s in sides:
				g.tri(c, first + s, first + s + 1)
	return g.arrays()


## Flat polygon (XY plane) extruded along Z.
static func prism(poly: PackedVector2Array, depth: float) -> Array:
	var g := Geo.new()
	var tris := Geometry2D.triangulate_polygon(poly)
	var hd := depth * 0.5
	var m := poly.size()
	var area := 0.0
	for i in m:
		var p0 := poly[i]
		var p1 := poly[(i + 1) % m]
		area += p0.x * p1.y - p1.x * p0.y
	var wind := 1.0 if area > 0.0 else -1.0
	for side: float in [-1.0, 1.0]:
		var base := g.v.size()
		for p in poly:
			g.add(Vector3(p.x, p.y, side * hd), Vector3(0, 0, side))
		for k in range(0, tris.size(), 3):
			g.tri(base + tris[k], base + tris[k + 1], base + tris[k + 2])
	for i in m:
		var p0 := poly[i]
		var p1 := poly[(i + 1) % m]
		var e := p1 - p0
		var nn := Vector3(e.y, -e.x, 0).normalized() * wind
		var a := g.add(Vector3(p0.x, p0.y, -hd), nn)
		var b := g.add(Vector3(p1.x, p1.y, -hd), nn)
		var c := g.add(Vector3(p1.x, p1.y, hd), nn)
		var d := g.add(Vector3(p0.x, p0.y, hd), nn)
		g.quad(a, b, c, d)
	return g.arrays()


static func bez(p0: Vector3, p1: Vector3, p2: Vector3, n := 8) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		out.append(p0.lerp(p1, t).lerp(p1.lerp(p2, t), t))
	return out


static func bez3(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n := 10) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		var u := 1.0 - t
		out.append(p0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + p3 * t * t * t)
	return out


## Points on an ellipse arc in the XY plane at depth z.
static func arc(c: Vector3, rx: float, ry: float, a0: float, a1: float, n := 8) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		out.append(c + Vector3(cos(a) * rx, sin(a) * ry, 0))
	return out


static func helix(a: Vector3, b: Vector3, rad: float, turns: float, n := 40) -> PackedVector3Array:
	var ax := b - a
	var dn := ax.normalized()
	var u := dn.cross(Vector3.FORWARD if absf(dn.z) < 0.9 else Vector3.UP).normalized()
	var v := dn.cross(u)
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		var ang := TAU * turns * t
		out.append(a + ax * t + (u * cos(ang) + v * sin(ang)) * rad)
	return out


static func pf(vals: Array) -> PackedFloat32Array:
	return PackedFloat32Array(vals)


static func taper_r(n: int, r0: float, r1: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in n:
		out.append(lerpf(r0, r1, float(i) / maxf(n - 1, 1)))
	return out


# ------------------------------------------------------------ 2D shapes (decals)

static func poly_star(n: int, ro: float, ri: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n * 2:
		var a := PI * 0.5 + PI * i / n
		var r := ro if i % 2 == 0 else ri
		out.append(Vector2(cos(a), sin(a)) * r)
	return out


static func poly_heart(s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 32:
		var t := TAU * i / 32.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		out.append(Vector2(x, y + 2.0) * s / 17.0)
	return out


static func poly_bolt(s: float) -> PackedVector2Array:
	var pts := [Vector2(-0.05, 0.5), Vector2(0.32, 0.5), Vector2(0.1, 0.1), Vector2(0.34, 0.1), Vector2(-0.24, -0.58), Vector2(-0.02, -0.05), Vector2(-0.26, -0.05)]
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(Vector2(-p.y, p.x) * s)
	return out


static func poly_flame(s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		var a := PI * 0.5 - PI * i / 8.0
		out.append(Vector2(0.25 + cos(a) * 0.16, sin(a) * 0.16))
	for p: Vector2 in [Vector2(-0.35, -0.1), Vector2(-0.05, -0.035), Vector2(-0.58, 0.02), Vector2(-0.1, 0.075), Vector2(-0.44, 0.17)]:
		out.append(p)
	for i in out.size():
		out[i] *= s
	return out


static func poly_leaf(l: float, w: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := 10
	for i in n + 1:
		var t := float(i) / n
		out.append(Vector2(-l * 0.5 + l * t, w * 0.5 * pow(sin(PI * t), 0.8)))
	for i in range(n - 1, 0, -1):
		var t := float(i) / n
		out.append(Vector2(-l * 0.5 + l * t, -w * 0.5 * pow(sin(PI * t), 0.8)))
	return out


static func poly_gear(teeth: int, ro: float, ri: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in teeth:
		var a := TAU * i / teeth
		var da := TAU / teeth
		out.append(Vector2(cos(a), sin(a)) * ri)
		out.append(Vector2(cos(a + da * 0.2), sin(a + da * 0.2)) * ro)
		out.append(Vector2(cos(a + da * 0.5), sin(a + da * 0.5)) * ro)
		out.append(Vector2(cos(a + da * 0.7), sin(a + da * 0.7)) * ri)
	return out


static func poly_chevron(s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in [Vector2(-0.25, 0.22), Vector2(0.0, 0.22), Vector2(0.25, 0.0), Vector2(0.0, -0.22), Vector2(-0.25, -0.22), Vector2(0.0, 0.0)]:
		out.append(p * s)
	return out


static func poly_crescent(r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		var a := lerpf(-2.45, 2.45, i / 12.0)
		out.append(Vector2(cos(a), sin(a)) * r)
	for i in 11:
		var a := lerpf(2.05, -2.05, i / 10.0)
		out.append(Vector2(0.42 * r, 0) + Vector2(cos(a), sin(a)) * r * 0.78)
	return out


# ------------------------------------------------------------ sculpting

## Smooth normals for a deformed mesh, welded across seams so it stays soft.
static func _renormal(v: PackedVector3Array, idx: PackedInt32Array, ref: PackedVector3Array) -> PackedVector3Array:
	var keys: Array[Vector3i] = []
	keys.resize(v.size())
	for i in v.size():
		keys[i] = Vector3i((v[i] * 4096.0).round())
	var acc: Dictionary = {}
	for k in range(0, idx.size(), 3):
		var ia := idx[k]
		var ib := idx[k + 1]
		var ic := idx[k + 2]
		var fn := (v[ib] - v[ia]).cross(v[ic] - v[ia])
		if fn.dot(ref[ia] + ref[ib] + ref[ic]) < 0.0:
			fn = -fn
		for i: int in [ia, ib, ic]:
			acc[keys[i]] = acc.get(keys[i], Vector3.ZERO) + fn
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in v.size():
		var nn: Vector3 = acc.get(keys[i], Vector3.ZERO)
		out[i] = nn.normalized() if nn.length_squared() > 1e-12 else ref[i]
	return out


## Sphere pushed into a sculpted form. top/bot scale the upper/lower half,
## front/back the -Z/+Z half; pinch > 0 narrows the top (pear), < 0 widens it;
## points below `flat` are pressed flat (a seat or sole); cheek bulges the
## lower front sides.
static func blob(r: float, seg := 20, rings := 10, top := 1.0, bot := 1.0, front := 1.0, back := 1.0, pinch := 0.0, flat := -2.0, cheek := 0.0) -> Array:
	var key := "B%.3f_%d_%d_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f" % [r, seg, rings, top, bot, front, back, pinch, flat, cheek]
	if _geo.has(key):
		return _geo[key]
	var base := sph(1.0, seg, rings)
	var src: PackedVector3Array = base[0]
	var v := PackedVector3Array()
	v.resize(src.size())
	for i in src.size():
		var p := src[i]
		var y := p.y
		var s := 1.0 - pinch * (y * 0.5 + 0.5) + pinch * 0.5
		var bump := exp(-pow((y + 0.28) / 0.3, 2.0)) * clampf(-p.z * 1.6 + 0.2, 0.0, 1.0)
		var q := Vector3(p.x * s * (1.0 + cheek * bump), y, p.z * s * (1.0 + cheek * 0.35 * bump))
		if q.y < flat:
			q.y = flat + (q.y - flat) * 0.18
		q.y *= top if q.y > 0.0 else bot
		q.z *= front if q.z < 0.0 else back
		v[i] = q * r
	var out := [v, _renormal(v, base[3], base[1]), PackedVector2Array(), base[3]]
	_geo[key] = out
	return out


## Unit leaf / feather / spike blade along +Y (0..1), pointed at both ends,
## curling back towards +Z. Scale it with the transform.
static func blade(curl := 0.25, seg := 8, rings := 10) -> Array:
	var key := "L%.2f_%d_%d" % [curl, seg, rings]
	if _geo.has(key):
		return _geo[key]
	var base := sph(0.5, seg, rings)
	var src: PackedVector3Array = base[0]
	var v := PackedVector3Array()
	v.resize(src.size())
	for i in src.size():
		var p := src[i] * 2.0
		var f := pow(maxf(1.0 - absf(p.y), 0.0), 0.55)
		# widest a bit below the middle, like a real leaf
		var w := f * (1.0 + 0.25 * (1.0 - p.y) * 0.5)
		var y01 := p.y * 0.5 + 0.5
		v[i] = Vector3(p.x * 0.5 * w, y01, p.z * 0.5 * w + curl * y01 * y01)
	var out := [v, _renormal(v, base[3], base[1]), PackedVector2Array(), base[3]]
	_geo[key] = out
	return out


## Cartoon shoe: broad rounded toe, narrower heel, flat sole, toe turned up.
## Unit size, toe towards -Z.
static func shoe_geo() -> Array:
	var key := "shoe"
	if _geo.has(key):
		return _geo[key]
	var base := sph(0.5, 18, 10)
	var src: PackedVector3Array = base[0]
	var v := PackedVector3Array()
	v.resize(src.size())
	for i in src.size():
		var p := src[i] * 2.0
		var fz := -p.z
		var q := p
		q.x *= 1.0 + 0.22 * fz
		if q.y < -0.35:
			q.y = -0.35 + (q.y + 0.35) * 0.12
		q.y += 0.18 * pow(maxf(fz, 0.0), 3.0)
		q.y *= 1.0 - 0.25 * maxf(fz, 0.0)
		v[i] = q * 0.5
	var out := [v, _renormal(v, base[3], base[1]), PackedVector2Array(), base[3]]
	_geo[key] = out
	return out


## Tyre around the local Y axis: rounded shoulders, slightly bulged sidewalls,
## shallow tread grooves and a lighter, dusty band on the outer sidewall.
static func tyre_geo(r: float, w: float, style: String) -> Array:
	var key := "T%.3f_%.3f_%s" % [r, w, style]
	if _geo.has(key):
		return _geo[key]
	var hw := w * 0.5
	var ri := r * 0.56
	var s := minf(w * 0.34, r * 0.32)
	var prof: Array[Vector3] = []   # (radius, y, kind) kind: 0 wall, 1 tread
	prof.append(Vector3(ri, -hw * 0.84, 0))
	prof.append(Vector3(lerpf(ri, r - s, 0.45), -hw * 1.02, 0))
	for k in 4:
		var a := k / 3.0 * PI * 0.5
		prof.append(Vector3(r - s + s * sin(a), -hw + s - s * cos(a), 0 if k < 3 else 1))
	var nt := 9
	for k in range(1, nt - 1):
		prof.append(Vector3(r, lerpf(-hw + s, hw - s, float(k) / (nt - 1)), 1))
	for k in 4:
		var a := k / 3.0 * PI * 0.5
		prof.append(Vector3(r - s + s * cos(a), hw - s + s * sin(a), 0 if k > 0 else 1))
	prof.append(Vector3(lerpf(ri, r - s, 0.45), hw * 1.02, 0))
	prof.append(Vector3(ri, hw * 0.84, 0))
	var segs := 52 if style == "touring" else 36
	var n_g := 9 if style != "knobby" else 7
	var depth := r * (0.05 if style == "knobby" else 0.03)
	var m := prof.size()
	var v := PackedVector3Array()
	var ref := PackedVector3Array()
	var cols := PackedColorArray()
	var dust := Color(2.4, 2.25, 2.0)
	for sg in segs + 1:
		var ang := TAU * sg / segs
		var ca := cos(ang)
		var sa := sin(ang)
		for i in m:
			var pr := prof[i]
			var rad := pr.x
			var y := pr.y
			if pr.z > 0.5:
				var yn := y / maxf(hw - s, 0.001)
				var g := 0.0
				var ph := float(sg) * n_g / segs
				match style:
					"touring":
						# Soft, crowned tread with narrow water channels.
						g = .34*yn*yn + (.23 if absf(absf(yn)-.5)<.12 else 0.)
					"rib":
						if absf(absf(yn) - 0.5) < 0.2 or absf(yn) < 0.05:
							g = 1.0
					"knobby":
						var off := 0.5 if yn > 0.0 else 0.0
						if fposmod(ph + off, 1.0) < 0.34 or absf(yn) < 0.05:
							g = 1.0
					_:
						var off2 := 0.5 if yn > 0.0 else 0.0
						if fposmod(ph + off2 + absf(yn) * 0.35, 1.0) < 0.26 or absf(yn) < 0.05:
							g = 1.0
				rad -= depth * g
			v.append(Vector3(rad * ca, y, rad * sa))
			var tn := Vector3(ca, 0, sa) if pr.z > 0.5 else Vector3(ca * 0.3, signf(y), sa * 0.3).normalized()
			ref.append(tn)
			var t01 := clampf((pr.x - ri) / (r - ri), 0.0, 1.0)
			var d := smoothstep(0.45, 0.95, t01) if pr.z < 0.5 else 0.55
			cols.append(Color(1, 1, 1).lerp(dust, d))
	var gg := Geo.new()
	gg.v = v
	gg.n = ref
	for sg in segs:
		for i in m - 1:
			var a := sg * m + i
			gg.quad(a, a + 1, a + m + 1, a + m)
	var out := [v, _renormal(v, gg.idx, ref), PackedVector2Array(), gg.idx, cols]
	_geo[key] = out
	return out



# ============================================================ designs

static func design(nm: String) -> Dictionary:
	match nm:
		"Remy":
			return {"species":"pilot", "num":"42", "rim":"turbine", "rim_col":Color("625547"), "wing":"wing", "exhaust":"triple", "decal":"chevron", "second":Color("fff2d4")}
		"Lumi":
			return {"species":"bird", "num":"38", "rim":"star", "rim_col":Color("a1fff5"), "wing":"fan", "exhaust":"twin", "decal":"star", "second":Color("f2f1ff")}
		"Bram":
			return {"species":"stag", "num":"76", "rim":"six", "rim_col":Color("e8b44a"), "wing":"wing", "exhaust":"twin", "decal":"chevron", "second":Color("f8c46d")}
		"Zuzu":
			return {"species":"panda", "num":"53", "rim":"spokes5", "rim_col":Color("ffebcd"), "wing":"wing", "exhaust":"triple", "decal":"bolt", "second":Color("212043")}
		"Vela":
			return {"species": "bird", "num": "1", "rim": "star", "rim_col": Color("2b2f6e"), "wing": "fan", "exhaust": "twin", "decal": "star", "second": Color("2b2f6e"), "frame": Color("2b2f6e")}
		"Riva":
			return {"species": "sprout", "num": "6", "rim": "flower", "rim_col": Color("ffd23f"), "wing": "hoop", "exhaust": "twin", "decal": "chevron", "second": Color("ffd23f"), "frame": Color("ff6f91")}
		"Pella":
			return {"species": "slim", "num": "3", "rim": "spokes5", "rim_col": Color("f4f1ff"), "wing": "bar", "exhaust": "single", "decal": "star", "second": Color("f4f1ff"), "frame": Color("2a3a6a")}
		"Juke":
			return {"species": "spark", "num": "9", "rim": "turbine", "rim_col": Color("23252e"), "wing": "wing", "exhaust": "triple", "decal": "bolt", "second": Color("f6eedc")}
		"Sorrel":
			return {"species": "robot", "num": "12", "rim": "six", "rim_col": Color("c8572b"), "wing": "duck", "exhaust": "twin", "decal": "gear", "second": Color("f3e6cf")}
		"Marlo":
			return {"species": "fluff", "num": "8", "rim": "six", "rim_col": Color("29c4d8"), "wing": "leaf", "exhaust": "curly", "decal": "chevron", "second": Color("29c4d8")}
		"Cedar":
			return {"species": "mech", "num": "21", "rim": "leaf", "rim_col": Color("ffd23f"), "wing": "rack", "exhaust": "rear", "decal": "leaf", "second": Color("f4e7c8")}
		"Brick":
			return {"species": "brute", "num": "88", "rim": "deepdish", "rim_col": Color("ffc23a"), "wing": "big", "exhaust": "stacks", "decal": "flame", "second": Color("ffc23a")}
		"Manny Manifold":
			return {"species": "spark", "num": "17", "rim": "turbine", "rim_col": Color("ebd3b3"), "wing": "wing", "exhaust": "triple", "decal": "bolt", "second": Color("ebd3b3")}
		"Lou Linguini":
			return {"species": "slim", "num": "27", "rim": "spokes5", "rim_col": Color("ddf0dc"), "wing": "duck", "exhaust": "twin", "decal": "chevron", "second": Color("ddf0dc")}
		"Princess Pitstop":
			return {"species": "sprout", "num": "24", "rim": "flower", "rim_col": Color("eeddbc"), "wing": "wing", "exhaust": "twin", "decal": "heart", "second": Color("eeddbc")}
		"Duchess Daffodrift":
			return {"species": "sprout", "num": "34", "rim": "flower", "rim_col": Color("fbf2c5"), "wing": "leaf", "exhaust": "curly", "decal": "leaf", "second": Color("fbf2c5")}
		"Porto Bello":
			return {"species": "bird", "num": "41", "rim": "steel", "rim_col": Color("fbf0d7"), "wing": "fan", "exhaust": "single", "decal": "gear", "second": Color("fbf0d7")}
		"Skids McGecko":
			return {"species": "fluff", "num": "52", "rim": "leaf", "rim_col": Color("dcefc3"), "wing": "leaf", "exhaust": "curly", "decal": "chevron", "second": Color("dcefc3")}
		"Baron Backfire":
			return {"species": "mech", "num": "66", "rim": "deepdish", "rim_col": Color("e9c08d"), "wing": "rack", "exhaust": "rear", "decal": "flame", "second": Color("e9c08d")}
		"Banana Clutch":
			return {"species": "brute", "num": "77", "rim": "turbine", "rim_col": Color("ecd1a1"), "wing": "big", "exhaust": "stacks", "decal": "paw", "second": Color("ecd1a1")}
		"Shelby Shellshift":
			return {"species": "bird", "num": "48", "rim": "leaf", "rim_col": Color("628f67"), "wing": "hoop", "exhaust": "twin", "decal": "leaf", "second": Color("628f67")}
		"Boo Neutral":
			return {"species": "slim", "num": "40", "rim": "star", "rim_col": Color("e4daf6"), "wing": "bar", "exhaust": "single", "decal": "star", "second": Color("e4daf6")}
		"Axle Rattle":
			return {"species": "robot", "num": "54", "rim": "steel", "rim_col": Color("e0e1d1"), "wing": "bar", "exhaust": "twin", "decal": "gear", "second": Color("e0e1d1")}
		"Hush Muffler":
			return {"species": "slim", "num": "61", "rim": "spokes5", "rim_col": Color("eebc72"), "wing": "fan", "exhaust": "twin", "decal": "chevron", "second": Color("4eadaf"), "frame": Color("223045")}
		"Pippa Portabella":
			return {"species": "sprout", "num": "42", "rim": "flower", "rim_col": Color("eedee9"), "wing": "hoop", "exhaust": "single", "decal": "heart", "second": Color("eedee9")}
		"Otto Overdraft":
			return {"species": "brute", "num": "90", "rim": "deepdish", "rim_col": Color("473555"), "wing": "big", "exhaust": "stacks", "decal": "gear", "second": Color("473555")}
		"Vince Longshot":
			return {"species": "slim", "num": "91", "rim": "six", "rim_col": Color("c9d59f"), "wing": "duck", "exhaust": "triple", "decal": "chevron", "second": Color("c9d59f")}
		"Stella Apogee":
			return {"species": "spark", "num": "72", "rim": "star", "rim_col": Color("e1d6af"), "wing": "wing", "exhaust": "curly", "decal": "star", "second": Color("e1d6af")}
	return {"species": "fluff", "num": "1", "rim": "six", "rim_col": Color.WHITE, "wing": "wing", "exhaust": "twin", "decal": "star", "second": Color.WHITE}


# ============================================================ sculpted parts (.glb)
#
# Karts come from assets/models/karts/*.glb (tools/blender/kart_*.py) and racers
# from assets/models/racers/<name>.glb (tools/blender/README.md has the
# contract). Every imported surface is baked into the one-material vertex
# format above: its material name picks the surface type (paint, fabric,
# metal ...), material colour and roughness travel per vertex, and the k*
# slot materials (kpaint, kpaint2, ksecond, ktrim, krim, kframe) take the
# racer's colours from the kart's own ShaderMaterial, so a cached mesh serves
# every paint job. Each moving part ends up as ONE surface with runtime LODs.
# A missing racer .glb falls back to the procedural _drv_* builders.

const KART_DIR := "res://assets/models/karts/"
const RACER_DIR := "res://assets/models/racers/"
const DRIVER_DIR := "res://assets/drivers/"
const SLOTS := ["", "kpaint", "kpaint2", "ksecond", "ktrim", "krim", "kframe"]

static var _scene_cache: Dictionary = {}
static var _part_cache: Dictionary = {}
static var _racer_cache: Dictionary = {}

var _kmat: ShaderMaterial
var _contact: MeshInstance3D


## BLOOP_PROCEDURAL=1 in the environment builds the old code-made karts and racers (A/B checks).
static var _procedural := OS.get_environment("BLOOP_PROCEDURAL") == "1"


static func has_glb(path: String) -> bool:
	return not _procedural and ResourceLoader.exists(path)


static func _scene(path: String) -> Node:
	if not _scene_cache.has(path):
		var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
		_scene_cache[path] = ps
	var p: PackedScene = _scene_cache[path]
	return p.instantiate() if p != null else null


## Surface look for an imported material: [colour (a = glow), (rough, metal + 2 * slot), (coat, rim)].
static func look_for(mat: Material) -> Array:
	var nm := ""
	var col := Color(0.8, 0.8, 0.8)
	var rough := 0.5
	var metal := 0.0
	var emit := 0.0
	if mat != null:
		nm = mat.resource_name.to_lower()
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			col = bm.albedo_color
			rough = bm.roughness
			metal = bm.metallic
			if bm.emission_enabled:
				emit = bm.emission_energy_multiplier
	var slot := SLOTS.find(nm.get_slice(".", 0))
	if slot > 0:
		# kpaint, kpaint2, ksecond: satin-gloss enamel; ktrim: satin plastic; krim, kframe: painted metal
		# [highlight roughness, kind, rim]
		var lk: Array = [[0.3, K_PAINT, 0.06], [0.34, K_PAINT, 0.06], [0.32, K_PAINT, 0.06], [0.52, K_PLASTIC, 0.06], [0.34, K_PAINT, 0.04], [0.36, K_PAINT, 0.04]][slot - 1]
		return [Color(1, 1, 1, 0), Vector2(lk[0], 2.0 * slot), Vector2(2.0 * lk[1], lk[2])]
	var pre := nm.get_slice("_", 0)
	var coat := 0.0
	var rim := 0.0
	var kind := K_GEN
	match pre:
		"skin":
			rough = clampf(rough, 0.76, 0.88)
			metal = 0.0
			rim = 0.38
			kind = K_FUR if nm.contains("fur") else K_SKIN
		"fabric":
			rough = clampf(rough, 0.82, 0.92)
			metal = 0.0
			rim = 0.32
			kind = K_FABRIC
		"hair":
			rough = clampf(rough, 0.7, 0.85)
			metal = 0.0
			rim = 0.28
			kind = K_FUR
		"paint":
			rough = clampf(rough + 0.12, 0.3, 0.42)
			metal = 0.0
			rim = 0.06
			kind = K_PAINT
		"plastic":
			if nm.contains("glass"):   # screens and visors stay glassy
				rough = minf(rough, 0.12)
				coat = 1.0
				kind = K_GLOSS
			else:
				rough = clampf(rough + 0.15, 0.46, 0.62)
				rim = 0.06
				kind = K_PLASTIC
			metal = 0.0
		"metal":
			metal = maxf(metal, 0.9)
			rough = clampf(rough + 0.04, 0.14, 0.3)
			kind = K_METAL
		"rubber":
			rough = maxf(rough, 0.9)
			metal = 0.0
			kind = K_TREAD if nm.contains("tread") else K_RUBBER
		"eye", "gloss":
			rough = minf(rough, 0.1)
			metal = 0.0
			coat = 1.0
			kind = K_GLOSS
		"glow":
			emit = maxf(emit, 1.5)
			kind = K_GLOW
		"mouth":
			rough = 0.6
			metal = 0.0
			kind = K_MOUTH
	return [Color(col.r, col.g, col.b, clampf(emit / 4.0, 0.0, 1.0)), Vector2(rough, clampf(metal, 0.0, 1.0)), Vector2(coat + 2.0 * kind, rim)]


## Marks the tyre part of a wheel (vertices from..end of g, wheel axis = X):
## rubber becomes tread or sidewall, and UV2.y carries the radius / tyre radius
## so the shader can find the tread grooves and the dusty outer wall.
static func _tag_tyre(g: Group, from: int) -> void:
	var rmax := 0.0
	for i in range(from, g.v.size()):
		var q := g.uv2[i]
		var k := int(q.x * 0.5 + 0.001)
		if k == K_RUBBER or k == K_TREAD:
			rmax = maxf(rmax, Vector2(g.v[i].y, g.v[i].z).length())
	if rmax <= 0.0:
		return
	for i in range(from, g.v.size()):
		var q := g.uv2[i]
		var k := int(q.x * 0.5 + 0.001)
		if k != K_RUBBER and k != K_TREAD:
			continue
		var coat := q.x - 2.0 * k
		var nk := k if k == K_TREAD else K_WALL
		g.uv2[i] = Vector2(coat + 2.0 * nk, Vector2(g.v[i].y, g.v[i].z).length() / rmax)


## Appends every mesh under n (n's own frame given by xf) to g.
static func _bake_tree(n: Node, xf: Transform3D, g: Group, stop: Callable = Callable()) -> void:
	if n is MeshInstance3D:
		_bake_mesh(n as MeshInstance3D, xf, g)
	for ch in n.get_children():
		if ch is Node3D and (not stop.is_valid() or not stop.call(ch)):
			_bake_tree(ch, xf * (ch as Node3D).transform, g, stop)


static func _bake_mesh(mi: MeshInstance3D, xf: Transform3D, g: Group) -> void:
	var m := mi.mesh
	if m == null:
		return
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var mat: Material = mi.get_surface_override_material(s)
		if mat == null:
			mat = m.surface_get_material(s)
		var lk := look_for(mat)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var idx: PackedInt32Array
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		else:
			idx = PackedInt32Array(range(verts.size()))
		g.append_raw(verts, norms, idx, xf, lk[0], lk[1], lk[2])
		# Only portrait materials opt into the baked glTF tints. Other meshes
		# may store masks in COLOR. Keep packed emission in the alpha channel.
		if mat and mat.resource_name.ends_with("_portrait") and arr[Mesh.ARRAY_COLOR] != null:
			var tint: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var base := g.col.size() - verts.size()
			for i in tint.size():
				var rgb := tint[i].linear_to_srgb()
				rgb.a = 1.
				g.col[base + i] *= rgb


static func _finish_mesh(g: Group, lods := true) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = g.v
	arr[Mesh.ARRAY_NORMAL] = g.n
	arr[Mesh.ARRAY_COLOR] = g.col
	arr[Mesh.ARRAY_TEX_UV] = g.uv
	arr[Mesh.ARRAY_TEX_UV2] = g.uv2
	arr[Mesh.ARRAY_INDEX] = g.idx
	if g.idx.is_empty():
		return ArrayMesh.new()
	if lods and g.idx.size() > 3000:
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
		im.generate_lods(25.0, 60.0, [])
		return im.get_mesh()
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func _mi(mesh: Mesh, parent: Node3D, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = _kmat
	parent.add_child(mi)
	return mi


static func _find(n: Node, nm: String) -> Node:
	if n.name == nm:
		return n
	for ch in n.get_children():
		var f := _find(ch, nm)
		if f != null:
			return f
	return null


## Paths of a kart's parts for this chassis and racer design.
func _kart_parts(weight: String) -> Dictionary:
	var parts := {"chassis": "", "extra": []}
	match weight:
		"light":
			parts["chassis"] = "chassis_light"
			var w: String = _d["wing"] if _d["wing"] in ["hoop", "fan"] else "bar"
			var e: String = "single" if _d["exhaust"] == "single" else "twin"
			parts["extra"] = ["light_wing_" + w, "light_exhaust_" + e]
		"heavy":
			parts["chassis"] = "chassis_heavy_truck" if _d["species"] == "mech" else "chassis_heavy_hotrod"
		_:
			parts["chassis"] = "chassis_medium"
			var w2: String = _d["wing"] if _d["wing"] in ["duck", "leaf"] else "wing"
			var e2: String = _d["exhaust"] if _d["exhaust"] in ["triple", "curly"] else "twin"
			parts["extra"] = ["medium_wing_" + w2, "medium_exhaust_" + e2]
	return parts


func _kart_glb_ready(weight: String) -> bool:
	var p := _kart_parts(weight)
	if not has_glb(KART_DIR + p["chassis"] + ".glb") or not has_glb(KART_DIR + "steering_wheel.glb"):
		return false
	for e: String in p["extra"]:
		if not has_glb(KART_DIR + e + ".glb"):
			return false
	return true


## Static kart body: chassis + wing + exhaust + side decals in one mesh, plus
## the exhaust and number-plate markers. Cached per part combination.
func _kart_body(weight: String) -> Dictionary:
	var p := _kart_parts(weight)
	var key := "%s|%s|%s" % [p["chassis"], ",".join(p["extra"]), _d["decal"]]
	if _part_cache.has(key):
		return _part_cache[key]
	var g := Group.new()
	var out := {"exhaust": [], "plate": []}
	var decal_xf: Array[Transform3D] = []
	for nm: String in [p["chassis"]] + p["extra"]:
		var sc := _scene(KART_DIR + nm + ".glb")
		if sc == null:
			continue
		_bake_tree(sc, Transform3D.IDENTITY, g)
		_markers(sc, Transform3D.IDENTITY, out, decal_xf)
		sc.free()
	var dsc := _scene(KART_DIR + "decal_%s.glb" % _d["decal"])
	if dsc != null:
		for xf in decal_xf:
			_bake_tree(dsc, xf, g)
			_bake_tree(dsc, Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * xf, g)
		dsc.free()
	out["mesh"] = _finish_mesh(g)
	_part_cache[key] = out
	return out


static func _markers(n: Node, xf: Transform3D, out: Dictionary, decal_xf: Array[Transform3D]) -> void:
	for ch in n.get_children():
		if not ch is Node3D:
			continue
		var cx := xf * (ch as Node3D).transform
		var nm := String(ch.name)
		if nm.begins_with("Exhaust"):
			out["exhaust"].append(cx.orthonormalized())
		elif nm.begins_with("Plate"):
			out["plate"].append(cx)
		elif nm.begins_with("Decal"):
			decal_xf.append(cx)
		_markers(ch, cx, out, decal_xf)


## Wheel mesh (tyre + rim) scaled from the 0.33 m reference parts; the
## detailed rim face points +X, so the left wheels are mirrored.
func _wheel_glb(r: float, w: float, tread: String, outer: float) -> Mesh:
	var rim: String = _d["rim"]
	if not has_glb(KART_DIR + "rim_%s.glb" % rim):
		rim = "plain"
	var key := ("bike" if _bike else "") + "W%.3f_%.3f_%s_%s_%d" % [r, w, tread, rim, int(outer)]
	if _part_cache.has(key):
		return _part_cache[key]
	var g := Group.new()
	var xf := Transform3D(Basis.from_scale(Vector3(-outer * w / 0.33, r / 0.33, r / 0.33)), Vector3.ZERO)
	for nm: String in ["tyre_" + tread, "rim_" + rim]:
		if nm == "tyre_rib" and not _bike:
			g.append(tyre_geo(r,w,"touring"),TA(Vector3.ZERO,Vector3.RIGHT),
					L(Color("19191c"),.94,0.,0.,0.,0.,K_TREAD))
			_tag_tyre(g,0)
			for j in g.v.size():
				if absf(g.v[j].x)>w*.32:
					g.uv2[j].x = K_WALL*2.
			continue
		var sc := _scene(KART_DIR + nm + ".glb")
		if sc != null:
			var from := g.v.size()
			_bake_tree(sc, xf, g)
			if _bike and nm.begins_with("rim_"):
				_bake_tree(sc, Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * xf, g)
			if nm.begins_with("tyre_"):
				_tag_tyre(g, from)
			sc.free()
	if not _bike:
		# Rolled lip and a brass centre lock. Keep the selected wheel face.
		var axis := Vector3.LEFT*outer
		g.append(tor(.54*r,.589*r,36,6),TA(axis*w*.443,axis),metal(Color("cfc5b5"),.28))
		g.append(cyl(r*.137,r*.159,r*.09,20),TA(axis*w*.518,axis),metal(Color("e4a650"),.23))
		g.append(cyl(r*.083,r*.099,r*.039,6),TA(axis*(w*.518+r*.063),axis),metal(Color("ffd386"),.22))
	var m := _finish_mesh(g)
	_part_cache[key] = m
	return m


func _static_glb(nm: String) -> Mesh:
	if _part_cache.has(nm):
		return _part_cache[nm]
	var g := Group.new()
	var sc := _scene(KART_DIR + nm + ".glb")
	if sc != null:
		_bake_tree(sc, Transform3D.IDENTITY, g)
		sc.free()
	var m := _finish_mesh(g)
	_part_cache[nm] = m
	return m


func _make_kmat(kart_col: Color, accent: Color, second: Color, rim_col: Color, frame: Color) -> void:
	if not _kmat:
		_kmat = ShaderMaterial.new()
		_kmat.shader = shared_material().shader
	var cols := PackedColorArray([Color.WHITE, kart_col, kart_col.darkened(0.25), second, accent, rim_col, frame, Color.WHITE])
	var v4: Array[Vector4] = []
	for c in cols:
		v4.append(Vector4(c.r, c.g, c.b, 1.0))
	_kmat.set_shader_parameter("slot_cols", v4)


func set_reflected_weather(dusk: float, immersion: float) -> void:
	if _kmat:
		_kmat.set_shader_parameter("dusk", dusk)
		_kmat.set_shader_parameter("immersion", immersion)


func set_course_light(probe: Texture2D, night: float) -> void:
	if _kmat:
		_kmat.set_shader_parameter("night_mix",night)
		_kmat.set_shader_parameter("course_reflections", probe != null)
		_kmat.set_shader_parameter("horizon_map", probe)
		# Rig pieces normally share the showroom material. Give them this
		# kart's light probe without altering the material on other courses.
		if driver_rig:
			for piece in driver_rig.find_children("*","MeshInstance3D",true,false):
				if piece.material_override == shared_material():
					piece.material_override = _kmat
	if _wheel_defs.size() < 4 or _contact:
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/tire_contact.gdshader")
	var span := Vector2.ZERO
	for i in [0,2]:
		var p: Vector3 = _wheel_defs[i][0]
		var half_width: float = _wheel_defs[i][2]*.5
		mat.set_shader_parameter("front" if i==0 else "rear",Vector3(absf(p.x),p.z,half_width))
		span = span.max(Vector2(absf(p.x)+maxf(.5,half_width+.16),absf(p.z)+.76))
	var plane := PlaneMesh.new()
	plane.size = span*2.
	_contact = MeshInstance3D.new()
	_contact.mesh = plane
	_contact.position.y = .031
	_contact.material_override = mat
	_contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact.visibility_range_end = 23.
	add_child(_contact)


func set_livery(c: Dictionary) -> void:
	var paint: Color = c.kart
	_make_kmat(paint, c.get("trim", c.accent), c.get("trim", _d.second),
			c.get("rim_color", _d.rim_col), _d.get("frame", paint.darkened(0.3)))
	_kmat.set_shader_parameter("paint_finish", c.get("finish", 0))


func _build_kart_glb(weight: String) -> void:
	var body: Dictionary
	if weight in ["light", "medium", "heavy"]:
		_layout(weight)
		body = _kart_body(weight)
	else:
		body = load("res://scripts/garage/coachwork.gd").new().build(weight)
		_seat = body.seat
		_sw_pos = _seat + Vector3(0, .597 if weight == "mistral" else .44, -.52)
		_wheel_defs = body.wheels
		_bike = body.bike
	_mi(body["mesh"], body_root)
	if body.has("screen"):
		var screen := MeshInstance3D.new()
		screen.mesh = body.screen
		screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		screen.visibility_range_end = 22.
		body_root.add_child(screen)
	for xf: Transform3D in body["exhaust"]:
		var ex := Node3D.new()
		ex.transform = xf
		body_root.add_child(ex)
		exhaust_points.append(ex)
	for xf: Transform3D in body["plate"]:
		var sc := xf.basis.get_scale()
		var bas := xf.basis.orthonormalized()
		var l := Label3D.new()
		l.text = _d["num"]
		l.font = NUM_FONT
		l.font_size = 96
		l.outline_size = 0
		l.pixel_size = sc.y * 0.0105
		l.modulate = Color(0.12, 0.12, 0.2)
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.transform = Transform3D(bas, xf.origin + bas.z * 0.018)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_root.add_child(l)
	# steering wheel
	var pivot := Node3D.new()
	pivot.position = _sw_pos
	pivot.rotation = Vector3.ZERO if _bike else Vector3(SW_TILT, 0, 0)
	body_root.add_child(pivot)
	steering_wheel = _mi(body.bars if _bike else _static_glb("steering_wheel"), pivot)
	if weight == "mistral":
		_wood_rim = true
		steering_wheel.mesh = body.rim
	# wheels
	var species: String = _d["species"]
	var tread := "block"
	if species in ["robot", "slim", "bird"]:
		tread = "rib"
	elif species in ["brute", "mech"]:
		tread = "knobby"
	tread = body.get("tread", tread)
	var wheel_parent: Node3D = body_root if _bike else self
	var steers: Array[Node3D] = []
	var wheels: Array[Node3D] = []
	for i in ([0, 2] if _bike else [0, 1, 2, 3]):
		var pos: Vector3 = _wheel_defs[i][0]
		_wr[i] = _wheel_defs[i][1]
		var outer := 1.0 if i % 2 == 0 else -1.0
		var mesh := _wheel_glb(_wheel_defs[i][1], _wheel_defs[i][2], tread, outer)
		if i < 2:
			var st := Node3D.new()
			st.position = pos
			wheel_parent.add_child(st)
			steers.append(st)
			wheels.append(_mi(mesh, st))
		else:
			wheels.append(_mi(mesh, wheel_parent, Transform3D(Basis.IDENTITY, pos)))
			var p := Node3D.new()
			p.position = pos + Vector3(0, -_wr[i] + 0.03, 0.12)
			add_child(p)
			rear_wheel_points.append(p)
	wheel_fl = wheels[0]
	wheel_fr = null if _bike else wheels[1]
	wheel_rl = wheels[1 if _bike else 2]
	wheel_rr = null if _bike else wheels[3]
	steer_fl = steers[0]
	steer_fr = null if _bike else steers[1]


## Seat, steering wheel and wheel layout per chassis (kept from the procedural karts).
func _layout(weight: String) -> void:
	match weight:
		"light":
			_wheel_defs = [[Vector3(-0.6, 0.27, -0.86), 0.27, 0.26], [Vector3(0.6, 0.27, -0.86), 0.27, 0.26], [Vector3(-0.62, 0.33, 0.8), 0.33, 0.36], [Vector3(0.62, 0.33, 0.8), 0.33, 0.36]]
			_seat = Vector3(0, 0.42, 0.3)
			_sw_pos = Vector3(0, 0.86, -0.2)
		"heavy":
			_wheel_defs = [[Vector3(-0.66, 0.31, -0.98), 0.31, 0.32], [Vector3(0.66, 0.31, -0.98), 0.31, 0.32], [Vector3(-0.68, 0.42, 0.92), 0.42, 0.44], [Vector3(0.68, 0.42, 0.92), 0.42, 0.44]]
			_seat = Vector3(0, 0.62, 0.32)
			_sw_pos = Vector3(0, 1.05, -0.24)
		_:
			_wheel_defs = [[Vector3(-0.61, 0.29, -0.88), 0.29, 0.29], [Vector3(0.61, 0.29, -0.88), 0.29, 0.29], [Vector3(-0.64, 0.35, 0.86), 0.35, 0.38], [Vector3(0.64, 0.35, 0.86), 0.35, 0.38]]
			_seat = Vector3(0, 0.55, 0.3)
			_sw_pos = Vector3(0, 0.98, -0.22)


## Racer template from its .glb: a tree of parts (body, Head, Eye_*, Wob_*,
## Spin_*), each one merged mesh in its own pivot frame. Cached per file.
static func _racer_template(path: String) -> Dictionary:
	if _racer_cache.has(path):
		return _racer_cache[path]
	var sc := _scene(path)
	if sc == null:
		return {}
	var root: Node = _find(sc, "Racer")
	if root == null:
		root = sc
	var t := _tpl_node(root, "body", Transform3D.IDENTITY)
	sc.free()
	_racer_cache[path] = t
	return t


static func _kind_of(n: Node) -> String:
	var nm := String(n.name)
	if nm == "Head":
		return "head"
	if nm.begins_with("Eye_"):
		return "eye"
	if nm.begins_with("Wob_"):
		return "wob"
	if nm.begins_with("Spin_"):
		return "spin"
	return ""


## xf: this part's frame relative to its parent part.
static func _tpl_node(n: Node, kind: String, xf: Transform3D) -> Dictionary:
	var node := {"name": String(n.name), "kind": kind, "xf": xf, "kids": []}
	# pivot keeps only the translation (spin parts keep their axes); the rest is baked
	var keep_basis := kind == "spin"
	var bake := Transform3D(Basis.IDENTITY if keep_basis else xf.basis, Vector3.ZERO)
	node["xf"] = Transform3D(xf.basis if keep_basis else Basis.IDENTITY, xf.origin)
	var g := Group.new()
	var pend: Array = []
	if n is MeshInstance3D:
		_bake_mesh(n as MeshInstance3D, bake, g)
	_tpl_walk(n, bake, g, pend)
	node["mesh"] = _finish_mesh(g) if not g.idx.is_empty() else null
	# both eyes blink together: fold simple Eye_* parts into one surface/pivot
	var eyes: Array = []
	for p: Array in pend:
		if p[1] == "eye" and not _has_special(p[0]):
			eyes.append(p)
	var kids: Array = []
	if eyes.size() >= 2:
		var piv := Vector3.ZERO
		for e: Array in eyes:
			piv += (e[2] as Transform3D).origin
		piv /= eyes.size()
		var eg := Group.new()
		for e: Array in eyes:
			var ex: Transform3D = e[2]
			var ebake := Transform3D(ex.basis, ex.origin - piv)
			if e[0] is MeshInstance3D:
				_bake_mesh(e[0] as MeshInstance3D, ebake, eg)
			_tpl_walk(e[0], ebake, eg, [])
		kids.append({"name": "Eyes", "kind": "eye", "xf": Transform3D(Basis.IDENTITY, piv), "kids": [],
			"mesh": _finish_mesh(eg, false) if not eg.idx.is_empty() else null})
	for p: Array in pend:
		if eyes.size() >= 2 and p in eyes:
			continue
		kids.append(_tpl_node(p[0], p[1], p[2]))
	node["kids"] = kids
	return node


static func _has_special(n: Node) -> bool:
	for ch in n.get_children():
		if _kind_of(ch) != "" or _has_special(ch):
			return true
	return false


## Folds plain meshes into g; special parts (Head/Eye/Wob/Spin) are queued as [node, kind, xf].
static func _tpl_walk(n: Node, xf: Transform3D, g: Group, pend: Array) -> void:
	for ch in n.get_children():
		if not ch is Node3D:
			continue
		var cx := xf * (ch as Node3D).transform
		var k := _kind_of(ch)
		if k != "":
			pend.append([ch, k, cx])
			continue
		if ch is MeshInstance3D:
			_bake_mesh(ch as MeshInstance3D, cx, g)
		_tpl_walk(ch, cx, g, pend)


func _build_driver_glb(path: String) -> bool:
	var t := _racer_template(path)
	if t.is_empty():
		return false
	driver = Node3D.new()
	driver.position = _seat
	body_root.add_child(driver)
	head = null
	if t["mesh"] != null:
		_mi(t["mesh"], driver)
	for k: Dictionary in t["kids"]:
		_spawn_part(k, driver)
	if head == null:
		head = Node3D.new()
		head.position = Vector3(0, 0.8, 0)
		driver.add_child(head)
	return true


func _spawn_part(t: Dictionary, parent: Node3D) -> void:
	var n := Node3D.new()
	n.name = t["name"]
	n.transform = t["xf"]
	parent.add_child(n)
	if t["mesh"] != null:
		var mi := _mi(t["mesh"], n)
		if t["kind"] == "eye":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match t["kind"]:
		"head":
			if head == null:
				head = n
		"eye":
			_eyes.append(n)
		"wob":
			var amp := Vector3(0.35, 0, 0.5)
			_wob.append({"n": n, "base": n.rotation, "amp": amp, "idle": 0.05, "f": randf_range(2.0, 3.2), "ph": randf() * TAU, "spin": 0.0})
		"spin":
			_wob.append({"n": n, "base": n.rotation, "amp": Vector3.ZERO, "idle": 0.0, "f": 1.0, "ph": 0.0, "spin": 2.0})
	for k: Dictionary in t["kids"]:
		_spawn_part(k, n)


# ============================================================ build

func build(c: Dictionary) -> void:
	var kart_col: Color = c["kart"]
	var body_col: Color = c["body"]
	var accent: Color = c["accent"]
	var weight: String = c.get("coachwork", c.get("chassis", c.get("weight", "medium")))
	_d = design(c.get("name", ""))
	if c.has("coachwork") and c["name"] == "Pippa Portabella":
		_d.num = "47" # Reserve 42 for Remy in the vintage field.
	if c.has("rim"):
		_d.rim = c.rim
	var second: Color = _d["second"]
	var rim_col: Color = _d["rim_col"]
	m_paint = lacquer(kart_col, 0.28)
	m_paint2 = lacquer(kart_col.darkened(0.25), 0.32)
	m_second = lacquer(second, 0.3)
	m_trim = plastic(accent, 0.35)
	m_chrome = metal(Color(0.93, 0.94, 0.97), 0.12)
	m_metal = metal(Color(0.56, 0.58, 0.63), 0.3)
	m_dark = L(Color(0.12, 0.12, 0.14), 0.66)
	m_carbon = L(Color(0.13, 0.13, 0.16), 0.55, 0.3)
	m_tire = L(Color(0.06, 0.058, 0.068), 0.96, 0.0, 0.0, 0.0, 0.0, K_TREAD)
	m_rim = lacquer(rim_col, 0.25)
	m_white = plastic(Color(0.98, 0.98, 0.98), 0.3)
	m_black = L(Color(0.04, 0.035, 0.06), 0.1, 0.0, 1.0)
	m_gloss = L(Color(0.98, 0.98, 0.98), 0.12, 0.0, 1.0)
	m_hl = LE(Color(1.0, 0.95, 0.75), 3.0)
	m_tl = LE(Color(1.0, 0.12, 0.1), 2.6)
	m_seat = fabric(Color(0.14, 0.14, 0.17), 0.85, 0.2)
	m_frame = L(_d.get("frame", kart_col.darkened(0.3)), 0.48, 0.35, 0.0, 0.05)
	m_mouth = L(Color(0.22, 0.06, 0.1), 0.6)
	m_spark = LE(Color.WHITE, 1.6)

	set_livery(c)

	body_root = Node3D.new()
	add_child(body_root)
	if weight not in ["light", "medium", "heavy"] or _kart_glb_ready(weight):
		_build_kart_glb(weight)
	else:
		var b := Batch.new()
		match weight:
			"light":
				_kart_light(b)
			"heavy":
				_kart_heavy(b)
			_:
				_kart_medium(b)
		_add_body_batch(b)
		_build_steering_wheel()
		_build_wheels()
	# The roadster was fitted around Remy's taller torso. Raise the other
	# drivers by the extra rim height, keeping the axle and grips fixed.
	if weight == "mistral" and c.get("name","") != "Remy":
		var rise := _sw_pos.y - _seat.y - .44
		const INSERT := "mistral_cushion"
		if not _part_cache.has(INSERT):
			var pad := Batch.new()
			pad.add(rbox(Vector3(.69,rise+.025,.52),.063),m_seat,T(Vector3.UP*(rise*.5-.0125)))
			_part_cache[INSERT] = _finish_mesh(pad.g)
		_mi(_part_cache[INSERT],body_root,T(_seat))
		_seat.y += rise
	var rp := RACER_DIR + String(c.get("name", "")).to_lower() + ".glb"
	if c.get("procedural_driver", false) or not has_glb(rp) or not _build_driver_glb(rp):
		_build_driver(c)
	_style = lean_style(_d["species"])
	_head_base = head.position
	_drv_base = driver.position
	_head_rot0 = _style.get("imb_head", Vector3.ZERO)
	head.rotation = _head_rot0
	_driver_rot = _style.get("imb_body", Vector3.ZERO)
	driver.rotation = _driver_rot
	racer_name = String(c.get("name", ""))
	_add_anchors()
	_attach_driver_rig()


## Folder name for a racer's driver rig: "Juke" -> "juke", "Star Dust" -> "star_dust".
static func driver_key(nm: String) -> String:
	return nm.to_lower().strip_edges().replace(" ", "_")


func _add_anchors() -> void:
	seat_anchor = Marker3D.new()
	seat_anchor.name = "SeatAnchor"
	seat_anchor.position = _seat
	body_root.add_child(seat_anchor)
	wheel_anchor = Marker3D.new()
	wheel_anchor.name = "SteeringWheelAnchor"
	wheel_anchor.position = _sw_pos
	wheel_anchor.rotation = Vector3.ZERO if _bike else Vector3(SW_TILT, 0, 0)
	body_root.add_child(wheel_anchor)
	grip_l = Marker3D.new()
	grip_l.name = "HandGrip_L"
	grip_l.position = Vector3(-SW_R, 0, 0)
	grip_r = Marker3D.new()
	grip_r.name = "HandGrip_R"
	grip_r.position = Vector3(SW_R, 0, 0)
	if _wood_rim:
		grip_l.position.x = -.198
		grip_r.position.x = .198
	var holder: Node3D = steering_wheel if steering_wheel != null else wheel_anchor
	holder.add_child(grip_l)
	holder.add_child(grip_r)


func _attach_driver_rig() -> void:
	var p := DRIVER_DIR + driver_key(racer_name) + "/driver.tscn"
	if racer_name == "" or not ResourceLoader.exists(p):
		return
	var ps := load(p) as PackedScene
	if ps == null:
		push_warning("Driver rig %s is not a scene" % p)
		return
	var n := ps.instantiate()
	if not n is DriverRig:
		push_warning("Driver rig %s: the root script must extend DriverRig" % p)
		n.free()
		return
	driver_rig = n as DriverRig
	driver_rig.kart_model = self
	seat_anchor.add_child(driver_rig)
	if driver_rig.replaces_builtin_driver:
		driver.visible = false
	driver_rig.rig_attached(self)


## Feeds the driver rig (if any). Kart calls this after animate() with its
## own snapshot; outside a race, animate() calls it with a parked-kart one.
func update_driver_rig(s: DriverState, dt: float) -> void:
	if driver_rig != null:
		driver_rig.driver_update(s, dt)


func _rig_showroom(dt: float, speed: float, steer: float) -> void:
	var p := get_parent()
	if driver_rig != null and (p == null or not p.has_method("get_driver_state")):
		driver_rig.driver_update(DriverState.showroom(self, speed, steer, dt), dt)


func _add_body_batch(b: Batch) -> void:
	body_root.add_child(b.commit())


func _attach(b: Batch, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := b.commit()
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _wobbler(b: Batch, parent: Node3D, pos: Vector3, rot: Vector3, amp: Vector3, idle := 0.04, freq := 2.5) -> MeshInstance3D:
	var mi := _attach(b, parent, pos, rot)
	_wob.append({"n": mi, "base": rot, "amp": amp, "idle": idle, "f": freq, "ph": randf() * TAU, "spin": 0.0})
	return mi


func _plate(b: Batch, pos: Vector3, rot: Vector3, w: float, h: float) -> void:
	var basis := Basis.from_euler(rot)
	b.add(rbox(Vector3(w + 0.035, h + 0.035, 0.02), 0.016), m_trim, Transform3D(basis, pos - basis.z * 0.006))
	b.add(rbox(Vector3(w, h, 0.026), 0.014), m_white, Transform3D(basis, pos))
	var l := Label3D.new()
	l.text = _d["num"]
	l.font = NUM_FONT
	l.font_size = 96
	l.outline_size = 0
	l.pixel_size = h * 0.0105
	l.modulate = Color(0.12, 0.12, 0.2)
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.position = pos + basis.z * 0.016
	l.rotation = rot
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_root.add_child(l)


## Decal on a side panel. side = +1 right, -1 left; polygon +x points forward.
func _side_decal(b: Batch, x: float, y: float, z: float, s: float, side: float) -> void:
	var rot := Vector3(0, PI * 0.5 * side, 0)
	var scl := Vector3(side, 1, 1)
	var t := T(Vector3(x * side, y, z), rot, scl)
	match _d["decal"]:
		"chevron":
			b.add(prism(poly_chevron(s), 0.02), m_second, t)
			b.add(prism(poly_chevron(s * 0.8), 0.02), m_white, t * T(Vector3(-0.17 * s, 0, 0)))
		"paw":
			b.add(cyl(0.11 * s, 0.11 * s, 0.02, 18), m_second, t * T(Vector3(0, -0.04 * s, 0), Vector3(PI / 2, 0, 0), Vector3(1.15, 1, 0.9)))
			for k in 4:
				var a := 0.55 + 0.68 * k
				b.add(cyl(0.045 * s, 0.045 * s, 0.02, 12), m_second, t * T(Vector3(cos(a) * 0.17 * s, 0.03 * s + sin(a) * 0.12 * s, 0), Vector3(PI / 2, 0, 0)))
		"star":
			b.add(prism(poly_star(5, 0.17 * s, 0.075 * s), 0.02), m_second, t)
			b.add(prism(poly_star(5, 0.1 * s, 0.045 * s), 0.024), m_white, t)
		"bolt":
			b.add(prism(poly_bolt(0.42 * s), 0.02), m_white, t)
		"heart":
			b.add(prism(poly_heart(0.17 * s), 0.02), m_second, t)
			b.add(prism(poly_heart(0.09 * s), 0.024), m_white, t * T(Vector3(0.04 * s, 0.035 * s, 0)))
		"flame":
			b.add(prism(poly_flame(0.9 * s), 0.02), L(Color(1.0, 0.82, 0.2), 0.2, 0.0, 1.0), t)
			b.add(prism(poly_flame(0.6 * s), 0.024), L(Color(1.0, 0.98, 0.85), 0.2, 0.0, 1.0), t * T(Vector3(0.08 * s, 0, 0)))
		"leaf":
			b.add(prism(poly_leaf(0.42 * s, 0.17 * s), 0.02), m_second, t * T(Vector3.ZERO, Vector3(0, 0, 0.25)))
			b.add(rbox(Vector3(0.36 * s, 0.012, 0.03), 0.005), m_paint2, t * T(Vector3.ZERO, Vector3(0, 0, 0.25)))
		"gear":
			b.add(prism(poly_gear(9, 0.16 * s, 0.12 * s), 0.02), L(Color(1.0, 0.8, 0.1), 0.25, 0.0, 0.9), t)
			b.add(cyl(0.055 * s, 0.055 * s, 0.03, 16), m_paint, t * T(Vector3.ZERO, Vector3(PI / 2, 0, 0)))
		_:
			b.add(prism(poly_star(5, 0.15 * s, 0.07 * s), 0.02), m_second, t)


func _headlight(b: Batch, p: Vector3, r: float, dir := Vector3(0, 0, -1)) -> void:
	var t := TA(p, dir)
	b.add(sph(r * 1.25, 16, 8), m_chrome, t * T(Vector3(0, r * 0.25, 0), Vector3.ZERO, Vector3(1, 0.6, 1)))
	b.add(tor(r * 0.9, r * 1.3, 20, 6), m_chrome, t * T(Vector3(0, r * 0.55, 0), Vector3.ZERO, Vector3(1, 0.6, 1)))
	b.add(sph(r, 16, 8), m_hl, t * T(Vector3(0, r * 0.45, 0), Vector3.ZERO, Vector3(1, 0.45, 1)))


# ============================================================ chassis: light buggy

func _kart_light(b: Batch) -> void:
	_wheel_defs = [[Vector3(-0.6, 0.27, -0.86), 0.27, 0.26], [Vector3(0.6, 0.27, -0.86), 0.27, 0.26], [Vector3(-0.62, 0.33, 0.8), 0.33, 0.36], [Vector3(0.62, 0.33, 0.8), 0.33, 0.36]]
	_seat = Vector3(0, 0.42, 0.3)
	_sw_pos = Vector3(0, 0.86, -0.2)
	var tr := pf([0.034])
	# floor pan + skid plate
	b.add(rbox(Vector3(0.78, 0.07, 1.95), 0.03), m_carbon, T(Vector3(0, 0.22, 0.0)))
	b.add(rbox(Vector3(0.5, 0.05, 0.4), 0.02), m_metal, T(Vector3(0, 0.2, -1.02), Vector3(0.35, 0, 0)))
	# nose cowl with centre stripe and grille
	b.add(rbox(Vector3(0.62, 0.3, 0.86), 0.13, Vector2(0.62, 0.6)), m_paint, T(Vector3(0, 0.37, -0.8)))
	b.add(rbox(Vector3(0.13, 0.02, 0.8), 0.008, Vector2(0.7, 1.0), 1), m_second, T(Vector3(0, 0.466, -0.8), Vector3(-0.14, 0, 0)))
	b.add(rbox(Vector3(0.3, 0.09, 0.04), 0.03), m_dark, T(Vector3(0, 0.3, -1.22)))
	for k in 3:
		b.add(rbox(Vector3(0.26, 0.012, 0.02), 0.005, Vector2.ONE, 1), m_chrome, T(Vector3(0, 0.275 + k * 0.025, -1.245)))
	# tube frame
	for s: float in [-1.0, 1.0]:
		b.add(tube(PackedVector3Array([Vector3(s * 0.28, 0.27, -1.18), Vector3(s * 0.4, 0.28, -0.6), Vector3(s * 0.42, 0.28, 0.4), Vector3(s * 0.36, 0.32, 1.1)]), tr), m_frame)
		# nerf bar between the wheels
		b.add(tube(bez3(Vector3(s * 0.42, 0.29, -0.5), Vector3(s * 0.64, 0.33, -0.48), Vector3(s * 0.64, 0.33, 0.38), Vector3(s * 0.42, 0.29, 0.42), 10), pf([0.03])), m_chrome)
		# front a-arms + coilover
		b.add(tube(PackedVector3Array([Vector3(s * 0.3, 0.27, -0.98), Vector3(s * 0.47, 0.27, -0.86), Vector3(s * 0.3, 0.27, -0.74)]), pf([0.022]), 6), m_metal)
		b.add(tube(helix(Vector3(s * 0.26, 0.56, -0.8), Vector3(s * 0.44, 0.31, -0.86), 0.045, 6.0, 60), pf([0.012]), 5, false), m_second)
		b.add(tube(PackedVector3Array([Vector3(s * 0.26, 0.56, -0.8), Vector3(s * 0.44, 0.31, -0.86)]), pf([0.018]), 6), m_chrome)
		# rear trailing arm + coilover
		b.add(tube(PackedVector3Array([Vector3(s * 0.36, 0.3, 0.55), Vector3(s * 0.46, 0.33, 0.8)]), pf([0.025]), 6), m_metal)
		b.add(tube(helix(Vector3(s * 0.3, 0.66, 0.72), Vector3(s * 0.45, 0.37, 0.8), 0.05, 6.0, 60), pf([0.013]), 5, false), m_second)
		b.add(tube(PackedVector3Array([Vector3(s * 0.3, 0.66, 0.72), Vector3(s * 0.45, 0.37, 0.8)]), pf([0.02]), 6), m_chrome)
		# roll-hoop braces
		b.add(tube(PackedVector3Array([Vector3(s * 0.3, 1.12, 0.72), Vector3(s * 0.34, 0.56, 1.1)]), tr), m_frame)
		# joints
		for p: Vector3 in [Vector3(s * 0.42, 0.28, -0.5), Vector3(s * 0.42, 0.28, 0.42), Vector3(s * 0.38, 0.3, 0.72)]:
			b.add(sph(0.045, 10, 6), m_chrome, T(p))
		# tail lights on the rear frame
		b.add(rbox(Vector3(0.1, 0.06, 0.04), 0.02), m_tl, T(Vector3(s * 0.33, 0.44, 1.12)))
	# roll hoop + dash hoop
	var hoop := PackedVector3Array()
	var dash := PackedVector3Array()
	for i in 17:
		var a := PI * i / 16.0
		var ca := cos(a)
		var sa := sin(a)
		var sx := signf(ca) * pow(absf(ca), 0.45)
		var sy := pow(sa, 0.45)
		hoop.append(Vector3(sx * 0.4, 0.3 + sy * 0.86, 0.72 + sy * 0.04))
		dash.append(Vector3(sx * 0.32, 0.3 + sy * 0.36, -0.4))
	b.add(tube(hoop, pf([0.042]), 10), m_frame)
	b.add(tube(dash, tr), m_frame)
	# front bumper loop
	b.add(tube(bez3(Vector3(-0.3, 0.27, -1.12), Vector3(-0.3, 0.32, -1.36), Vector3(0.3, 0.32, -1.36), Vector3(0.3, 0.27, -1.12), 12), pf([0.03])), m_chrome)
	# headlights on the dash hoop
	for s: float in [-1.0, 1.0]:
		_headlight(b, Vector3(s * 0.21, 0.67, -0.46), 0.065)
	# axle + steering column
	b.add(cyl(0.035, 0.035, 1.0, 8), m_metal, T(Vector3(0, 0.33, 0.8), Vector3(0, 0, PI / 2)))
	b.add(tube(PackedVector3Array([Vector3(0, 0.62, -0.43), _sw_pos]), pf([0.03]), 8), m_chrome)
	# bucket seat
	b.add(rbox(Vector3(0.5, 0.1, 0.46), 0.045), m_seat, T(Vector3(0, 0.37, 0.3)))
	b.add(rbox(Vector3(0.52, 0.62, 0.12), 0.06), m_seat, T(Vector3(0, 0.68, 0.58), Vector3(0.18, 0, 0)))
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.08, 0.5, 0.18), 0.04), m_second, T(Vector3(s * 0.27, 0.64, 0.52), Vector3(0.18, 0, 0)))
	# exposed engine
	b.add(rbox(Vector3(0.5, 0.3, 0.38), 0.06), m_metal, T(Vector3(0, 0.44, 0.94)))
	for s: float in [-1.0, 1.0]:
		for k in 3:
			b.add(rbox(Vector3(0.02, 0.2, 0.3), 0.008, Vector2.ONE, 1), m_chrome, T(Vector3(s * (0.265 + k * 0.03), 0.45, 0.94)))
	# rear engine cover with a centre stripe and chrome fasteners
	b.add(rbox(Vector3(0.46, 0.14, 0.44), 0.065), m_paint, T(Vector3(0, 0.66, 0.95)))
	b.add(rbox(Vector3(0.1, 0.02, 0.45), 0.008, Vector2.ONE, 1), m_second, T(Vector3(0, 0.731, 0.95)))
	for s: float in [-1.0, 1.0]:
		for k in 2:
			b.add(sph(0.016, 8, 4), m_chrome, T(Vector3(s * 0.17, 0.725, 0.8 + k * 0.3)))
	b.add(cyl(0.11, 0.11, 0.1, 18), m_trim, T(Vector3(-0.32, 0.52, 0.94), Vector3(0, 0, PI / 2)))
	b.add(cyl(0.08, 0.08, 0.12, 18), m_chrome, T(Vector3(-0.32, 0.52, 0.94), Vector3(0, 0, PI / 2)))
	b.add(cyl(0.07, 0.07, 0.05, 16), m_dark, T(Vector3(0.28, 0.42, 0.94), Vector3(0, 0, PI / 2)))
	# rear bumper
	b.add(tube(bez3(Vector3(-0.36, 0.3, 1.1), Vector3(-0.34, 0.33, 1.26), Vector3(0.34, 0.33, 1.26), Vector3(0.36, 0.3, 1.1), 12), pf([0.03])), m_chrome)
	# number plates + side decals
	_plate(b, Vector3(0, 0.44, -1.08), Vector3(-0.62, PI, 0), 0.24, 0.14)
	_plate(b, Vector3(0, 0.5, 1.17), Vector3(-0.05, 0, 0), 0.26, 0.15)
	for s: float in [-1.0, 1.0]:
		_side_decal(b, 0.29, 0.39, -0.74, 0.55, s)
	# spoiler
	match _d["wing"]:
		"hoop":
			b.add(tube(bez3(Vector3(-0.42, 0.55, 1.04), Vector3(-0.5, 1.3, 1.12), Vector3(0.5, 1.3, 1.12), Vector3(0.42, 0.55, 1.04), 18), pf([0.04]), 10), m_paint)
			b.add(rbox(Vector3(0.62, 0.05, 0.26), 0.02, Vector2(1.0, 1.0)), m_second, T(Vector3(0, 1.08, 1.12), Vector3(0.12, 0, 0)))
			b.add(prism(poly_star(5, 0.11, 0.05), 0.03), m_paint, T(Vector3(0, 1.17, 1.12)))
		"fan":
			for k in 5:
				var a := (k - 2) * 0.32
				var col := m_paint if k % 2 == 0 else m_second
				b.add(prism(poly_leaf(0.55, 0.17), 0.03), col, T(Vector3(0, 0.6, 1.08), Vector3(0.35, 0, 0)) * T(Vector3.ZERO, Vector3(0, 0, PI / 2 + a)) * T(Vector3(0.26, 0, -0.01 * k)))
		_:
			for s: float in [-1.0, 1.0]:
				b.add(tube(PackedVector3Array([Vector3(s * 0.18, 0.6, 0.98), Vector3(s * 0.22, 0.98, 1.08)]), pf([0.025]), 6), m_dark)
				b.add(rbox(Vector3(0.03, 0.2, 0.32), 0.012), m_second, T(Vector3(s * 0.5, 0.98, 1.1)))
			b.add(rbox(Vector3(1.0, 0.05, 0.28), 0.022), m_paint, T(Vector3(0, 1.0, 1.1), Vector3(0.12, 0, 0)))
			b.add(rbox(Vector3(1.0, 0.02, 0.05), 0.008), m_second, T(Vector3(0, 1.04, 1.22), Vector3(0.12, 0, 0)))
	# exhaust
	match _d["exhaust"]:
		"single":
			var pts := bez3(Vector3(0.16, 0.5, 1.0), Vector3(0.3, 0.52, 1.12), Vector3(0.3, 0.75, 1.15), Vector3(0.3, 0.92, 1.24), 10)
			b.add(tube(pts, pf([0.05]), 10), m_chrome)
			_pipe_tip(b, Vector3(0.3, 0.93, 1.245), Vector3(0, 0.45, 0.25), 0.065)
			_exhaust_point(Vector3(0.3, 0.94, 1.25), Vector3(-1.05, 0, 0))
		_:
			for s: float in [-1.0, 1.0]:
				b.add(tube(bez(Vector3(s * 0.12, 0.42, 1.06), Vector3(s * 0.16, 0.42, 1.2), Vector3(s * 0.17, 0.46, 1.3), 6), pf([0.052]), 10), m_chrome)
				_pipe_tip(b, Vector3(s * 0.17, 0.46, 1.3), Vector3(0, 0.1, 1), 0.062)
				_exhaust_point(Vector3(s * 0.17, 0.46, 1.31), Vector3.ZERO)


func _exhaust_point(p: Vector3, rot: Vector3) -> void:
	var ex := Node3D.new()
	ex.position = p
	ex.rotation = rot
	body_root.add_child(ex)
	exhaust_points.append(ex)


# ============================================================ chassis: medium kart

func _kart_medium(b: Batch) -> void:
	_wheel_defs = [[Vector3(-0.61, 0.29, -0.88), 0.29, 0.29], [Vector3(0.61, 0.29, -0.88), 0.29, 0.29], [Vector3(-0.64, 0.35, 0.86), 0.35, 0.38], [Vector3(0.64, 0.35, 0.86), 0.35, 0.38]]
	_seat = Vector3(0, 0.55, 0.3)
	_sw_pos = Vector3(0, 0.98, -0.22)
	b.add(rbox(Vector3(1.0, 0.08, 2.2), 0.03), m_carbon, T(Vector3(0, 0.2, 0.0)))
	# tub, hood, cowl
	b.add(rbox(Vector3(0.95, 0.34, 2.3), 0.16, Vector2(0.8, 0.8)), m_paint, T(Vector3(0, 0.38, -0.02)))
	b.add(rbox(Vector3(0.78, 0.3, 1.0), 0.15, Vector2(0.7, 0.62)), m_paint, T(Vector3(0, 0.58, -0.68)))
	b.add(rbox(Vector3(0.82, 0.34, 0.62), 0.15), m_paint, T(Vector3(0, 0.6, 0.86)))
	# hood stripes
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.07, 0.016, 0.92), 0.006, Vector2(0.8, 1.0), 1), m_second, T(Vector3(s * 0.1, 0.705, -0.66), Vector3(-0.12, 0, 0)))
	# cockpit padding ring
	b.add(tor(0.27, 0.37, 28, 8), m_dark, T(Vector3(0, 0.56, 0.24), Vector3.ZERO, Vector3(1.12, 0.7, 1.3)))
	# cowl vents + stripe
	for s: float in [-1.0, 1.0]:
		for k in 3:
			b.add(rbox(Vector3(0.13, 0.02, 0.045), 0.01, Vector2.ONE, 1), m_dark, T(Vector3(s * 0.2, 0.765, 0.78 + k * 0.09)))
	# engine cover centre stripe + rear light bar
	b.add(rbox(Vector3(0.12, 0.024, 0.64), 0.01, Vector2.ONE, 1), m_second, T(Vector3(0, 0.772, 0.86)))
	b.add(rbox(Vector3(0.12, 0.2, 0.024), 0.01, Vector2.ONE, 1), m_second, T(Vector3(0, 0.69, 1.172)))
	b.add(rbox(Vector3(0.62, 0.045, 0.03), 0.018), m_tl, T(Vector3(0, 0.735, 1.165)))
	for s: float in [-1.0, 1.0]:
		b.add(tube(helix(Vector3(s * 0.28, 0.62, -0.86), Vector3(s * 0.47, 0.33, -0.88), 0.045, 6.0, 32), pf([0.012]), 5, false), m_second)
		b.add(tube(PackedVector3Array([Vector3(s * 0.28, 0.62, -0.86), Vector3(s * 0.47, 0.33, -0.88)]), pf([0.018]), 6), m_chrome)
	b.add(rbox(Vector3(0.84, 0.05, 0.06), 0.02), m_second, T(Vector3(0, 0.62, 1.15)))
	# side pods with intakes
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.3, 0.3, 1.0), 0.13, Vector2(0.75, 0.85)), m_paint2, T(Vector3(s * 0.56, 0.38, -0.02)))
		b.add(rbox(Vector3(0.2, 0.16, 0.05), 0.05), m_dark, T(Vector3(s * 0.56, 0.38, -0.52)))
		b.add(rbox(Vector3(0.03, 0.05, 0.8), 0.015), m_second, T(Vector3(s * 0.71, 0.3, -0.02)))
		_side_decal(b, 0.713, 0.42, 0.0, 0.62, s)
		# mirror
		b.add(tube(PackedVector3Array([Vector3(s * 0.38, 0.66, -0.3), Vector3(s * 0.52, 0.82, -0.3)]), pf([0.018]), 6), m_dark)
		b.add(rbox(Vector3(0.15, 0.09, 0.07), 0.03), m_paint, T(Vector3(s * 0.56, 0.84, -0.3)))
		b.add(rbox(Vector3(0.12, 0.065, 0.02), 0.02), m_chrome, T(Vector3(s * 0.56, 0.84, -0.265)))
		# headlight
		_headlight(b, Vector3(s * 0.24, 0.53, -1.16), 0.07)
		# tail light
		b.add(rbox(Vector3(0.14, 0.07, 0.03), 0.025), m_tl, T(Vector3(s * 0.28, 0.66, 1.17)))
	# grille + bumpers
	b.add(rbox(Vector3(0.24, 0.1, 0.04), 0.035), m_dark, T(Vector3(0, 0.5, -1.17)))
	b.add(rbox(Vector3(1.2, 0.17, 0.2), 0.085), m_dark, T(Vector3(0, 0.27, -1.24)))
	b.add(rbox(Vector3(1.0, 0.03, 0.03), 0.012), m_chrome, T(Vector3(0, 0.34, -1.33)))
	b.add(rbox(Vector3(1.05, 0.15, 0.18), 0.07), m_dark, T(Vector3(0, 0.27, 1.2)))
	# dashboard + gauges + column
	b.add(rbox(Vector3(0.5, 0.12, 0.14), 0.05), m_dark, T(Vector3(0, 0.78, -0.24), Vector3(-0.3, 0, 0)))
	for s: float in [-1.0, 1.0]:
		b.add(cyl(0.035, 0.035, 0.02, 14), m_white, T(Vector3(s * 0.14, 0.82, -0.18), Vector3(PI / 2 - 0.3, 0, 0)))
	b.add(tube(PackedVector3Array([Vector3(0, 0.74, -0.32), _sw_pos]), pf([0.03]), 8), m_chrome)
	# seat back
	b.add(rbox(Vector3(0.56, 0.5, 0.12), 0.06), m_seat, T(Vector3(0, 0.8, 0.52), Vector3(0.2, 0, 0)))
	# plates
	_plate(b, Vector3(0, 0.65, -1.08), Vector3(-0.55, PI, 0), 0.24, 0.14)
	_plate(b, Vector3(0, 0.6, 1.18), Vector3.ZERO, 0.28, 0.16)
	# spoiler
	match _d["wing"]:
		"duck":
			b.add(rbox(Vector3(0.86, 0.07, 0.3), 0.03), m_paint, T(Vector3(0, 0.82, 1.12), Vector3(0.4, 0, 0)))
			b.add(rbox(Vector3(0.86, 0.03, 0.05), 0.012), m_second, T(Vector3(0, 0.89, 1.25), Vector3(0.4, 0, 0)))
			for s: float in [-1.0, 1.0]:
				b.add(rbox(Vector3(0.04, 0.2, 0.3), 0.015), m_second, T(Vector3(s * 0.44, 0.84, 1.1)))
		"leaf":
			var leaf_m := L(Color(0.32, 0.78, 0.36), 0.25, 0.0, 1.0, 0.2)
			b.add(prism(poly_leaf(1.25, 0.38), 0.04), leaf_m, T(Vector3(0, 0.98, 1.06), Vector3(PI / 2 - 0.12, 0, 0)))
			b.add(rbox(Vector3(1.1, 0.02, 0.025), 0.008), m_second, T(Vector3(0, 1.005, 1.06)))
			for k in 4:
				var x := -0.36 + k * 0.24
				b.add(rbox(Vector3(0.02, 0.012, 0.15), 0.005, Vector2.ONE, 1), m_second, T(Vector3(x, 1.0, 1.06), Vector3(0, 0.6 if x < 0 else -0.6, 0)))
			b.add(tube(bez3(Vector3(0, 0.76, 0.98), Vector3(0.12, 0.85, 1.12), Vector3(-0.12, 0.9, 0.98), Vector3(0, 0.97, 1.06), 12), pf([0.035]), 8), L(Color(0.25, 0.55, 0.25), 0.4, 0.0, 0.6))
		_:
			for s: float in [-1.0, 1.0]:
				b.add(rbox(Vector3(0.05, 0.24, 0.16), 0.02), m_second, T(Vector3(s * 0.25, 0.86, 1.04), Vector3(-0.15, 0, 0)))
				b.add(rbox(Vector3(0.04, 0.26, 0.42), 0.015), m_second, T(Vector3(s * 0.66, 0.95, 1.06)))
			b.add(rbox(Vector3(1.32, 0.06, 0.34), 0.025), m_paint2, T(Vector3(0, 0.96, 1.06), Vector3(0.14, 0, 0)))
			b.add(rbox(Vector3(1.32, 0.04, 0.12), 0.015), m_paint, T(Vector3(0, 1.03, 1.2), Vector3(0.5, 0, 0)))
	# exhaust
	match _d["exhaust"]:
		"triple":
			for k in 3:
				var x := (k - 1) * 0.15
				b.add(cyl(0.05, 0.05, 0.22, 12), m_chrome, T(Vector3(x, 0.42, 1.2), Vector3(PI / 2, 0, 0)))
				_pipe_tip(b, Vector3(x, 0.42, 1.31), Vector3(0, 0, 1), 0.058)
				_exhaust_point(Vector3(x, 0.42, 1.32), Vector3.ZERO)
		"curly":
			var pts := PackedVector3Array()
			for i in 25:
				var t := float(i) / 24.0
				var a := t * TAU * 1.1
				pts.append(Vector3(0.3 + sin(a) * 0.07 * (1.0 - t), 0.46 + t * 0.22 + (1.0 - cos(a)) * 0.07 * (1.0 - t), 1.08 + t * 0.22))
			b.add(tube(pts, pf([0.04]), 8), m_chrome)
			_pipe_tip(b, pts[24], pts[24] - pts[23], 0.055)
			_exhaust_point(pts[24], Vector3(-0.3, 0, 0))
			b.add(tube(PackedVector3Array([Vector3(-0.3, 0.42, 1.08), Vector3(-0.3, 0.42, 1.3)]), pf([0.05]), 10), m_chrome)
			_pipe_tip(b, Vector3(-0.3, 0.42, 1.3), Vector3(0, 0, 1), 0.062)
			_exhaust_point(Vector3(-0.3, 0.42, 1.31), Vector3.ZERO)
		_:
			for s: float in [-1.0, 1.0]:
				b.add(tube(bez(Vector3(s * 0.32, 0.46, 1.08), Vector3(s * 0.33, 0.44, 1.22), Vector3(s * 0.34, 0.45, 1.3), 6), pf([0.05]), 10), m_chrome)
				_pipe_tip(b, Vector3(s * 0.34, 0.45, 1.305), Vector3(0, 0, 1), 0.068)
				_exhaust_point(Vector3(s * 0.34, 0.45, 1.31), Vector3.ZERO)


# ============================================================ chassis: heavy bruiser

func _fender(b: Batch, c: Vector3, r: float, w: float, a0: float, a1: float, m: Look) -> void:
	var th := 0.07
	var prof := PackedVector2Array()
	var cr := 0.03
	var hw := w * 0.5
	# rounded-rect loop, counter-clockwise in (r, y)
	var corners := [[Vector2(r + th - cr, -hw + cr), -PI / 2], [Vector2(r + th - cr, hw - cr), 0.0], [Vector2(r + cr, hw - cr), PI / 2], [Vector2(r + cr, -hw + cr), PI]]
	for cd: Array in corners:
		var cc: Vector2 = cd[0]
		var st: float = cd[1]
		for k in 3:
			var a := st + PI / 2 * k / 2.0
			prof.append(cc + Vector2(cos(a), sin(a)) * cr)
	b.add(lathe(prof, 18, a0, a1, true), m, T(c, Vector3(0, 0, PI / 2)))


func _kart_heavy(b: Batch) -> void:
	_wheel_defs = [[Vector3(-0.66, 0.31, -0.98), 0.31, 0.32], [Vector3(0.66, 0.31, -0.98), 0.31, 0.32], [Vector3(-0.68, 0.42, 0.92), 0.42, 0.44], [Vector3(0.68, 0.42, 0.92), 0.42, 0.44]]
	_seat = Vector3(0, 0.62, 0.32)
	_sw_pos = Vector3(0, 1.05, -0.24)
	var truck: bool = _d["species"] == "mech"
	b.add(rbox(Vector3(1.2, 0.1, 2.5), 0.04), m_carbon, T(Vector3(0, 0.22, 0.0)))
	b.add(rbox(Vector3(1.12, 0.44, 2.6), 0.18, Vector2(0.9, 0.75)), m_paint, T(Vector3(0, 0.47, -0.02)))
	b.add(rbox(Vector3(0.98, 0.3, 1.05), 0.15, Vector2(0.85, 0.7)), m_paint, T(Vector3(0, 0.72, -0.74)))
	b.add(rbox(Vector3(1.04, 0.36, 0.72), 0.16), m_paint, T(Vector3(0, 0.72, 0.94)))
	# chunky side skirts + rivets
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.16, 0.16, 1.0), 0.06), m_paint2, T(Vector3(s * 0.55, 0.3, -0.02)))
		for k in 6:
			b.add(sph(0.018, 8, 4), m_chrome, T(Vector3(s * 0.635, 0.33, -0.42 + k * 0.16)))
		_side_decal(b, 0.545, 0.52, -0.05, 0.72, s)
		# fenders
		_fender(b, Vector3(s * 0.68, 0.42, 0.92), 0.48, 0.48, -1.75, 1.7, m_paint)
		_fender(b, Vector3(s * 0.66, 0.31, -0.98), 0.37, 0.36, -1.6, 1.8, m_paint2)
		# mirrors
		b.add(tube(PackedVector3Array([Vector3(s * 0.42, 0.8, -0.32), Vector3(s * 0.56, 0.95, -0.32)]), pf([0.02]), 6), m_dark)
		b.add(rbox(Vector3(0.16, 0.1, 0.08), 0.035), m_paint, T(Vector3(s * 0.6, 0.97, -0.32)))
		b.add(rbox(Vector3(0.13, 0.075, 0.02), 0.02), m_chrome, T(Vector3(s * 0.6, 0.97, -0.28)))
		# tail lights
		b.add(rbox(Vector3(0.2, 0.08, 0.03), 0.03), m_tl, T(Vector3(s * 0.32, 0.8, 1.3)))
	# cockpit ring, dash, column, seat
	b.add(tor(0.3, 0.42, 28, 8), m_dark, T(Vector3(0, 0.68, 0.26), Vector3.ZERO, Vector3(1.15, 0.7, 1.3)))
	b.add(rbox(Vector3(0.56, 0.14, 0.15), 0.05), m_dark, T(Vector3(0, 0.88, -0.26), Vector3(-0.3, 0, 0)))
	for s: float in [-1.0, 1.0]:
		b.add(cyl(0.04, 0.04, 0.02, 14), m_white, T(Vector3(s * 0.16, 0.92, -0.2), Vector3(PI / 2 - 0.3, 0, 0)))
	b.add(tube(PackedVector3Array([Vector3(0, 0.84, -0.36), _sw_pos]), pf([0.032]), 8), m_chrome)
	b.add(rbox(Vector3(0.62, 0.5, 0.14), 0.06), m_seat, T(Vector3(0, 0.9, 0.58), Vector3(0.2, 0, 0)))
	# bumpers
	b.add(rbox(Vector3(1.3, 0.2, 0.22), 0.09), m_dark, T(Vector3(0, 0.3, -1.3)))
	b.add(rbox(Vector3(1.2, 0.2, 0.2), 0.08), m_dark, T(Vector3(0, 0.32, 1.3)))
	_plate(b, Vector3(0, 0.82, -1.1), Vector3(-0.6, PI, 0), 0.26, 0.15)
	if truck:
		_heavy_truck(b)
	else:
		_heavy_hotrod(b)


func _heavy_hotrod(b: Batch) -> void:
	# bull bar
	for s: float in [-1.0, 1.0]:
		b.add(tube(bez(Vector3(s * 0.48, 0.28, -1.32), Vector3(s * 0.5, 0.72, -1.38), Vector3(s * 0.38, 0.74, -1.3), 8), pf([0.04]), 10), m_chrome)
		_headlight(b, Vector3(s * 0.2, 0.62, -1.28), 0.07)
		_headlight(b, Vector3(s * 0.38, 0.5, -1.36), 0.06)
	b.add(tube(PackedVector3Array([Vector3(-0.38, 0.74, -1.3), Vector3(0.38, 0.74, -1.3)]), pf([0.04]), 10), m_chrome)
	b.add(tube(PackedVector3Array([Vector3(-0.49, 0.42, -1.35), Vector3(0.49, 0.42, -1.35)]), pf([0.035]), 10), m_chrome)
	# supercharger on the hood
	b.add(rbox(Vector3(0.4, 0.2, 0.46), 0.05), m_chrome, T(Vector3(0, 0.95, -0.72)))
	for k in 5:
		b.add(rbox(Vector3(0.44, 0.02, 0.025), 0.008, Vector2.ONE, 1), m_metal, T(Vector3(0, 0.9 + k * 0.025, -0.95)))
	b.add(rbox(Vector3(0.36, 0.16, 0.34), 0.06, Vector2(0.9, 0.8)), m_second, T(Vector3(0, 1.12, -0.74)))
	b.add(rbox(Vector3(0.28, 0.1, 0.04), 0.03), m_dark, T(Vector3(0, 1.13, -0.92)))
	b.add(cyl(0.07, 0.07, 0.06, 16), m_chrome, T(Vector3(0.12, 0.84, -1.22), Vector3(PI / 2, 0, 0)))
	b.add(cyl(0.05, 0.05, 0.06, 16), m_chrome, T(Vector3(-0.12, 0.8, -1.22), Vector3(PI / 2, 0, 0)))
	b.add(tor(0.06, 0.085, 16, 4), m_dark, T(Vector3(0.0, 0.82, -1.2), Vector3(PI / 2, 0, 0), Vector3(2.4, 1, 1)))
	# hood stripes
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.1, 0.016, 0.98), 0.006, Vector2(0.85, 1.0), 1), m_second, T(Vector3(s * 0.32, 0.86, -0.72), Vector3(-0.1, 0, 0)))
	# big wing on swan-neck struts
	for s: float in [-1.0, 1.0]:
		b.add(tube(bez(Vector3(s * 0.3, 0.88, 1.16), Vector3(s * 0.3, 1.02, 1.32), Vector3(s * 0.3, 1.06, 1.12), 8), pf([0.035]), 8), m_dark)
		b.add(rbox(Vector3(0.05, 0.3, 0.5), 0.02), m_paint2, T(Vector3(s * 0.78, 1.02, 1.12)))
		b.add(prism(poly_flame(0.38), 0.06), L(Color(1.0, 0.82, 0.2), 0.3, 0.0, 1.0), T(Vector3(s * 0.78, 1.02, 1.12), Vector3(0, PI * 0.5 * s, 0), Vector3(s, 1, 1)))
	b.add(rbox(Vector3(1.56, 0.07, 0.42), 0.03), m_paint, T(Vector3(0, 1.07, 1.12), Vector3(0.12, 0, 0)))
	b.add(rbox(Vector3(1.56, 0.03, 0.08), 0.012), m_second, T(Vector3(0, 1.11, 1.3), Vector3(0.12, 0, 0)))
	# raised rear engine cover with a racing stripe, and a light bar under the wing
	b.add(rbox(Vector3(0.4, 0.12, 0.62), 0.05, Vector2(0.85, 1.0)), m_paint2, T(Vector3(0, 0.93, 0.94)))
	b.add(rbox(Vector3(0.12, 0.02, 0.63), 0.008, Vector2.ONE, 1), m_second, T(Vector3(0, 0.993, 0.94)))
	b.add(rbox(Vector3(0.7, 0.05, 0.03), 0.02), m_tl, T(Vector3(0, 0.86, 1.305)))
	# four exhaust stacks
	for s: float in [-1.0, 1.0]:
		for k in 2:
			var x := s * (0.34 + k * 0.13)
			var z := 0.66 + k * 0.1
			var top := Vector3(x, 1.36 - k * 0.06, z + 0.16)
			b.add(tube(PackedVector3Array([Vector3(x, 0.84, z), Vector3(x, 1.02, z + 0.03), top]), pf([0.06]), 12), m_chrome)
			_pipe_tip(b, top, Vector3(0, 1, 0.5), 0.07)
			b.add(tor(0.06, 0.08, 16, 5), m_dark, T(Vector3(x, 0.9, z)))
			_exhaust_point(top + Vector3(0, 0.01, 0), Vector3(-1.1, 0, 0))
	_plate(b, Vector3(0, 0.62, 1.31), Vector3.ZERO, 0.3, 0.17)


func _heavy_truck(b: Batch) -> void:
	var hazard := L(Color(1.0, 0.8, 0.1), 0.3, 0.0, 0.8)
	# hazard stripes on both bumpers
	for z: float in [-1.415, 1.405]:
		for k in 7:
			b.add(rbox(Vector3(0.07, 0.17, 0.02), 0.01, Vector2.ONE, 1), hazard, T(Vector3(-0.48 + k * 0.16, 0.3, z), Vector3(0, 0, 0.6)))
	# winch on the front bumper
	b.add(cyl(0.07, 0.07, 0.34, 16), m_metal, T(Vector3(0, 0.48, -1.32), Vector3(0, 0, PI / 2)))
	b.add(cyl(0.075, 0.075, 0.26, 16), L(Color(0.75, 0.75, 0.7), 0.6, 0.6), T(Vector3(0, 0.48, -1.32), Vector3(0, 0, PI / 2)))
	b.add(tor(0.025, 0.05, 12, 6), m_chrome, T(Vector3(0, 0.36, -1.43), Vector3(PI / 2, 0, 0)))
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.16, 0.11, 0.05), 0.03), m_hl, T(Vector3(s * 0.32, 0.6, -1.25)))
		b.add(rbox(Vector3(0.19, 0.14, 0.04), 0.035), m_chrome, T(Vector3(s * 0.32, 0.6, -1.23)))
	# roll cage with light bar
	var cage := PackedVector3Array()
	for i in 13:
		var a := PI * i / 12.0
		var ca := cos(a)
		cage.append(Vector3(signf(ca) * pow(absf(ca), 0.35) * 0.5, 0.8 + pow(sin(a), 0.35) * 0.42, 0.72))
	b.add(tube(cage, pf([0.045]), 10), m_dark)
	for s: float in [-1.0, 1.0]:
		b.add(tube(PackedVector3Array([Vector3(s * 0.45, 1.16, 0.74), Vector3(s * 0.45, 0.92, 1.22)]), pf([0.04]), 8), m_dark)
	b.add(rbox(Vector3(0.7, 0.09, 0.11), 0.03), m_dark, T(Vector3(0, 1.26, 0.74)))
	for k in 3:
		b.add(rbox(Vector3(0.16, 0.06, 0.03), 0.02), LE(Color(1.0, 0.6, 0.1), 2.5), T(Vector3(-0.22 + k * 0.22, 1.26, 0.68)))
	# toolbox on the rear deck
	var red := L(Color(0.88, 0.2, 0.16), 0.2, 0.1, 1.0, 0.15)
	b.add(rbox(Vector3(0.6, 0.2, 0.3), 0.03), red, T(Vector3(0, 1.0, 1.0)))
	b.add(rbox(Vector3(0.62, 0.025, 0.32), 0.01), m_dark, T(Vector3(0, 1.04, 1.0)))
	b.add(tube(PackedVector3Array([Vector3(-0.12, 1.1, 1.0), Vector3(-0.1, 1.15, 1.0), Vector3(0.1, 1.15, 1.0), Vector3(0.12, 1.1, 1.0)]), pf([0.015]), 6), m_chrome)
	# spare tyre on the tailgate, number on its hub
	var sp := Batch.new()
	_tyre(sp, 0.27, 0.16, "knobby")
	var spare_mesh := sp.commit()
	spare_mesh.position = Vector3(0, 0.78, 1.36)
	spare_mesh.rotation = Vector3(0, PI / 2, 0)
	body_root.add_child(spare_mesh)
	b.add(cyl(0.17, 0.17, 0.12, 24), m_paint2, T(Vector3(0, 0.78, 1.36), Vector3(PI / 2, 0, 0)))
	b.add(cyl(0.05, 0.05, 0.1, 6), m_metal, T(Vector3(0, 0.78, 1.33), Vector3(PI / 2, 0, 0)))
	_plate(b, Vector3(0, 0.78, 1.43), Vector3.ZERO, 0.2, 0.13)
	# low rear pipes + side smokestack
	for s: float in [-1.0, 1.0]:
		b.add(tube(PackedVector3Array([Vector3(s * 0.38, 0.47, 1.18), Vector3(s * 0.4, 0.47, 1.42)]), pf([0.055]), 10), m_chrome)
		_pipe_tip(b, Vector3(s * 0.4, 0.47, 1.425), Vector3(0, 0, 1), 0.068)
		_exhaust_point(Vector3(s * 0.4, 0.47, 1.43), Vector3.ZERO)
	b.add(tube(PackedVector3Array([Vector3(0.5, 0.82, 0.46), Vector3(0.52, 1.25, 0.48)]), pf([0.05]), 10), m_chrome)
	b.add(cyl(0.085, 0.07, 0.04, 14), m_dark, T(Vector3(0.52, 1.3, 0.5), Vector3(-0.4, 0, 0)))


# ============================================================ steering wheel

func _build_steering_wheel() -> void:
	var pivot := Node3D.new()
	pivot.position = _sw_pos
	pivot.rotation = Vector3(SW_TILT, 0, 0)
	body_root.add_child(pivot)
	var b := Batch.new()
	b.add(tor(SW_R - 0.025, SW_R + 0.025, 28, 8), m_dark)
	b.add(tor(SW_R - 0.022, SW_R + 0.022, 28, 6), m_trim, T(Vector3(0, 0.002, 0), Vector3.ZERO, Vector3(0.98, 1.2, 0.98)))
	for k in 3:
		var a := PI * 0.5 + TAU * k / 3.0
		b.add(rbox(Vector3(SW_R, 0.02, 0.035), 0.01, Vector2.ONE, 1), m_dark, T(Vector3(cos(a), 0, sin(a)) * SW_R * 0.5, Vector3(0, -a, 0)))
	b.add(cyl(0.05, 0.055, 0.05, 16), m_paint, T(Vector3(0, 0.01, 0)))
	b.add(cyl(0.025, 0.025, 0.06, 12), m_chrome, T(Vector3(0, 0.015, 0)))
	steering_wheel = _attach(b, pivot)


# ============================================================ wheels

func _tyre(b: Batch, r: float, w: float, tread: String) -> void:
	b.add(tyre_geo(r, w, tread), m_tire, T(Vector3.ZERO, Vector3(0, 0, PI / 2)))


func _pipe_tip(b: Batch, p: Vector3, dir: Vector3, r: float) -> void:
	var t := TA(p, dir)
	b.add(cyl(r * 1.1, r * 0.9, r * 1.4, 16), m_chrome, t * T(Vector3(0, -r * 0.75, 0)))
	b.add(tor(r * 0.84, r * 1.2, 18, 6), m_chrome, t)
	b.add(cyl(r * 0.88, r * 0.88, 0.01, 14), L(Color(0.03, 0.03, 0.035), 0.9), t * T(Vector3(0, -r * 0.02, 0)))


## outer: which side of the push-local Y faces away from the kart (+1 for
## the left wheels, -1 for the right). Only that face gets the detailed rim.
func _wheel_mesh(r: float, w: float, outer: float) -> ArrayMesh:
	var b := Batch.new()
	var species: String = _d["species"]
	var tread := "block"
	if species in ["robot", "slim", "bird"]:
		tread = "rib"
	elif species in ["brute", "mech"]:
		tread = "knobby"
	_tyre(b, r, w, tread)
	_tag_tyre(b.g, 0)
	var ri := r * 0.56
	b.push(T(Vector3.ZERO, Vector3(0, 0, PI / 2)))
	b.add(cyl(ri * 1.01, ri * 1.01, w * 0.86, 24), m_rim)
	b.push(T(Vector3(0, outer * w * 0.43, 0), Vector3.ZERO, Vector3(1, outer, 1)))
	_rim_face(b, ri)
	b.pop()
	# inner face: plain dish + hub stub on the axle side
	b.add(cyl(ri * 0.5, ri * 0.7, 0.05, 16), m_metal, T(Vector3(0, -outer * (w * 0.43 + 0.02), 0)))
	b.pop()
	return b.build_mesh()


## One face of a rim, in a frame where +Y points out of the wheel.
func _rim_face(b: Batch, ri: float) -> void:
	b.add(tor(ri * 0.86, ri * 1.04, 28, 6), m_chrome, T(Vector3(0, 0.0, 0), Vector3.ZERO, Vector3(1, 0.7, 1)))
	match _d["rim"]:
		"spokes5":
			b.add(cyl(ri * 0.9, ri * 0.9, 0.02, 24), m_dark, T(Vector3(0, -0.02, 0)))
			for k in 5:
				var a := TAU * k / 5.0
				b.add(rbox(Vector3(ri * 0.85, 0.035, 0.07), 0.015, Vector2.ONE, 1), m_rim, T(Vector3(cos(a), 0, sin(a)) * ri * 0.45 + Vector3(0, 0.01, 0), Vector3(0, -a, 0)))
			b.add(sph(ri * 0.3, 16, 8), m_chrome, T(Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1, 0.55, 1)))
		"six":
			b.add(cyl(ri * 0.9, ri * 0.9, 0.02, 24), m_rim, T(Vector3(0, -0.015, 0)))
			for k in 6:
				var a := TAU * k / 6.0
				b.add(rbox(Vector3(ri * 0.8, 0.03, 0.035), 0.012, Vector2.ONE, 1), m_chrome, T(Vector3(cos(a), 0, sin(a)) * ri * 0.45 + Vector3(0, 0.008, 0), Vector3(0, -a, 0)))
			b.add(cyl(ri * 0.3, ri * 0.34, 0.04, 16), m_paint, T(Vector3(0, 0.02, 0)))
			b.add(sph(ri * 0.14, 12, 6), m_chrome, T(Vector3(0, 0.04, 0)))
		"star":
			b.add(sph(ri * 0.92, 24, 10), m_rim, T(Vector3(0, -0.01, 0), Vector3.ZERO, Vector3(1, 0.2, 1)))
			b.add(prism(poly_star(5, ri * 0.75, ri * 0.33), 0.03), m_paint, T(Vector3(0, 0.02, 0), Vector3(-PI / 2, 0, 0)))
			b.add(sph(ri * 0.15, 12, 6), m_chrome, T(Vector3(0, 0.035, 0)))
		"flower":
			b.add(cyl(ri * 0.92, ri * 0.92, 0.02, 24), m_white, T(Vector3(0, -0.015, 0)))
			for k in 6:
				var a := TAU * k / 6.0
				b.add(sph(ri * 0.3, 14, 6), m_rim, T(Vector3(cos(a), 0, sin(a)) * ri * 0.48, Vector3(0, -a, 0), Vector3(1.25, 0.18, 0.75)))
			b.add(sph(ri * 0.22, 14, 6), L(Color(1.0, 0.85, 0.25), 0.2, 0.0, 1.0), T(Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(1, 0.45, 1)))
		"turbine":
			b.add(cyl(ri * 0.9, ri * 0.9, 0.02, 24), m_dark, T(Vector3(0, -0.02, 0)))
			for k in 7:
				var a := TAU * k / 7.0
				b.add(rbox(Vector3(ri * 0.8, 0.025, 0.09), 0.01, Vector2.ONE, 1), m_rim, T(Vector3(cos(a), 0, sin(a)) * ri * 0.48, Vector3(0.55, -a, 0)))
			b.add(cyl(0.0, ri * 0.3, ri * 0.22, 16), m_paint, T(Vector3(0, 0.03, 0)))
		"leaf":
			b.add(cyl(ri * 0.9, ri * 0.9, 0.02, 24), m_rim, T(Vector3(0, -0.015, 0)))
			var leaf_m := L(Color(0.3, 0.7, 0.3), 0.25, 0.0, 1.0)
			for k in 4:
				var a := TAU * k / 4.0
				b.add(prism(poly_leaf(ri * 0.95, ri * 0.4), 0.025), leaf_m, T(Vector3(cos(a), 0, sin(a)) * ri * 0.45 + Vector3(0, 0.008, 0), Vector3(-PI / 2, -a, 0)))
			b.add(sph(ri * 0.16, 12, 6), m_paint, T(Vector3(0, 0.02, 0)))
		"deepdish":
			b.add(tor(ri * 0.74, ri * 1.05, 28, 8), m_chrome, T(Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(1, 1.4, 1)))
			b.add(cyl(ri * 0.78, ri * 0.78, 0.02, 24), m_rim, T(Vector3(0, -0.045, 0)))
			for k in 8:
				var a := TAU * k / 8.0
				b.add(cyl(0.016, 0.016, 0.03, 6), m_chrome, T(Vector3(cos(a), 0, sin(a)) * ri * 0.5 + Vector3(0, -0.03, 0)))
			b.add(sph(ri * 0.26, 16, 8), m_chrome, T(Vector3(0, -0.02, 0), Vector3.ZERO, Vector3(1, 0.6, 1)))
		"steel":
			b.add(sph(ri * 0.95, 24, 10), m_rim, T(Vector3(0, -0.015, 0), Vector3.ZERO, Vector3(1, 0.15, 1)))
			for k in 6:
				var a := TAU * k / 6.0 + 0.3
				b.add(cyl(ri * 0.11, ri * 0.11, 0.03, 10), m_dark, T(Vector3(cos(a), 0, sin(a)) * ri * 0.62 + Vector3(0, 0.0, 0)))
			for k in 5:
				var a := TAU * k / 5.0
				b.add(cyl(0.017, 0.017, 0.05, 6), m_chrome, T(Vector3(cos(a), 0, sin(a)) * ri * 0.3 + Vector3(0, 0.01, 0)))
			b.add(cyl(ri * 0.16, ri * 0.2, 0.05, 12), L(Color(1.0, 0.8, 0.1), 0.3, 0.0, 0.8), T(Vector3(0, 0.02, 0)))
		_:
			b.add(sph(ri * 0.9, 20, 8), m_rim, T(Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.25, 1)))


func _build_wheels() -> void:
	var meshes := [_wheel_mesh(_wheel_defs[0][1], _wheel_defs[0][2], 1.0), _wheel_mesh(_wheel_defs[1][1], _wheel_defs[1][2], -1.0),
		_wheel_mesh(_wheel_defs[2][1], _wheel_defs[2][2], 1.0), _wheel_mesh(_wheel_defs[3][1], _wheel_defs[3][2], -1.0)]
	var wheels: Array[Node3D] = []
	var steers: Array[Node3D] = []
	for i in 4:
		var pos: Vector3 = _wheel_defs[i][0]
		_wr[i] = _wheel_defs[i][1]
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i]
		if i < 2:
			var st := Node3D.new()
			st.position = pos
			add_child(st)
			st.add_child(mi)
			steers.append(st)
		else:
			mi.position = pos
			add_child(mi)
			var p := Node3D.new()
			p.position = pos + Vector3(0, -_wr[i] + 0.03, 0.12)
			add_child(p)
			rear_wheel_points.append(p)
		wheels.append(mi)
	wheel_fl = wheels[0]
	wheel_fr = wheels[1]
	wheel_rl = wheels[2]
	wheel_rr = wheels[3]
	steer_fl = steers[0]
	steer_fr = steers[1]
	# brake calipers + hub stubs (static, inside the wheels)
	var b := Batch.new()
	for i in 4:
		var pos: Vector3 = _wheel_defs[i][0]
		var r: float = _wheel_defs[i][1]
		var w: float = _wheel_defs[i][2]
		var inner_x := pos.x - signf(pos.x) * (w * 0.5 + 0.01)
		if i >= 2:
			b.add(rbox(Vector3(0.05, r * 0.35, r * 0.55), 0.02), m_trim, T(Vector3(inner_x, pos.y + r * 0.25, pos.z + r * 0.2), Vector3(-0.5, 0, 0)))
	if not b.is_empty():
		_attach(b, self)


# ============================================================ drivers

func _hands() -> Array[Vector3]:
	var hl := _sw_pos + Vector3(-SW_R - 0.01, 0.02, 0.0) - _seat
	var hr := _sw_pos + Vector3(SW_R + 0.01, 0.02, 0.0) - _seat
	return [hl, hr]


## Arm swept from shoulder to hand: full upper arm, pinched elbow, swelling
## forearm, narrow wrist.
func _arm(b: Batch, sh: Vector3, hand: Vector3, r0: float, r1: float, m: Look, out := 0.1, drop := 0.1) -> void:
	var mid := (sh + hand) * 0.5 + Vector3(signf(sh.x) * out, -drop, 0.06)
	var rr := pf([r0, r0 * 0.98, r0 * 0.9, r0 * 0.78, (r0 + r1) * 0.42, r1 * 1.06, r1 * 1.02, r1 * 0.88, r1 * 0.74])
	b.add(tube(bez(sh, mid, hand, 8), rr, 10), m)
	b.add(blob(r0 * 1.1, 14, 8, 1.0, 0.85), m, T(sh))


## Chunky cartoon glove gripping the wheel rim: fat palm on the outside of the
## rim, three separated thick fingers wrapped over the front, thumb on top.
func _glove(b: Batch, h: Vector3, s: float, lk: Look, k := 1.0, cuff: Look = null, sh := Vector3.ZERO) -> void:
	var u := Vector3(s, 0, 0)
	var t := Vector3(0, -sin(SW_TILT), cos(SW_TILT))
	var nr := Vector3(0, cos(SW_TILT), sin(SW_TILT))
	var c0 := h - u * 0.01
	var bas := Basis(u, t, nr)
	b.add(blob(0.062 * k, 14, 8, 1.0, 1.0, 1.0, 1.0, 0.0, -2.0, 0.0), lk, Transform3D(bas * Basis.from_scale(Vector3(0.8, 1.2, 1.0)), c0 + u * 0.042 * k + nr * 0.03 * k))
	var fr := 0.02 * k
	var rho := 0.026 + fr * 0.9
	for j in 3:
		var off := (j - 0.7) * 0.037 * k
		var pts := PackedVector3Array()
		for i in 6:
			var th := lerpf(0.1, 2.55 - j * 0.12, i / 5.0)
			pts.append(c0 + t * off + (u * cos(th) - nr * sin(th)) * rho)
		b.add(tube(pts, pf([fr, fr * 1.08, fr * 1.05, fr, fr * 0.95, fr * 0.9]), 7), lk)
	var tp := PackedVector3Array()
	for i in 5:
		var th := lerpf(0.4, -1.7, i / 4.0)
		tp.append(c0 - t * 0.055 * k + (u * cos(th) - nr * sin(th)) * (rho + 0.006 * k))
	b.add(tube(tp, pf([fr * 1.25, fr * 1.15, fr * 1.05, fr, fr * 0.95]), 7), lk)
	if cuff != null:
		var wd := (sh - h).normalized()
		b.add(tor(0.042 * k, 0.07 * k, 14, 6), cuff, TA(h + u * 0.035 * k + wd * 0.085 * k, wd, Vector3(1, 1.4, 1)))


func _leg(b: Batch, hip: Vector3, foot: Vector3, r: float, m: Look, shoe: Look, shoe_size := Vector3(0.14, 0.1, 0.22)) -> void:
	var mid := (hip + foot) * 0.5 + Vector3(0, 0.14, 0)
	b.add(tube(bez(hip, mid, foot, 6), pf([r * 1.15, r * 1.05, r * 0.9, r * 0.95, r * 1.0, r * 0.9, r * 0.8]), 8), m)
	b.add(shoe_geo(), shoe, T(foot + Vector3(0, shoe_size.y * 0.15, -shoe_size.z * 0.25), Vector3.ZERO, shoe_size))


## Cartoon eye into an eye batch (local to the eye node): glossy white,
## coloured iris, pupil and two catch-lights.
func _eye(eb: Batch, p: Vector3, r: float, iris: Color, ws := Vector3(0.85, 1.1, 0.55), iris_k := 0.62, pupil_k := 0.34) -> void:
	eb.add(sph(r, 16, 10), m_gloss, T(p, Vector3.ZERO, ws))
	var irm := L(iris, 0.1, 0.0, 1.0)
	var fz := r * ws.z
	eb.add(sph(r * iris_k, 14, 8), irm, T(p + Vector3(0, -r * 0.04, -fz * 0.78), Vector3.ZERO, Vector3(ws.x, ws.y, 0.42)))
	eb.add(sph(r * pupil_k, 10, 6), m_black, T(p + Vector3(0, -r * 0.04, -fz * 0.98), Vector3.ZERO, Vector3(ws.x, ws.y, 0.35)))
	eb.add(sph(r * 0.17, 8, 4), m_spark, T(p + Vector3(r * 0.2, r * 0.25, -fz * 1.12)))
	eb.add(sph(r * 0.08, 6, 4), m_spark, T(p + Vector3(-r * 0.18, -r * 0.2, -fz * 1.1)))


func _eyes_node(eb: Batch, pos: Vector3) -> void:
	var mi := _attach(eb, head, pos)
	_eyes.append(mi)


func _smile(b: Batch, c: Vector3, w: float, h: float, r: float, m: Look, curve_z := 0.0) -> void:
	var pts := arc(c, w, h, PI + 0.35, TAU - 0.35, 10)
	for i in pts.size():
		var t := float(i) / (pts.size() - 1) * 2.0 - 1.0
		pts[i].z += curve_z * t * t
	b.add(tube(pts, pf([r]), 6), m)


func _brow(b: Batch, c: Vector3, w: float, ang: float, r: float, m: Look, bend := 0.015) -> void:
	var dir := Vector3(cos(ang), sin(ang), 0) * w * 0.5
	b.add(tube(bez(c - dir, c + Vector3(0, bend, -0.01), c + dir, 6), taper_r(7, r * 0.7, r), 6), m)


func _build_driver(c: Dictionary) -> void:
	driver = Node3D.new()
	driver.position = _seat
	body_root.add_child(driver)
	head = Node3D.new()
	match _d["species"]:
		"robot":
			_drv_robot(c)
		"slim":
			_drv_slim(c)
		"spark":
			_drv_spark(c)
		"bird":
			_drv_bird(c)
		"brute":
			_drv_brute(c)
		"sprout":
			_drv_sprout(c)
		"mech":
			_drv_mech(c)
		_:
			_drv_fluff(c)


## How each racer carries itself through a corner (see animate()); every one
## has its own signature turn that reads from the chase camera.
##  roll / yaw: torso lean / twist into the turn; pitch: base forward hunch (+ is forward);
##  pitch_sf: extra hunch with speed; chin: head pushed forward with speed;
##  head_yaw / head_roll: head turn and tilt into the turn; level: head
##  counter-rolls so it stays level; sway: springy lagging lean; bob: bird bob;
##  rate: how quickly the body follows the wheels (low = lazy, high = snappy);
##  shift: torso slides sideways into (+) or away from (-) the turn;
##  lead: head reaches sideways into the turn ahead of the body.
static func lean_style(species: String) -> Dictionary:
	match species:
		"robot":   # Sorrel: body stiff and upright, the head cocks hard into the turn
			return {"roll": 0.03, "rate": 9.0, "head_yaw": 0.26, "head_roll": 0.5, "imb_head": Vector3(0.04, 0.0, -0.13), "imb_body": Vector3(0, 0, 0.03)}
		"fluff":   # Marlo: the whole round body leans and carves in, slow and squashy, head stays level
			return {"roll": 0.34, "rate": 3.5, "shift": 0.045, "head_yaw": 0.18, "level": true, "imb_head": Vector3(0.0, 0.08, 0.05), "imb_body": Vector3(0, 0, -0.05)}
		"slim":    # Pella: leads with the chin, head reaching forward and into the corner
			return {"roll": 0.06, "pitch": 0.1, "pitch_sf": 0.08, "chin": 0.07, "lead": 0.075, "head_yaw": 0.45, "head_roll": 0.06, "head_pitch": 0.12, "imb_head": Vector3(-0.06, 0.0, -0.09), "imb_body": Vector3(0, 0.07, 0.05)}
		"spark":   # Juke: snaps the inside shoulder down and twists with the wheel
			return {"roll": 0.25, "yaw": 0.22, "rate": 8.0, "pitch": 0.08, "pitch_sf": 0.1, "head_yaw": 0.25, "head_roll": -0.1, "imb_head": Vector3(0.06, 0.0, 0.1), "imb_body": Vector3(0, -0.05, 0)}
		"bird":    # Vela: body still, head snaps to look into the corner and bobs
			return {"roll": 0.05, "rate": 6.0, "lead": 0.03, "head_yaw": 0.65, "head_roll": 0.2, "bob": 1.0, "imb_head": Vector3(0.0, -0.1, 0.16), "imb_body": Vector3(0, 0, 0)}
		"brute":   # Brick: hunched over the wheel, heaves it round with the shoulders, braced against the turn
			return {"roll": 0.1, "yaw": 0.2, "rate": 3.0, "shift": -0.03, "pitch": 0.2, "pitch_sf": 0.06, "chin": 0.03, "head_yaw": 0.15, "imb_head": Vector3(0.05, 0.0, 0.0), "imb_body": Vector3(0, 0.04, -0.08)}
		"sprout":  # Riva: lazy springy sway that overshoots, head drifts the other way
			return {"roll": 0.06, "sway": 0.32, "rate": 2.5, "pitch": -0.06, "head_yaw": 0.2, "head_roll": -0.16, "imb_head": Vector3(0.0, 0.0, -0.11), "imb_body": Vector3(0, 0, 0.06)}
		"mech":    # Cedar: laid back, steers by turning his whole torso, head level
			return {"roll": 0.04, "yaw": 0.3, "rate": 4.0, "pitch": -0.12, "head_yaw": 0.1, "level": true, "imb_head": Vector3(0.0, 0.06, -0.06), "imb_body": Vector3(0, 0.06, 0.08)}
	return {"roll": 0.1, "head_yaw": 0.3}


# ------------------------------------------------------------ fallback "robot" driver: wind-up tinker-bot (compact, big TV head)

func _drv_robot(c: Dictionary) -> void:
	var body_col: Color = c["body"]
	var shell := plastic(body_col, 0.32)
	var shell2 := plastic(body_col.darkened(0.22), 0.4)
	var navy := plastic(Color("2b2d42"), 0.45)
	var rubber := L(Color(0.17, 0.18, 0.24), 0.82, 0.0, 0.0, 0.15)
	var glass := L(Color(0.05, 0.08, 0.12), 0.06, 0.0, 1.0)
	var glow := LE(Color(0.35, 1.0, 0.95), 2.6)
	var gold := metal(Color(1.0, 0.78, 0.3), 0.18)
	var b := Batch.new()
	var hands := _hands()
	b.add(rbox(Vector3(0.34, 0.14, 0.3), 0.06), m_metal, T(Vector3(0, 0.07, 0.02)))
	for s: float in [-1.0, 1.0]:
		_leg(b, Vector3(s * 0.1, 0.05, -0.06), Vector3(s * 0.13, -0.1, -0.62), 0.035, m_chrome, navy, Vector3(0.15, 0.11, 0.24))
	# compact barrel torso, wider at the chest, flattened where it sits
	b.add(blob(0.22, 20, 10, 1.0, 0.95, 0.85, 1.0, -0.25, -0.75), shell, T(Vector3(0, 0.3, 0.02), Vector3.ZERO, Vector3(1.05, 1.0, 0.85)))
	b.add(rbox(Vector3(0.24, 0.15, 0.04), 0.04), glass, T(Vector3(0, 0.33, -0.165)))
	var leds := [Color(1.0, 0.3, 0.3), Color(1.0, 0.85, 0.2), Color(0.3, 1.0, 0.5)]
	for k in 3:
		b.add(sph(0.02, 8, 4), LE(leds[k], 2.5), T(Vector3(-0.065 + k * 0.065, 0.35, -0.185)))
	b.add(rbox(Vector3(0.15, 0.024, 0.01), 0.008), glow, T(Vector3(0, 0.3, -0.185)))
	# battery pack on the back in the kart colour, chrome contacts
	b.add(rbox(Vector3(0.3, 0.28, 0.12), 0.05), m_paint, T(Vector3(0, 0.34, 0.2)))
	for k in 2:
		b.add(cyl(0.03, 0.03, 0.05, 10), m_chrome, T(Vector3(-0.07 + k * 0.14, 0.5, 0.2)))
	# neck
	b.add(cyl(0.06, 0.075, 0.16, 12), m_chrome, T(Vector3(0, 0.6, 0.0)))
	for k in 2:
		b.add(tor(0.065, 0.09, 14, 5), navy, T(Vector3(0, 0.57 + k * 0.05, 0.0)))
	# thin chrome arms with navy accordion joints and chunky rubber mitts
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.25, 0.44, 0.0)
		_arm(b, sh, hands[i], 0.035, 0.03, m_chrome, 0.12, 0.1)
		b.add(blob(0.075, 14, 8, 1.0, 0.9), shell, T(sh, Vector3.ZERO, Vector3(1.1, 1.0, 1.0)))
		var mid := (sh + hands[i]) * 0.5 + Vector3(s * 0.12, -0.1, 0.06)
		var ap := bez(sh, mid, hands[i], 8)
		for k in 3:
			b.add(tor(0.03, 0.058, 12, 5), navy, TA(ap[3 + k], ap[4 + k] - ap[2 + k]))
		_glove(b, hands[i], s, rubber, 1.05, navy, sh)
	_attach(b, driver)
	# head: big pillowy TV box with a face screen
	head.position = Vector3(0, 0.9, 0.0)
	driver.add_child(head)
	var h := Batch.new()
	h.add(rbox(Vector3(0.68, 0.5, 0.5), 0.17), shell)
	h.add(rbox(Vector3(0.56, 0.4, 0.03), 0.09), navy, T(Vector3(0, -0.01, -0.238)))
	h.add(rbox(Vector3(0.5, 0.34, 0.04), 0.08), glass, T(Vector3(0, -0.01, -0.245)))
	# back plate with vent slots: what the chase camera sees
	h.add(rbox(Vector3(0.5, 0.36, 0.06), 0.08), shell2, T(Vector3(0, 0.0, 0.245)))
	for k in 3:
		h.add(rbox(Vector3(0.3, 0.025, 0.02), 0.01, Vector2.ONE, 1), navy, T(Vector3(0, -0.08 + k * 0.06, 0.28)))
	for s: float in [-1.0, 1.0]:
		h.add(cyl(0.09, 0.09, 0.07, 18), m_chrome, T(Vector3(s * 0.35, 0.0, 0.0), Vector3(0, 0, PI / 2)))
		h.add(cyl(0.055, 0.06, 0.08, 16), m_paint, T(Vector3(s * 0.38, 0.0, 0.0), Vector3(0, 0, PI / 2)))
		h.add(rbox(Vector3(0.07, 0.03, 0.01), 0.012), LE(Color(1.0, 0.5, 0.7), 2.0), T(Vector3(s * 0.17, -0.09, -0.268)))
		for k in 2:
			h.add(sph(0.016, 8, 4), m_chrome, T(Vector3(s * 0.25, 0.25, -0.12 + k * 0.24)))
	_smile(h, Vector3(0, -0.07, -0.27), 0.075, 0.04, 0.012, glow)
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		eb.add(sph(0.06, 14, 8), glow, T(Vector3(s * 0.11, 0, 0), Vector3.ZERO, Vector3(0.85, 1.25, 0.25)))
		eb.add(sph(0.018, 8, 4), m_spark, T(Vector3(s * 0.11 + 0.02, 0.03, -0.02)))
	_eyes_node(eb, Vector3(0, 0.03, -0.268))
	# tall springy antenna with a glowing bulb
	var a := Batch.new()
	a.add(cyl(0.05, 0.065, 0.05, 14), m_chrome)
	a.add(tube(helix(Vector3(0, 0.02, 0), Vector3(0, 0.22, 0), 0.028, 5.0, 36), pf([0.01]), 5, false), navy)
	a.add(cyl(0.009, 0.009, 0.2, 6), m_chrome, T(Vector3(0, 0.3, 0)))
	a.add(sph(0.06, 14, 8), LE(Color(1.0, 0.7, 0.2), 2.4), T(Vector3(0, 0.43, 0)))
	_wobbler(a, head, Vector3(0.1, 0.25, 0.04), Vector3(0, 0, -0.12), Vector3(0.5, 0, 0.6), 0.08, 3.0)
	# big wind-up key on the back of the head
	var k2 := Batch.new()
	k2.add(cyl(0.024, 0.024, 0.16, 8), m_chrome, T(Vector3(0, 0, 0.08), Vector3(PI / 2, 0, 0)))
	for s: float in [-1.0, 1.0]:
		k2.add(blob(0.12, 16, 8), gold, T(Vector3(s * 0.12, 0, 0.18), Vector3.ZERO, Vector3(1.0, 0.8, 0.22)))
	k2.add(sph(0.045, 10, 6), gold, T(Vector3(0, 0, 0.18)))
	var key := _wobbler(k2, head, Vector3(0, -0.02, 0.27), Vector3.ZERO, Vector3.ZERO, 0.0, 1.0)
	_wob[_wob.size() - 1]["spin"] = 2.0
	key.name = "WindKey"


# ------------------------------------------------------------ fallback "fluff" driver: lop-eared puffball (round, whole-body lean)

func _drv_fluff(c: Dictionary) -> void:
	var body_col: Color = c["body"]
	var fur := fur_look(body_col, 0.86, 0.45)
	var fur2 := fur_look(body_col.darkened(0.18), 0.88, 0.4)
	var cream := skin(Color("fff3d6"), 0.85, 0.35)
	var pink := skin(Color("ffb3a6"), 0.8, 0.25)
	var scarf := fabric(Color(0.9, 0.24, 0.32), 0.8, 0.3)
	var b := Batch.new()
	var hands := _hands()
	# pear body pressed flat on the seat
	b.add(blob(0.38, 20, 10, 0.92, 0.85, 0.85, 1.0, 0.3, -0.72), fur, T(Vector3(0, 0.3, 0.04), Vector3.ZERO, Vector3(1.1, 1.0, 1.0)))
	b.add(blob(0.27, 18, 10, 1.0, 1.0, 1.0, 1.0, 0.15), cream, T(Vector3(0, 0.24, -0.18), Vector3.ZERO, Vector3(1.0, 1.05, 0.5)))
	# knitted scarf
	b.add(tor(0.19, 0.31, 24, 8), scarf, T(Vector3(0, 0.6, 0.02), Vector3(0.1, 0, 0), Vector3(1.05, 0.85, 1.0)))
	b.add(blob(0.075, 12, 8), scarf, T(Vector3(0.16, 0.58, 0.24), Vector3.ZERO, Vector3(1.0, 0.8, 0.8)))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.33, 0.42, -0.02)
		_arm(b, sh, hands[i], 0.09, 0.075, fur, 0.08, 0.08)
		_glove(b, hands[i], s, cream, 1.3)
	_attach(b, driver)
	# scarf tails flapping behind (lag the kart)
	var st := Batch.new()
	for k in 2:
		var o := Vector3(k * 0.05, -k * 0.03, 0)
		var pts := bez3(o, Vector3(0.05, -0.04, 0.16) + o, Vector3(-0.02, -0.06, 0.3) + o, Vector3(0.06, -0.12 - k * 0.05, 0.44 - k * 0.08) + o, 8)
		st.add(tube(pts, taper_r(9, 0.05, 0.04), 8), scarf, T(Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.55, 1.0)))
	_wobbler(st, driver, Vector3(0.16, 0.58, 0.28), Vector3.ZERO, Vector3(0.6, 0, 0.7), 0.12, 3.4)
	# fluffy tail
	var tb := Batch.new()
	var tail_pts := bez3(Vector3(0, 0, 0), Vector3(0, 0.05, 0.3), Vector3(0, 0.45, 0.35), Vector3(0, 0.62, 0.18), 4)
	for i in tail_pts.size():
		var r := 0.1 + sin(float(i) / 4.0 * PI) * 0.07
		tb.add(blob(r, 14, 8, 1.1, 0.9), cream if i == tail_pts.size() - 1 else fur, T(tail_pts[i]))
	_wobbler(tb, driver, Vector3(0, 0.15, 0.32), Vector3.ZERO, Vector3(0.3, 0, 0.5), 0.12, 2.2)
	# round head with full cheeks
	head.position = Vector3(0, 0.86, -0.02)
	driver.add_child(head)
	var h := Batch.new()
	h.add(blob(0.36, 22, 12, 0.95, 0.9, 0.92, 1.0, 0.12, -2.0, 0.3), fur, T(Vector3.ZERO, Vector3.ZERO, Vector3(1.12, 0.95, 1.0)))
	h.add(blob(0.17, 16, 10, 1.0, 1.0, 1.0, 1.0, 0.0, -2.0, 0.4), cream, T(Vector3(0, -0.12, -0.25), Vector3.ZERO, Vector3(1.4, 0.85, 0.75)))
	for s: float in [-1.0, 1.0]:
		h.add(blade(0.1), cream, T(Vector3(s * 0.36, -0.1, -0.08), Vector3(0.2, 0, -s * 1.9), Vector3(0.09, 0.15, 0.05)))
		h.add(blade(0.1), cream, T(Vector3(s * 0.35, -0.17, -0.06), Vector3(0.1, 0, -s * 2.35), Vector3(0.08, 0.12, 0.05)))
		h.add(sph(0.06, 10, 6), skin(Color(1.0, 0.55, 0.5), 0.7, 0.2), T(Vector3(s * 0.25, -0.1, -0.28), Vector3.ZERO, Vector3(1.2, 0.6, 0.4)))
	# soft button nose, mouth, buck teeth
	h.add(blob(0.055, 14, 8, 1.0, 0.8, 1.0, 1.0, -0.2), L(Color(0.36, 0.18, 0.13), 0.35, 0.0, 0.6), T(Vector3(0, -0.05, -0.385), Vector3.ZERO, Vector3(1.35, 0.9, 0.9)))
	for s: float in [-1.0, 1.0]:
		h.add(tube(arc(Vector3(s * 0.04, -0.12, -0.375), 0.04, 0.03, PI + 0.3, TAU - 0.2, 6), pf([0.009]), 5), m_mouth)
		h.add(rbox(Vector3(0.04, 0.055, 0.02), 0.012), m_white, T(Vector3(s * 0.022, -0.175, -0.365)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		_eye(eb, Vector3(s * 0.14, 0, 0), 0.072, Color(0.42, 0.24, 0.1), Vector3(0.88, 1.12, 0.55), 0.72, 0.42)
	_eyes_node(eb, Vector3(0, 0.03, -0.295))
	var br := Batch.new()
	for s: float in [-1.0, 1.0]:
		_brow(br, Vector3(s * 0.14, 0.15, -0.31), 0.1, -s * 0.18, 0.014, fur2)
	_attach(br, head)
	# the big shape: wide floppy lop ears (the left one perks up a little)
	for s: float in [-1.0, 1.0]:
		var e := Batch.new()
		e.add(blob(0.15, 16, 8), fur, T(Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1.1, 0.75, 0.9)))
		e.add(blob(0.17, 16, 10, 1.0, 1.0, 1.0, 1.0, -0.35), fur, T(Vector3(0, 0.3, 0), Vector3.ZERO, Vector3(1.2, 1.95, 0.36)))
		e.add(blob(0.13, 16, 8, 1.0, 1.0, 1.0, 1.0, -0.35), pink, T(Vector3(0, 0.33, -0.035), Vector3.ZERO, Vector3(1.0, 1.7, 0.2)))
		e.add(blob(0.12, 14, 8), fur2, T(Vector3(0, 0.58, 0.005), Vector3.ZERO, Vector3(1.4, 0.7, 0.5)))
		var droop := 2.55 if s > 0.0 else 2.1
		_wobbler(e, head, Vector3(s * 0.3, 0.18, 0.05), Vector3(0.22, 0, -s * droop), Vector3(0.4, 0, 0.5), 0.07, 1.8)
	# three fur locks on top
	var fl := Batch.new()
	for k in 3:
		var a := (k - 1) * 0.5
		fl.add(blade(-0.25), fur, T(Vector3((k - 1) * 0.05, -0.02, 0), Vector3(-0.35, 0, -a), Vector3(0.1, 0.2 - absf(k - 1) * 0.05, 0.07)))
	_wobbler(fl, head, Vector3(0, 0.3, -0.06), Vector3.ZERO, Vector3(0.3, 0, 0.3), 0.05, 2.0)


# ------------------------------------------------------------ fallback "slim" driver: long-limbed comet runner (tall bun + crescent pin)

func _drv_slim(c: Dictionary) -> void:
	var sk := skin(c["body"], 0.62, 0.35)
	var hair := L(Color("3d2c8d"), 0.45, 0.0, 0.3, 0.25)
	var jacket := fabric(Color(0.97, 0.96, 1.0), 0.74)
	var pants := fabric(Color("3d2c8d").lightened(0.1), 0.8)
	var band := fabric(c["kart"], 0.72)
	var gold := metal(Color(1.0, 0.8, 0.32), 0.15)
	var b := Batch.new()
	var hands := _hands()
	for s: float in [-1.0, 1.0]:
		_leg(b, Vector3(s * 0.1, 0.06, -0.05), Vector3(s * 0.12, -0.1, -0.68), 0.045, pants, m_white, Vector3(0.12, 0.11, 0.24))
	# slim racing jacket: narrow waist, square shoulders, tall collar
	b.add(lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.17, 0.02), Vector2(0.14, 0.18), Vector2(0.2, 0.4), Vector2(0.19, 0.5), Vector2(0.1, 0.56), Vector2(0.0, 0.57)]), 20), jacket, T(Vector3(0, 0.0, 0.02), Vector3.ZERO, Vector3(1.0, 1.0, 0.8)))
	b.add(lathe(PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.1, 0.02), Vector2(0.11, 0.1), Vector2(0.095, 0.12)]), 16), band, T(Vector3(0, 0.52, 0.02)))
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.035, 0.5, 0.02), 0.01), band, T(Vector3(s * 0.07, 0.3, -0.153), Vector3(0.12, 0, s * -0.08)))
	b.add(tube(PackedVector3Array([Vector3(0, 0.58, 0.02), Vector3(0, 0.72, 0.0), Vector3(0, 0.86, 0.0)]), pf([0.055, 0.047, 0.045]), 10), sk)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.2, 0.47, 0.0)
		_arm(b, sh, hands[i], 0.05, 0.036, jacket, 0.16, 0.16)
		_glove(b, hands[i], s, band, 0.82)
	_attach(b, driver)
	# small oval head on a long neck
	head.position = Vector3(0, 1.04, 0.02)
	driver.add_child(head)
	var h := Batch.new()
	h.add(lathe(PackedVector2Array([Vector2(0.0, -0.24), Vector2(0.11, -0.22), Vector2(0.2, -0.12), Vector2(0.23, 0.0), Vector2(0.23, 0.1), Vector2(0.17, 0.22), Vector2(0.08, 0.28), Vector2(0.0, 0.29)]), 22), sk)
	h.add(blob(0.245, 22, 12, 1.0, 0.8, 0.9, 1.08), hair, T(Vector3(0, 0.07, 0.05), Vector3(-0.35, 0, 0), Vector3(1.03, 0.95, 1.0)))
	# side-swept fringe
	h.add(blob(0.13, 16, 10), hair, T(Vector3(0.05, 0.19, -0.15), Vector3(0.3, -0.2, -0.35), Vector3(1.45, 0.5, 0.75)))
	h.add(blob(0.1, 14, 8), hair, T(Vector3(-0.12, 0.17, -0.13), Vector3(0.3, 0.3, 0.5), Vector3(1.2, 0.5, 0.75)))
	# tall swept-back bun: her big shape from behind
	h.add(blob(0.13, 18, 12, 1.7, 0.85, 1.0, 1.0, 0.45), hair, T(Vector3(0, 0.32, 0.12), Vector3(0.5, 0, 0)))
	h.add(tor(0.07, 0.1, 16, 6), band, T(Vector3(0, 0.27, 0.1), Vector3(0.5, 0, 0)))
	# crescent-moon hairpin, crisp points
	h.add(prism(poly_crescent(0.1), 0.03), gold, T(Vector3(0.1, 0.42, 0.2), Vector3(0, -1.1, 0.5)))
	# face: almond eyes with lashes, soft nose, smirk, blush
	h.add(blob(0.03, 10, 6, 1.0, 0.8), sk, T(Vector3(0, -0.04, -0.225), Vector3.ZERO, Vector3(0.9, 1.0, 1.1)))
	_smile(h, Vector3(0.015, -0.125, -0.205), 0.045, 0.02, 0.01, m_mouth, 0.02)
	for s: float in [-1.0, 1.0]:
		h.add(sph(0.04, 10, 6), skin(Color(1.0, 0.55, 0.75), 0.7, 0.2), T(Vector3(s * 0.14, -0.08, -0.17), Vector3.ZERO, Vector3(1.2, 0.5, 0.4)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		_eye(eb, Vector3(s * 0.085, 0, 0), 0.065, Color(0.45, 0.25, 0.75), Vector3(0.85, 1.0, 0.5))
		eb.add(tube(arc(Vector3(s * 0.085, -0.005, -0.035), 0.06, 0.065, 0.25, PI - 0.25, 8), pf([0.011]), 5), m_black)
		eb.add(tube(PackedVector3Array([Vector3(s * 0.14, 0.03, -0.03), Vector3(s * 0.18, 0.065, -0.02)]), pf([0.009, 0.004]), 5), m_black)
	_eyes_node(eb, Vector3(0, 0.0, -0.19))
	var br := Batch.new()
	for s: float in [-1.0, 1.0]:
		_brow(br, Vector3(s * 0.09, 0.09, -0.2), 0.08, -s * 0.15, 0.008, hair)
	_attach(br, head)
	# long ponytail streaming from the bun
	var pt := Batch.new()
	var pp := bez3(Vector3(0, 0, 0), Vector3(0, 0.05, 0.2), Vector3(0, -0.2, 0.34), Vector3(0, -0.48, 0.44), 10)
	var rr := PackedFloat32Array()
	for i in pp.size():
		var f := float(i) / (pp.size() - 1)
		rr.append(0.07 * (1.0 - f) + 0.012 + sin(f * PI) * 0.025)
	pt.add(tube(pp, rr, 10), hair, T(Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.0, 1.0)))
	pt.add(tor(0.035, 0.06, 14, 5), band, TA(Vector3(0, 0.03, 0.08), Vector3(0, 0.3, 1)))
	_wobbler(pt, head, Vector3(0, 0.3, 0.2), Vector3.ZERO, Vector3(0.45, 0, 0.6), 0.1, 2.0)


# ------------------------------------------------------------ fallback "spark" driver: sunburst sprite (seven big spikes)

func _drv_spark(c: Dictionary) -> void:
	var sk := skin(c["body"], 0.62, 0.4)
	var orange := skin(Color(1.0, 0.55, 0.15), 0.55, 0.3)
	var suit := fabric(Color(0.97, 0.97, 0.98), 0.72)
	var blue := fabric(c["kart"], 0.7)
	var b := Batch.new()
	var hands := _hands()
	b.add(blob(0.24, 20, 10, 1.0, 0.9, 0.85, 1.0, -0.2, -0.8), suit, T(Vector3(0, 0.3, 0.02), Vector3.ZERO, Vector3(1.05, 0.95, 0.85)))
	b.add(prism(poly_bolt(0.24), 0.02), blue, T(Vector3(0.02, 0.32, -0.19), Vector3(0, 0, PI / 2)))
	b.add(tor(0.2, 0.25, 22, 6), blue, T(Vector3(0, 0.12, 0.02), Vector3.ZERO, Vector3(1.05, 1.0, 0.85)))
	b.add(tor(0.075, 0.12, 16, 6), blue, T(Vector3(0, 0.52, 0.02)))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.26, 0.42, 0.0)
		_arm(b, sh, hands[i], 0.065, 0.05, suit, 0.1, 0.1)
		_glove(b, hands[i], s, blue, 1.12, suit, sh)
	_attach(b, driver)
	head.position = Vector3(0, 0.84, 0.0)
	driver.add_child(head)
	var h := Batch.new()
	h.add(blob(0.3, 24, 14, 1.0, 0.92, 0.95, 1.0, 0.05, -2.0, 0.28), sk)
	# seven big sun spikes flaring round the back of the head: wide base, real tip
	var lens := [0.28, 0.36, 0.32, 0.42, 0.32, 0.36, 0.28]
	for k in 7:
		var a := lerpf(-1.65, 1.65, k / 6.0)
		var dd := Vector3(sin(a), cos(a) * 0.92, 0.16).normalized()
		var ln: float = lens[k]
		h.add(cyl(0.0, 0.11, ln, 12), sk, TA(dd * (0.2 + ln * 0.5), dd))
		h.add(cyl(0.0, 0.042, ln * 0.3, 10), orange, TA(dd * (0.2 + ln * 0.87), dd))
	h.add(tor(0.29, 0.33, 28, 6), blue, T(Vector3(0, 0.1, 0.0), Vector3(-0.12, 0, 0), Vector3(1.0, 0.55, 1.0)))
	# determined brows, toothy grin, soft nose, cheek plaster
	for s: float in [-1.0, 1.0]:
		_brow(h, Vector3(s * 0.1, 0.07, -0.282), 0.12, -s * 0.38, 0.024, skin(Color(0.78, 0.42, 0.06), 0.6), 0.0)
	h.add(blob(0.045, 10, 8), sk, T(Vector3(0, -0.04, -0.3), Vector3.ZERO, Vector3(1.2, 0.9, 0.9)))
	h.add(rbox(Vector3(0.22, 0.1, 0.05), 0.045), m_mouth, T(Vector3(0, -0.14, -0.27), Vector3(0.25, 0, 0)))
	h.add(rbox(Vector3(0.18, 0.04, 0.03), 0.012), m_white, T(Vector3(0, -0.115, -0.292), Vector3(0.25, 0, 0)))
	h.add(sph(0.04, 10, 6), skin(Color(1.0, 0.45, 0.5), 0.6), T(Vector3(0, -0.165, -0.282), Vector3.ZERO, Vector3(1.3, 0.5, 0.5)))
	h.add(rbox(Vector3(0.1, 0.035, 0.012), 0.012), fabric(Color(0.95, 0.82, 0.65), 0.7), T(Vector3(0.19, -0.05, -0.245), Vector3(0, -0.6, 0.4)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		_eye(eb, Vector3(s * 0.1, 0, 0), 0.075, Color(0.1, 0.45, 1.0), Vector3(0.8, 1.05, 0.5))
	_eyes_node(eb, Vector3(0, 0.0, -0.272))


# ------------------------------------------------------------ fallback "bird" driver: songbird (tiny body, huge head, plume fan)

func _drv_bird(c: Dictionary) -> void:
	var feathers := skin(c["body"], 0.8, 0.45)
	var hot := skin(_d["second"], 0.78, 0.4)
	var belly := skin(Color(1.0, 0.94, 0.96), 0.8, 0.35)
	var beak := plastic(Color(1.0, 0.72, 0.18), 0.35)
	var b := Batch.new()
	var hands := _hands()
	b.add(blob(0.21, 18, 10, 0.95, 0.9, 0.85, 1.05, 0.3, -0.7), feathers, T(Vector3(0, 0.22, 0.03)))
	b.add(blob(0.15, 14, 8), belly, T(Vector3(0, 0.2, -0.1), Vector3.ZERO, Vector3(1.0, 1.1, 0.55)))
	for s: float in [-1.0, 1.0]:
		_leg(b, Vector3(s * 0.08, 0.04, -0.06), Vector3(s * 0.12, -0.1, -0.6), 0.024, beak, beak, Vector3(0.13, 0.06, 0.18))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.19, 0.3, 0.02)
		_arm(b, sh, hands[i], 0.055, 0.035, feathers, 0.1, 0.12)
		_glove(b, hands[i], s, hot, 0.8)
	b.add(tor(0.1, 0.16, 18, 6), m_white, T(Vector3(0, 0.42, 0.02)))
	_attach(b, driver)
	# tail fan rising behind the seat
	var tf := Batch.new()
	for k in 5:
		var a := (k - 2) * 0.36
		tf.add(blade(0.15), hot if k % 2 == 0 else feathers, T(Vector3.ZERO, Vector3(0.75, 0, -a), Vector3(0.12, 0.42 - absf(k - 2) * 0.05, 0.05)))
	_wobbler(tf, driver, Vector3(0, 0.22, 0.22), Vector3.ZERO, Vector3(0.35, 0, 0.4), 0.06, 3.2)
	# huge round head
	head.position = Vector3(0, 0.72, -0.02)
	driver.add_child(head)
	var h := Batch.new()
	h.add(blob(0.33, 24, 14, 1.0, 0.92, 0.95, 1.0, 0.1, -2.0, 0.3), feathers)
	h.add(blob(0.22, 18, 10, 1.0, 1.0, 1.0, 1.0, 0.0, -2.0, 0.3), belly, T(Vector3(0, -0.1, -0.17), Vector3.ZERO, Vector3(1.25, 0.85, 0.72)))
	# short beak, slightly open
	h.add(cyl(0.0, 0.085, 0.17, 14), beak, T(Vector3(0, -0.04, -0.37), Vector3(-PI / 2 + 0.25, 0, 0), Vector3(1.15, 1.0, 0.72)))
	h.add(cyl(0.0, 0.06, 0.1, 12), plastic(Color(0.95, 0.55, 0.12), 0.4), T(Vector3(0, -0.1, -0.34), Vector3(-PI / 2 - 0.25, 0, 0), Vector3(1.1, 1.0, 0.6)))
	for s: float in [-1.0, 1.0]:
		h.add(sph(0.055, 10, 6), skin(Color(1.0, 0.35, 0.5), 0.7, 0.2), T(Vector3(s * 0.2, -0.1, -0.24), Vector3.ZERO, Vector3(1.2, 0.55, 0.4)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		_eye(eb, Vector3(s * 0.12, 0, 0), 0.095, Color(0.2, 0.55, 0.95), Vector3(0.85, 1.1, 0.5), 0.66, 0.38)
		for k in 3:
			var a := 0.75 + k * 0.32
			var p0 := Vector3(s * (0.12 + cos(a) * 0.083), sin(a) * 0.1, -0.03)
			eb.add(tube(PackedVector3Array([p0, p0 + Vector3(s * cos(a) * 0.05, sin(a) * 0.05 + 0.01, 0.01)]), pf([0.009, 0.004]), 5), m_black)
	_eyes_node(eb, Vector3(0, 0.04, -0.255))
	# three swept-back crest plumes: a tall fan from behind, crisp tips
	var pl := Batch.new()
	for k in 5:
		var a := (k - 2) * 0.3
		var ln := 0.4 - absf(k - 2) * 0.06
		pl.add(blade(0.35), hot if k % 2 == 0 else feathers, T(Vector3((k - 2) * 0.03, 0, 0.02 + absf(k - 2) * 0.02), Vector3(0.9 + absf(k - 2) * 0.12, 0, -a), Vector3(0.075, ln, 0.04)))
	_wobbler(pl, head, Vector3(0, 0.26, 0.02), Vector3(0, 0, 0.06), Vector3(0.45, 0, 0.55), 0.08, 3.5)


# ------------------------------------------------------------ fallback "brute" driver: ram-horned bruiser (broad, hunched)

func _drv_brute(c: Dictionary) -> void:
	var body_col: Color = c["body"]
	var sk := skin(body_col, 0.72, 0.4)
	var sk_l := skin(body_col.lightened(0.32), 0.74, 0.35)
	var shag := fur_look(body_col.darkened(0.5), 0.9, 0.35)
	var ivory := plastic(Color(1.0, 0.95, 0.82), 0.38)
	var ruff := skin(Color("f1faee"), 0.9, 0.5)
	var leather := L(Color(0.24, 0.15, 0.12), 0.6, 0.0, 0.2, 0.1)
	var b := Batch.new()
	var hands := _hands()
	# barrel chest, much wider at the shoulders
	b.add(blob(0.36, 24, 12, 0.9, 0.85, 0.9, 1.05, -0.35, -0.75), sk, T(Vector3(0, 0.34, 0.06), Vector3.ZERO, Vector3(1.22, 1.0, 0.85)))
	b.add(blob(0.26, 18, 10), sk_l, T(Vector3(0, 0.28, -0.14), Vector3.ZERO, Vector3(1.1, 1.0, 0.5)))
	b.add(blob(0.22, 18, 10), sk, T(Vector3(0, 0.6, 0.14), Vector3.ZERO, Vector3(1.75, 0.75, 1.1)))
	for s: float in [-1.0, 1.0]:
		b.add(blob(0.2, 18, 10, 1.0, 0.85), sk, T(Vector3(s * 0.43, 0.56, 0.02), Vector3(0, 0, -s * 0.3), Vector3(1.15, 0.95, 1.05)))
	# shaggy ruff collar
	for k in 9:
		var a := lerpf(-2.4, 2.4, k / 8.0)
		var p := Vector3(sin(a) * 0.27, 0.68 - absf(sin(a)) * 0.05, cos(a) * 0.18 + 0.04)
		b.add(blob(0.1, 12, 8, 1.0, 0.8), ruff, T(p, Vector3(0, a, -sin(a) * 0.4), Vector3(1.1, 0.75, 1.0)))
	# harness strap with a chrome buckle
	b.add(rbox(Vector3(0.09, 0.78, 0.03), 0.02), leather, T(Vector3(0.0, 0.4, -0.2), Vector3(-0.2, 0, 0.62)))
	b.add(rbox(Vector3(0.09, 0.07, 0.02), 0.015), m_chrome, T(Vector3(0.0, 0.4, -0.225), Vector3(-0.2, 0, 0.62)))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.46, 0.5, 0.02)
		_arm(b, sh, hands[i], 0.13, 0.11, sk, 0.12, 0.18)
		_glove(b, hands[i], s, sk, 1.7, leather, sh)
	_attach(b, driver)
	# head sunk low and forward between the shoulders
	head.position = Vector3(0, 0.76, -0.16)
	driver.add_child(head)
	var h := Batch.new()
	h.add(blob(0.27, 22, 12, 0.82, 1.0, 0.9, 1.0, 0.3, -2.0, 0.35), sk, T(Vector3.ZERO, Vector3.ZERO, Vector3(1.15, 0.95, 1.0)))
	h.add(blob(0.12, 16, 8, 1.0, 1.0, 1.0, 1.0, -0.1), sk_l, T(Vector3(0, -0.05, -0.24), Vector3.ZERO, Vector3(1.45, 0.8, 0.8)))
	for s: float in [-1.0, 1.0]:
		h.add(sph(0.022, 8, 4), m_mouth, T(Vector3(s * 0.05, -0.05, -0.335)))
		h.add(cyl(0.0, 0.035, 0.11, 10), ivory, TA(Vector3(s * 0.12, -0.12, -0.25), Vector3(s * 0.15, 1, -0.15)))
	h.add(rbox(Vector3(0.3, 0.03, 0.05), 0.014), m_mouth, T(Vector3(0, -0.15, -0.245)))
	# heavy shaggy brow and a few locks on top
	for s: float in [-1.0, 1.0]:
		h.add(blob(0.075, 14, 8), shag, T(Vector3(s * 0.09, 0.075, -0.235), Vector3(0.3, 0, s * -0.35), Vector3(1.5, 0.6, 0.8)))
	for k in 3:
		h.add(blade(-0.3), shag, T(Vector3((k - 1) * 0.08, 0.17, -0.06 + absf(k - 1) * 0.04), Vector3(-0.5, 0, -(k - 1) * 0.5), Vector3(0.1, 0.17, 0.07)))
	# big ram horns curling back and down around the ears: his back silhouette
	for s: float in [-1.0, 1.0]:
		var pts := bez3(Vector3(s * 0.2, 0.12, 0.0), Vector3(s * 0.48, 0.32, 0.1), Vector3(s * 0.58, -0.02, 0.36), Vector3(s * 0.38, -0.12, 0.1), 12)
		h.add(tube(pts, taper_r(13, 0.09, 0.012), 10), ivory)
		for k in 3:
			h.add(tor(0.07 - k * 0.012, 0.096 - k * 0.016, 14, 5), L(Color(0.85, 0.78, 0.62), 0.5), TA(pts[2 + k * 2], pts[3 + k * 2] - pts[1 + k * 2]))
		h.add(blob(0.06, 10, 6), sk, T(Vector3(s * 0.28, -0.02, 0.06), Vector3.ZERO, Vector3(0.6, 1.0, 0.8)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		_eye(eb, Vector3(s * 0.1, 0, 0), 0.052, Color(0.95, 0.55, 0.1), Vector3(0.95, 0.9, 0.5), 0.66, 0.4)
	_eyes_node(eb, Vector3(0, 0.03, -0.23))


# ------------------------------------------------------------ fallback "sprout" driver: bud sprite (spiky leaf crown, springy sway)

func _drv_sprout(c: Dictionary) -> void:
	var sk := skin(c["body"], 0.6, 0.4)
	var leaf := L(Color(0.25, 0.62, 0.28), 0.5, 0.0, 0.3, 0.3)
	var leaf2 := L(Color(0.42, 0.8, 0.36), 0.5, 0.0, 0.3, 0.3)
	var b := Batch.new()
	var hands := _hands()
	b.add(lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.22, 0.03), Vector2(0.3, 0.15), Vector2(0.28, 0.3), Vector2(0.18, 0.45), Vector2(0.11, 0.56), Vector2(0.0, 0.58)]), 22), sk, T(Vector3(0, 0, 0.02)))
	# leaf collar
	for k in 7:
		var a := TAU * k / 7.0
		b.add(blade(0.2), leaf if k % 2 == 0 else leaf2, T(Vector3(sin(a) * 0.13, 0.52, cos(a) * 0.12 + 0.02), Vector3(-2.2, a, 0), Vector3(0.13, 0.2, 0.05)))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.25, 0.36, 0.02)
		_arm(b, sh, hands[i], 0.045, 0.035, leaf, 0.14, 0.06)
		_glove(b, hands[i], s, leaf2, 0.85)
	_attach(b, driver)
	head.position = Vector3(0, 0.84, 0.0)
	driver.add_child(head)
	var h := Batch.new()
	h.add(lathe(PackedVector2Array([Vector2(0.0, -0.27), Vector2(0.16, -0.25), Vector2(0.27, -0.12), Vector2(0.29, 0.02), Vector2(0.25, 0.14), Vector2(0.16, 0.24), Vector2(0.07, 0.31), Vector2(0.0, 0.34)]), 24), sk)
	# blossom on the side of the bud
	var petal := skin(Color("fdfd96"), 0.6, 0.3)
	var fc := Vector3(0.21, 0.15, -0.1)
	for k in 5:
		var a := TAU * k / 5.0
		h.add(sph(0.05, 12, 6), petal, T(fc + Basis.from_euler(Vector3(0, -0.6, 0.3)) * Vector3(cos(a) * 0.05, sin(a) * 0.05, 0), Vector3(0, -0.6, a + 0.3), Vector3(1.3, 0.8, 0.35)))
	h.add(sph(0.032, 10, 6), skin(Color(1.0, 0.55, 0.2), 0.5), T(fc + Vector3(-0.01, 0, -0.02)))
	# freckles, blush, soft nose bump, little "o" mouth
	for s: float in [-1.0, 1.0]:
		for k in 3:
			h.add(sph(0.011, 6, 4), skin(Color(0.35, 0.6, 0.2), 0.6), T(Vector3(s * (0.13 + k * 0.03), -0.07 - (k % 2) * 0.02, -0.255 + k * 0.012)))
		h.add(sph(0.045, 10, 6), skin(Color(1.0, 0.6, 0.45), 0.7, 0.2), T(Vector3(s * 0.17, -0.1, -0.22), Vector3.ZERO, Vector3(1.2, 0.55, 0.4)))
	h.add(blob(0.035, 10, 6), sk, T(Vector3(0, -0.07, -0.275), Vector3.ZERO, Vector3(1.1, 0.9, 0.9)))
	h.add(tor(0.012, 0.03, 14, 5), m_mouth, T(Vector3(0, -0.15, -0.262), Vector3(PI / 2 - 0.2, 0, 0), Vector3(1.2, 1, 1)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		_eye(eb, Vector3(s * 0.1, 0, 0), 0.072, Color(0.45, 0.3, 0.12), Vector3(0.85, 1.05, 0.5), 0.68, 0.4)
		eb.add(sph(0.075, 14, 8), sk, T(Vector3(s * 0.1, 0.035, -0.004), Vector3(-0.3, 0, 0), Vector3(0.92, 0.55, 0.55)))
		eb.add(tube(arc(Vector3(s * 0.1, 0.0, -0.035), 0.064, 0.04, 0.1, PI - 0.1, 8), pf([0.008]), 5), skin(Color(0.2, 0.4, 0.15), 0.6))
	_eyes_node(eb, Vector3(0, 0.0, -0.245))
	# tall agave crown of pointed leaves, fanning up and back
	var lr := Batch.new()
	var lens := [0.3, 0.4, 0.5, 0.4, 0.3]
	for k in 5:
		var a := (k - 2) * 0.38
		lr.add(blade(0.18), leaf if k % 2 == 0 else leaf2, T(Vector3((k - 2) * 0.03, 0, 0), Vector3(0.2, 0, -a), Vector3(0.12, lens[k], 0.05)))
	for k in 2:
		var a := (k - 0.5) * 0.7
		lr.add(blade(0.25), leaf2, T(Vector3(0, 0, 0.03), Vector3(0.85, 0, -a), Vector3(0.11, 0.3, 0.05)))
	lr.add(blob(0.065, 12, 8, 1.3), leaf2, T(Vector3(0, 0.03, 0)))
	_wobbler(lr, head, Vector3(0, 0.3, 0.0), Vector3.ZERO, Vector3(0.35, 0, 0.45), 0.07, 2.4)


# ------------------------------------------------------------ fallback "mech" driver: stone mechanic (block head, backwards cap, wrench)

static func poly_jaw(r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		var a := lerpf(0.75, TAU - 0.75, i / 12.0)
		out.append(Vector2(cos(a), sin(a)) * r)
	for i in 9:
		var a := lerpf(TAU - 1.05, 1.05, i / 8.0)
		out.append(Vector2(cos(a), sin(a)) * r * 0.52 + Vector2(r * 0.12, 0))
	return out


func _drv_mech(c: Dictionary) -> void:
	var body_col: Color = c["body"]
	var stone := skin(body_col, 0.88, 0.3)
	var stone2 := skin(body_col.darkened(0.25), 0.92, 0.2)
	var overall := fabric(Color(0.2, 0.3, 0.48), 0.82)
	var glove := fabric(Color(1.0, 0.55, 0.12), 0.75)
	var brass := metal(Color(0.88, 0.66, 0.28), 0.2)
	var lens := L(Color(0.55, 0.92, 1.0), 0.05, 0.2, 1.0)
	var cap := fabric(c["kart"], 0.74)
	var strap := L(Color(0.35, 0.22, 0.14), 0.62)
	var b := Batch.new()
	var hands := _hands()
	b.add(blob(0.36, 22, 12, 0.9, 0.85, 0.9, 1.0, -0.2, -0.75), overall, T(Vector3(0, 0.3, 0.03), Vector3.ZERO, Vector3(1.05, 0.85, 0.75)))
	b.add(rbox(Vector3(0.34, 0.24, 0.05), 0.04), overall, T(Vector3(0, 0.42, -0.24)))
	b.add(rbox(Vector3(0.28, 0.1, 0.02), 0.02), fabric(Color(0.27, 0.4, 0.6), 0.8), T(Vector3(0, 0.38, -0.27)))
	b.add(tube(PackedVector3Array([Vector3(0.06, 0.4, -0.28), Vector3(0.09, 0.56, -0.29)]), pf([0.014]), 6), m_chrome)
	for s: float in [-1.0, 1.0]:
		b.add(rbox(Vector3(0.07, 0.4, 0.02), 0.01), cap, T(Vector3(s * 0.15, 0.52, -0.22), Vector3(-0.35, 0, s * -0.12)))
		b.add(sph(0.022, 8, 4), m_chrome, T(Vector3(s * 0.15, 0.48, -0.27)))
	# big wrench slung across the back
	b.push(T(Vector3(0, 0.4, 0.3), Vector3(0.15, 0, 0.62)))
	b.add(rbox(Vector3(0.07, 0.62, 0.03), 0.02), m_chrome)
	b.add(prism(poly_jaw(0.1), 0.04), m_chrome, T(Vector3(0, 0.38, 0), Vector3(0, 0, PI / 2)))
	b.add(tor(0.03, 0.055, 14, 5), m_chrome, T(Vector3(0, -0.33, 0), Vector3(PI / 2, 0, 0)))
	b.pop()
	b.add(rbox(Vector3(0.06, 0.7, 0.02), 0.01), strap, T(Vector3(0, 0.38, 0.27), Vector3(0.2, 0, -0.7)))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(s * 0.38, 0.46, 0.02)
		_arm(b, sh, hands[i], 0.1, 0.085, stone, 0.1, 0.15)
		_glove(b, hands[i], s, glove, 1.5, glove, sh)
	_attach(b, driver)
	head.position = Vector3(0, 0.8, -0.04)
	driver.add_child(head)
	var h := Batch.new()
	# wide, flat-topped block head
	h.add(blob(0.33, 24, 12, 0.74, 0.95, 0.9, 1.0, -0.1, -2.0, 0.25), stone, T(Vector3.ZERO, Vector3.ZERO, Vector3(1.3, 1.0, 1.05)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 5:
		var a := rng.randf_range(-2.2, 2.2)
		var e := rng.randf_range(-0.3, 0.5)
		var dd := Vector3(sin(a) * cos(e) * 1.28, sin(e) * 0.8, cos(a) * cos(e) * 1.05).normalized()
		if dd.z < -0.5 and dd.y < 0.3:
			continue
		h.add(blob(0.08, 10, 6), stone2, TA(Vector3(dd.x * 0.41, dd.y * 0.26, dd.z * 0.34), dd, Vector3(1.0, 0.25, 0.8)))
	# big soft nose, grin with a gap tooth, ears
	h.add(blob(0.075, 14, 8, 1.0, 0.85, 1.0, 1.0, -0.2), stone2, T(Vector3(0, -0.05, -0.35), Vector3.ZERO, Vector3(1.3, 1.0, 1.0)))
	h.add(rbox(Vector3(0.34, 0.08, 0.04), 0.035), m_mouth, T(Vector3(0, -0.17, -0.27)))
	for k in 4:
		if k == 2:
			continue
		h.add(rbox(Vector3(0.06, 0.04, 0.02), 0.008), m_white, T(Vector3(-0.1 + k * 0.067, -0.15, -0.29)))
	for s: float in [-1.0, 1.0]:
		h.add(blob(0.08, 12, 6), stone, T(Vector3(s * 0.44, -0.02, 0.0), Vector3.ZERO, Vector3(0.5, 1.0, 0.8)))
	# backwards cap in the kart colour: the bill points back at the chase cam
	h.add(blob(0.3, 22, 10, 0.62, 1.0, 1.0, 1.0, 0.0, -0.05), cap, T(Vector3(0, 0.13, 0.02), Vector3.ZERO, Vector3(1.34, 1.0, 1.14)))
	h.add(rbox(Vector3(0.34, 0.03, 0.26), 0.014), cap, T(Vector3(0, 0.15, 0.42), Vector3(-0.18, 0, 0)))
	h.add(sph(0.03, 8, 4), cap, T(Vector3(0, 0.32, 0.03)))
	# goggles
	h.add(tor(0.31, 0.35, 32, 6), strap, T(Vector3(0, 0.06, 0.0), Vector3.ZERO, Vector3(1.3, 0.6, 1.1)))
	for s: float in [-1.0, 1.0]:
		h.add(cyl(0.115, 0.125, 0.09, 20), brass, T(Vector3(s * 0.155, 0.06, -0.31), Vector3(PI / 2 - 0.15, 0, 0)))
		h.add(tor(0.085, 0.13, 20, 8), brass, T(Vector3(s * 0.155, 0.06, -0.355), Vector3(PI / 2 - 0.15, 0, 0)))
		h.add(cyl(0.09, 0.09, 0.02, 18), lens, T(Vector3(s * 0.155, 0.06, -0.348), Vector3(PI / 2 - 0.15, 0, 0)))
	h.add(rbox(Vector3(0.07, 0.03, 0.03), 0.01), brass, T(Vector3(0, 0.06, -0.37)))
	_attach(h, head)
	var eb := Batch.new()
	for s: float in [-1.0, 1.0]:
		eb.add(sph(0.055, 12, 6), m_black, T(Vector3(s * 0.155, 0, 0), Vector3.ZERO, Vector3(1.0, 1.15, 0.3)))
		eb.add(sph(0.02, 8, 4), m_spark, T(Vector3(s * 0.155 + 0.022, 0.028, -0.014)))
		eb.add(sph(0.03, 8, 4), m_spark, T(Vector3(s * 0.155 - 0.05, 0.05, -0.004), Vector3.ZERO, Vector3(1.0, 0.4, 0.3)))
	_eyes_node(eb, Vector3(0, 0.06, -0.365))


# ============================================================ animation

## A one-off reaction: "happy" (bounce, head wiggle, squinty smile; strength
## 0..1), "cheer" (a big celebration that repeats, e.g. after the finish) or
## "dizzy" (head circles and wobble for `strength` seconds). The kart's own
## state (boosts, overtakes, finishing, being hit) triggers these by itself.
func react(kind: String, strength := 1.0) -> void:
	match kind:
		"happy":
			if _joy > 0.25 and _joy_amp >= strength:
				return
			_joy_amp = clampf(strength, 0.2, 1.0)
			_joy_len = lerpf(0.7, 1.35, _joy_amp)
			_joy = _joy_len
			_sv.y -= 6.0 * _joy_amp
		"cheer":
			_cheer = true
			_cheer_t = 0.0
			react("happy", 1.0)
		"dizzy":
			_dizzy = maxf(_dizzy, strength)
			_joy = 0.0


## Reads the owning Kart's state (if any) and turns changes into reactions.
func _watch_kart(dt: float) -> void:
	var k := get_parent()
	if k == null or k.get("spin_time") == null:
		return
	if _contact:
		# Use the road frame and yaw only. The spring and lean animate the
		# chassis independently, while the contact points stay on the road.
		_contact.visible = k.grounded and k.fly.is_empty() and position.y < .12
		if _contact.visible:
			var pose := Transform3D(Basis(Vector3.UP,rotation.y),Vector3.UP*.031)
			_contact.transform = transform.affine_inverse()*pose
	var boost: float = k.get("boost_time")
	var spin: float = k.get("spin_time")
	var place: int = k.get("place")
	var fin: bool = k.get("finished")
	var frozen: bool = k.get("frozen")
	var drifting: bool = k.get("drifting")
	var ddir: float = k.get("drift_dir")
	_react_cd = maxf(_react_cd - dt, 0.0)
	if not _prev.is_empty():
		if spin > float(_prev["spin"]) + 0.05:
			react("dizzy", spin + 0.9)
		elif boost > float(_prev["boost"]) + 0.25 and spin <= 0.0:
			react("happy", 0.45)
		if fin and not bool(_prev["fin"]):
			react("cheer")
		elif place < int(_prev["place"]) and not frozen and spin <= 0.0 and _react_cd <= 0.0:
			react("happy", 0.75)
			_react_cd = 3.0
	_prev = {"spin": spin, "boost": boost, "place": place, "fin": fin}
	_drift = lerpf(_drift, 1.0 if drifting else 0.0, 1.0 - exp(-6.0 * dt))
	if drifting:
		_drift_side = ddir
	# look back over the shoulder while the player holds look-back
	var back := false
	var game := get_node_or_null("/root/Game")
	if bool(k.get("is_player")) and game != null and not bool(game.get("autotest")) and InputMap.has_action("look_back"):
		back = Input.is_action_pressed("look_back")
	_look = lerpf(_look, 1.0 if back else 0.0, 1.0 - exp(-9.0 * dt))


static func _ease_io(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Visual animation driven by the Kart each frame.
func animate(dt: float, speed: float, steer: float, wheel_radius := 0.33) -> void:
	# Average the periodic grooves over a short shutter as the wheels turn.
	var rolling := smoothstep(1.5, 13., absf(speed))
	if _kmat and _rolling != rolling:
		_rolling = rolling
		_kmat.set_shader_parameter("rolling", rolling)
	wheel_spin += speed / wheel_radius * dt
	var wheels := [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
	for i in 4:
		var w: Node3D = wheels[i]
		if not w:
			continue
		w.rotation.x = -wheel_spin * wheel_radius / _wr[i]
	if dt > 0.0:
		_watch_kart(dt)
	# front wheels steer; in a drift they catch it with a little opposite lock
	var s := lerpf(-steer * 0.45, _drift_side * 0.26 - steer * 0.16, _drift)
	var k_fast := 1.0 - exp(-12.0 * dt)
	steer_fl.rotation.y = lerp_angle(steer_fl.rotation.y, s, k_fast)
	if steer_fr:
		steer_fr.rotation.y = steer_fl.rotation.y
	var wheel_turn := s if _bike else -steer * 0.95 + _drift_side * _drift * 0.12
	steering_wheel.rotation.y = lerp_angle(steering_wheel.rotation.y, wheel_turn, k_fast)
	if dt <= 0.0:
		_rig_showroom(dt, speed, steer)
		return
	_t += dt
	var st := _style
	var sf := clampf(absf(speed) / 20.0, 0.0, 1.0)
	# the body follows the wheels a beat later and leans harder into drifts
	var k_slow := 1.0 - exp(-float(st.get("rate", 5.0)) * dt)
	if _bike:
		# Bank around the contact patch, leaving the collision body road-aligned.
		body_root.rotation.z = lerpf(body_root.rotation.z, -steer * sf * 0.32, k_fast)
	var lean_to := steer * (0.45 + 0.55 * sf) + _drift_side * _drift * 0.55
	_lean = lerpf(_lean, clampf(lean_to, -1.3, 1.3), k_slow)
	# springy bits react to steering and acceleration
	var accel := clampf((speed - _last_speed) / dt * 0.05, -1.0, 1.0)
	_last_speed = speed
	var target := Vector2(-(steer + _drift_side * _drift * 0.5) * sf, -accel)
	_sv += ((target - _sp) * 70.0 - _sv * 6.0) * minf(dt, 0.05)
	_sp += _sv * minf(dt, 0.05)

	# reactions: happy hop / celebration, dizzy wobble
	if _cheer:
		_cheer_t += dt
		if _cheer_t > 2.6 and _joy <= 0.0:
			_cheer_t = 0.0
			react("happy", 0.8)
	var joy_e := 0.0
	var joy_p := 0.0
	if _joy > 0.0:
		_joy = maxf(_joy - dt, 0.0)
		joy_p = 1.0 - _joy / _joy_len
		joy_e = sin(PI * joy_p) * _joy_amp
	var dz := 0.0
	if _dizzy > 0.0:
		_dizzy = maxf(_dizzy - dt, 0.0)
		dz = _ease_io(_dizzy / 0.6)
	var hops := 2.0 if _joy_amp > 0.6 else 1.0
	var hop := absf(sin(PI * hops * joy_p)) * joy_e
	var idle := 1.0 - sf

	var roll: float = -float(st.get("roll", 0.1)) * _lean + float(st.get("sway", 0.0)) * _sp.x
	var pitch: float = -(float(st.get("pitch", 0.0)) + float(st.get("pitch_sf", 0.0)) * sf) + _sp.y * 0.03
	var yaw: float = -float(st.get("yaw", 0.0)) * _lean
	# happy: sit up tall and sway; dizzy: loose circular wobble; look-back: twist round
	pitch += 0.1 * joy_e + sin(_t * 3.1) * 0.05 * dz
	roll += sin(PI * 2.0 * joy_p) * 0.08 * joy_e + sin(_t * 4.3) * 0.1 * dz
	yaw += 0.2 * _look
	var drot := _driver_rot + Vector3(pitch, yaw, roll)
	driver.rotation = driver.rotation.lerp(drot, 1.0 - exp(-8.0 * dt))
	# breathing at rest, hop and squash-stretch on happy moments
	var breathe := sin(_t * 2.3) * idle
	var sq := 0.07 * hop - 0.04 * joy_e * (1.0 - hop)
	driver.scale = Vector3(1.0 - sq * 0.5 - breathe * 0.004, 1.0 + sq + breathe * 0.012, 1.0 - sq * 0.5 + breathe * 0.006)
	driver.position = _drv_base + Vector3(float(st.get("shift", 0.0)) * _lean, 0.025 * hop, 0)

	# head: looks into the corner, glances around at rest, turns round on look-back
	_glance_t -= dt
	if _glance_t <= 0.0:
		_glance_t = _rng.randf_range(1.2, 3.4)
		_glance_to = Vector2(_rng.randf_range(-0.42, 0.42), _rng.randf_range(-0.06, 0.1)) if _rng.randf() < 0.75 else Vector2.ZERO
	_glance = _glance.lerp(_glance_to * idle * (1.0 - dz), 1.0 - exp(-4.0 * dt))
	var corner := steer + _drift_side * _drift * 0.6
	_hlead = lerpf(_hlead, clampf(corner, -1.3, 1.3) * sf, 1.0 - exp(-13.0 * dt))
	var hr := _head_rot0 + Vector3(float(st.get("head_pitch", 0.0)) * sf, -float(st.get("head_yaw", 0.3)) * lerpf(corner, _hlead * 1.28, sf), -float(st.get("head_roll", 0.0)) * _lean)
	# Stabilise the gaze while the shoulders lean into a bend.
	var level := 1. if st.get("level", false) else .36 * sf
	hr.z -= (driver.rotation.z - _driver_rot.z) * level
	hr.x -= (driver.rotation.x - _driver_rot.x) * 0.7
	hr += Vector3(_glance.y, _glance.x, 0.0).lerp(grid_gaze, smoothstep(0., .10, grid_gaze.length()))
	hr += Vector3(-0.14 * joy_e, 0.0, sin(PI * 3.0 * joy_p) * 0.2 * joy_e)
	hr += Vector3(cos(_t * 8.5) * 0.12, sin(_t * 5.0) * 0.1, sin(_t * 8.5) * 0.22) * dz
	hr += Vector3(-0.06, 1.15, 0.1) * _look
	head.rotation = head.rotation.lerp(hr, 1.0 - exp(-lerpf(7., 16., sf) * dt))
	var bob := sin(_t * 2.2) * 0.008 + sin(_t * 8.2 + _glance.x) * 0.005 * sf
	var fwd := -float(st.get("chin", 0.0)) * sf
	if st.has("bob"):
		fwd += sin(_t * 7.0) * 0.025 * (0.3 + sf)
	head.position = _head_base + Vector3(float(st.get("lead", 0.0)) * _hlead, bob + 0.02 * joy_e, fwd)
	for wd in _wob:
		var n: Node3D = wd["n"]
		var base: Vector3 = wd["base"]
		var amp: Vector3 = wd["amp"]
		var idle_a: float = wd["idle"]
		var f: float = wd["f"]
		var ph: float = wd["ph"]
		var spin: float = wd["spin"]
		if spin != 0.0:
			n.rotation.z += spin * dt * (1.0 + sf * 2.0 + joy_e * 3.0)
			continue
		var shake := sin(_t * 13.0 + ph) * 0.25 * dz
		n.rotation = base + Vector3(amp.x * _sp.y + sin(_t * f + ph) * idle_a + shake, 0, amp.z * _sp.x + sin(_t * f * 0.7 + ph * 1.3) * idle_a - shake)
	# blinking; happy squint; dizzy eyes droop and flutter
	_blink_t -= dt
	var lid := 1.0
	if _blink_t < 0.0:
		lid = 0.12
		if _blink_t < -0.11:
			_blink_t = randf_range(2.0, 5.0)
	lid = minf(lid, 1.0 - 0.3 * joy_e)
	lid = minf(lid, 1.0 - dz * (0.35 + 0.2 * sin(_t * 14.0)))
	for e in _eyes:
		e.scale.y = lerpf(e.scale.y, lid, 1.0 - exp(-40.0 * dt))
	_rig_showroom(dt, speed, steer)
