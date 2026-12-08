class_name TrackData
extends RefCounted
## A closed racing line sampled every STEP metres, with banking, width and
## curvature, plus fast nearest-point queries used by karts, AI and items.

const STEP := 1.0
const SHOULDER := 5.0   # grass run-off between road edge and barrier
const CURB := 1.4

var pts := PackedVector3Array()
var fwd := PackedVector3Array()
var right := PackedVector3Array()   # banked right vector (lies in road plane)
var up := PackedVector3Array()
var hw := PackedFloat32Array()      # half road width
var curv := PackedFloat32Array()    # signed curvature, +left, smoothed
var bank := PackedFloat32Array()
var n := 0
var length := 0.0


## control: Array of Vector4(x, z, height, half_width)
func build(control: Array) -> void:
	var m := control.size()
	var dense: Array[Vector4] = []
	for i in m:
		var p0: Vector4 = control[(i - 1 + m) % m]
		var p1: Vector4 = control[i]
		var p2: Vector4 = control[(i + 1) % m]
		var p3: Vector4 = control[(i + 2) % m]
		for k in 40:
			var t := k / 40.0
			dense.append(_catmull(p0, p1, p2, p3, t))
	# Arc-length resample.
	var dpos: Array[Vector3] = []
	var dw: Array[float] = []
	for d in dense:
		dpos.append(Vector3(d.x, d.z, d.y))
		dw.append(d.w)
	var cum: Array[float] = [0.0]
	for i in range(1, dpos.size() + 1):
		cum.append(cum[i - 1] + dpos[i - 1].distance_to(dpos[i % dpos.size()]))
	var total: float = cum[cum.size() - 1]
	n = int(floor(total / STEP))
	length = n * STEP
	var scale := total / length
	pts.resize(n)
	hw.resize(n)
	var j := 0
	for i in n:
		var target := i * STEP * scale
		while j < dpos.size() - 1 and cum[j + 1] < target:
			j += 1
		var seg_len: float = cum[j + 1] - cum[j]
		var f := 0.0 if seg_len <= 0.0 else (target - cum[j]) / seg_len
		pts[i] = dpos[j].lerp(dpos[(j + 1) % dpos.size()], f)
		hw[i] = lerpf(dw[j], dw[(j + 1) % dw.size()], f)
	_compute_frames()


func _catmull(p0: Vector4, p1: Vector4, p2: Vector4, p3: Vector4, t: float) -> Vector4:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _compute_frames() -> void:
	fwd.resize(n)
	right.resize(n)
	up.resize(n)
	curv.resize(n)
	bank.resize(n)
	for i in n:
		fwd[i] = (pts[(i + 1) % n] - pts[(i - 1 + n) % n]).normalized()
	# Signed curvature from heading change (yaw), smoothed.
	var raw := PackedFloat32Array()
	raw.resize(n)
	for i in n:
		var a := fwd[(i - 2 + n) % n]
		var b := fwd[(i + 2) % n]
		var ya := atan2(-a.x, -a.z)
		var yb := atan2(-b.x, -b.z)
		raw[i] = wrapf(yb - ya, -PI, PI) / (4.0 * STEP)
	var sm := _smooth(raw, 10)
	sm = _smooth(sm, 10)
	for i in n:
		curv[i] = sm[i]
	var bk := PackedFloat32Array()
	bk.resize(n)
	for i in n:
		bk[i] = clampf(curv[i] * 5.5, -0.22, 0.22)
	bk = _smooth(_smooth(bk, 14), 14)
	for i in n:
		bank[i] = bk[i]
		var f := fwd[i]
		var r := f.cross(Vector3.UP).normalized()
		r = (r * cos(bank[i]) + Vector3.UP * sin(bank[i])).normalized()
		# Keep right perpendicular to forward (forward may slope).
		r = (r - f * r.dot(f)).normalized()
		right[i] = r
		up[i] = r.cross(f).normalized()


func _smooth(arr: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var s := 0.0
		for k in range(-radius, radius + 1):
			s += arr[(i + k + n) % n]
		out[i] = s / float(radius * 2 + 1)
	return out


func widx(i: int) -> int:
	return ((i % n) + n) % n


## Index of the nearest sample. hint < 0 forces a full search.
func find_index(pos: Vector3, hint: int) -> int:
	var best := 0
	var best_d := INF
	if hint < 0:
		for i in n:
			var d := pts[i].distance_squared_to(pos)
			if d < best_d:
				best_d = d
				best = i
		return best
	for k in range(-40, 41):
		var i := widx(hint + k)
		var d := pts[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	# Fallback when the hint was far off (teleport, respawn).
	if best_d > 900.0:
		return find_index(pos, -1)
	return best


## Full track frame at a world position.
func query(pos: Vector3, hint: int) -> Dictionary:
	var i := find_index(pos, hint)
	var j := widx(i + 1)
	var seg := pts[j] - pts[i]
	var f := (pos - pts[i]).dot(seg) / seg.length_squared()
	if f < 0.0:
		j = i
		i = widx(i - 1)
		seg = pts[j] - pts[i]
		f = (pos - pts[i]).dot(seg) / seg.length_squared()
	f = clampf(f, 0.0, 1.0)
	var c := pts[i].lerp(pts[j], f)
	var r := right[i].lerp(right[j], f).normalized()
	var u := up[i].lerp(up[j], f).normalized()
	var fw := fwd[i].lerp(fwd[j], f).normalized()
	var lat := (pos - c).dot(r)
	return {
		"i": i, "f": f, "c": c, "right": r, "up": u, "fwd": fw, "lat": lat,
		"hw": lerpf(hw[i], hw[j], f),
		"progress": (float(i) + f) * STEP,
	}


## World point on the road surface at sample i, lateral offset lat.
func point_at(i: int, lat: float) -> Vector3:
	i = widx(i)
	return pts[i] + right[i] * lat


func basis_at(i: int) -> Basis:
	i = widx(i)
	return Basis(right[i], up[i], -fwd[i])


## Maximum |curvature| over the next `ahead` metres from sample i.
func max_curv_ahead(i: int, ahead: int) -> float:
	var m := 0.0
	var k := 0
	while k < ahead:
		m = maxf(m, absf(curv[widx(i + k)]))
		k += 2
	return m


func avg_curv(i: int, from: int, to: int) -> float:
	var s := 0.0
	var c := 0
	var k := from
	while k <= to:
		s += curv[widx(i + k)]
		c += 1
		k += 2
	return s / maxf(c, 1)
