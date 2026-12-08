extends RefCounted
## Distant scenery that gives each track depth: rings of mountains / mesas around the
## island, a far ground plane for the desert, and a lit skyline for the night track.
## Everything here is far outside the play area and has no collision.

var root: Node3D
var th: Dictionary
var center := Vector2.ZERO
var noise_tex: Texture2D
var ridged := FastNoiseLite.new()
var mask := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()


static func lin(c: Color) -> Color:
	return c.srgb_to_linear()


func build(parent: Node3D, theme: Dictionary, island_center: Vector2, ntex: Texture2D, seed_val: int) -> void:
	root = Node3D.new()
	root.name = "Backdrop"
	parent.add_child(root)
	th = theme
	center = island_center
	noise_tex = ntex
	rng.seed = seed_val * 31 + 5
	ridged.seed = seed_val + 101
	ridged.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridged.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridged.fractal_octaves = 5
	ridged.frequency = 0.0016
	mask.seed = seed_val + 202
	mask.frequency = 0.9
	match th["scenery"]:
		"canyon":
			_far_ground(lin(th["sand"]).lerp(lin(th["g2"]), 0.4), -1.6)
			_ring(950.0, 1750.0, 150.0, "mesa", 0.0, 0.88)
			_ring(1900.0, 3100.0, 260.0, "mesa", 0.0, 0.97)
		"snow":
			_ring(1050.0, 1900.0, 260.0, "peaks", -0.35, 0.86)
			_ring(2000.0, 3300.0, 520.0, "peaks", -0.6, 0.96)
		"night":
			_ring(1350.0, 2400.0, 170.0, "night", -0.1, 0.9)
			_skyline()
		_:
			_ring(1500.0, 2300.0, 210.0, "tropical", 0.05, 0.88)
			_ring(2350.0, 3300.0, 360.0, "tropical", -0.25, 0.96)


func _mat(rock_a: Color, rock_b: Color, strata := 0.0, rock_amount := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/backdrop.gdshader")
	m.set_shader_parameter("noise_tex", noise_tex)
	var haze: Color = (th["sky_horizon"] as Color).lerp(th["fog"], 0.35)
	# pooled haze at the foot of the ranges: dust on the desert, mist elsewhere
	var base_haze := 0.35
	var base_h := 110.0
	match th["scenery"]:
		"canyon":
			haze = (th["sky_horizon"] as Color).lerp(th["fog"], 0.5)
			base_haze = 0.5
			base_h = 90.0
		"snow":
			base_haze = 0.4
			base_h = 160.0
		"night":
			haze = (th["sky_horizon"] as Color).lerp(th["sky_mid"], 0.5) * 0.7
			base_haze = 0.25
	m.set_shader_parameter("haze_color", haze)
	m.set_shader_parameter("base_haze", base_haze)
	m.set_shader_parameter("base_height", base_h)
	m.set_shader_parameter("rock_a", lin(rock_a))
	m.set_shader_parameter("rock_b", lin(rock_b))
	m.set_shader_parameter("strata", strata)
	m.set_shader_parameter("rock_amount", rock_amount)
	return m


func _shape(style: String, x: float, z: float) -> float:
	var n := ridged.get_noise_2d(x, z) * 0.5 + 0.5   # ridged: 0..1, sharp crests near 1
	match style:
		"mesa":
			# flat-topped buttes with steep walls and a second terrace
			var b := ridged.get_noise_2d(x * 0.6 + 900.0, z * 0.6) * 0.5 + 0.5
			return smoothstep(0.42, 0.47, b) * 0.65 + smoothstep(0.62, 0.66, b) * 0.35 + n * 0.08
		"peaks":
			return pow(n, 1.6)
		"night":
			return pow(n, 1.3) * 0.9
	return pow(n, 1.4)


func _color(style: String, h: float, amp: float) -> Color:
	var t := h / maxf(amp, 1.0)
	match style:
		"mesa":
			var floor_c := lin(th["sand"])
			var wall := lin(th["rock"])
			var top := lin(th["g2"])
			if t < 0.06:
				return floor_c
			return wall.lerp(top, smoothstep(0.55, 0.65, t) * 0.6)
		"peaks":
			var forest := lin(Color(0.2, 0.3, 0.3))
			var snow := lin(Color(0.95, 0.97, 1.0))
			return forest.lerp(snow, smoothstep(0.18, 0.32, t))
		"night":
			return lin(Color(0.09, 0.08, 0.17)).lerp(lin(Color(0.16, 0.13, 0.28)), t)
	var sand := lin(Color(0.92, 0.84, 0.66))
	var jungle := lin(Color(0.22, 0.40, 0.26))
	var high := lin(Color(0.42, 0.54, 0.36))
	if t < 0.03:
		return sand
	return jungle.lerp(high, smoothstep(0.35, 0.8, t))


## A ring of land between radii r0 and r1 around the island, sinking below sea level
## at both edges. `gap` > -1 lets the angular mask open bays where the sea shows.
func _ring(r0: float, r1: float, amp: float, style: String, gap: float, haze_max: float) -> void:
	var na := 384
	var nr := 22
	var pos := PackedVector3Array()
	pos.resize(na * (nr + 1))
	var phase := rng.randf() * 10.0
	for a in na:
		var ang := TAU * a / na
		var ca := cos(ang)
		var sa := sin(ang)
		var m := mask.get_noise_1d(float(a) / na * 6.0 + phase)
		var open := smoothstep(gap - 0.15, gap + 0.25, m) if gap > -1.0 else 1.0
		for r in nr + 1:
			var t := float(r) / nr
			var rad := lerpf(r0, r1, t) + sin(ang * 7.0 + phase) * 60.0
			var x := center.x + ca * rad
			var z := center.y + sa * rad
			var env := pow(sin(t * PI), 0.55) * smoothstep(0.0, 0.25, t)
			var h := amp * env * open * _shape(style, x, z)
			pos[a * (nr + 1) + r] = Vector3(x, h - 14.0 * (1.0 - env * open) - 2.0, z)
	var mb := MB.new()
	for a in na:
		for r in nr + 1:
			var p := pos[a * (nr + 1) + r]
			var pa0 := pos[((a - 1 + na) % na) * (nr + 1) + r]
			var pa1 := pos[((a + 1) % na) * (nr + 1) + r]
			var pr0 := pos[a * (nr + 1) + maxi(r - 1, 0)]
			var pr1 := pos[a * (nr + 1) + mini(r + 1, nr)]
			var nrm := (pr1 - pr0).cross(pa1 - pa0).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			mb.add(p, nrm, Vector2(float(a), float(r)), _color(style, p.y + 2.0, amp))
	for a in na:
		var a1 := (a + 1) % na
		for r in nr:
			mb.quad(a * (nr + 1) + r, a1 * (nr + 1) + r, a1 * (nr + 1) + r + 1, a * (nr + 1) + r + 1)
	var mat: ShaderMaterial
	match style:
		"mesa":
			mat = _mat(th["rock"], (th["rock"] as Color).darkened(0.25), 1.0, 0.9)
		"peaks":
			mat = _mat(Color(0.45, 0.48, 0.56), Color(0.3, 0.32, 0.4), 0.0, 0.85)
		"night":
			mat = _mat(Color(0.12, 0.1, 0.22), Color(0.07, 0.06, 0.14), 0.0, 0.5)
		_:
			mat = _mat(Color(0.5, 0.5, 0.45), Color(0.35, 0.36, 0.33), 0.0, 0.7)
	mat.set_shader_parameter("haze_start", r0 * 0.25)
	mat.set_shader_parameter("haze_end", r1 * 1.05)
	mat.set_shader_parameter("haze_max", haze_max)
	var mi := MeshInstance3D.new()
	mi.name = "Range_%d" % int(r0)
	mi.mesh = mb.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## Flat ground reaching to the horizon (desert): sits just below the island terrain.
func _far_ground(c: Color, y: float) -> void:
	var mb := MB.new()
	var n := 24
	var size := 7000.0
	var rows: Array = []
	for zi in n + 1:
		var row: Array[int] = []
		for xi in n + 1:
			var p := Vector3(center.x - size * 0.5 + size * xi / n, y, center.y - size * 0.5 + size * zi / n)
			row.append(mb.add(p, Vector3.UP, Vector2.ZERO, c))
		rows.append(row)
	for zi in n:
		for xi in n:
			mb.quad(rows[zi][xi], rows[zi][xi + 1], rows[zi + 1][xi + 1], rows[zi + 1][xi])
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	m.set_shader_parameter("noise_tex", noise_tex)
	m.set_shader_parameter("blade", 0.0)
	m.set_shader_parameter("mute", th.get("mute", 0.0))
	m.set_shader_parameter("dust_color", th.get("dust", th["sand"]))
	m.set_shader_parameter("dust_amount", 0.5)
	var mi := MeshInstance3D.new()
	mi.name = "FarGround"
	mi.mesh = mb.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## Night: a far-off city of towers with lit windows and neon crowns across the water.
func _skyline() -> void:
	var mb := MB.new()
	var neon := MB.new()
	var body := lin(Color(0.07, 0.07, 0.13))
	var arc0 := rng.randf() * TAU
	var count := 70
	for k in count:
		var ang := arc0 + (float(k) / count - 0.5) * 2.2 + rng.randf_range(-0.01, 0.01)
		var rad := rng.randf_range(950.0, 1250.0)
		var c := center + Vector2(cos(ang), sin(ang)) * rad
		var w := rng.randf_range(18.0, 42.0)
		var d := rng.randf_range(18.0, 36.0)
		var h := rng.randf_range(40.0, 150.0) * (1.6 if rng.randf() < 0.15 else 1.0)
		var yaw := ang + rng.randf_range(-0.3, 0.3)
		var bx := Vector3(cos(yaw), 0, sin(yaw))
		var bz := Vector3(-sin(yaw), 0, cos(yaw))
		var base := Vector3(c.x, -2.0, c.y)
		var corners := [-bx * w * 0.5 - bz * d * 0.5, bx * w * 0.5 - bz * d * 0.5, bx * w * 0.5 + bz * d * 0.5, -bx * w * 0.5 + bz * d * 0.5]
		var around := 0.0
		for f in 4:
			var p0: Vector3 = base + corners[f]
			var p1: Vector3 = base + corners[(f + 1) % 4]
			var fl := p0.distance_to(p1)
			var nrm := ((p0 + p1) * 0.5 - base).normalized()
			nrm.y = 0.0
			nrm = nrm.normalized()
			mb.flat_quad(p0, p1, p1 + Vector3.UP * h, p0 + Vector3.UP * h, nrm, body, Vector2(around, 0.0), Vector2(around + fl, h))
			around += fl
			# neon crown strip
			var nc := Color(0.2, 1.0, 0.95) if k % 3 == 0 else (Color(1.0, 0.3, 0.8) if k % 3 == 1 else Color(1.0, 0.75, 0.3))
			neon.flat_quad(p0 + nrm * 0.3 + Vector3.UP * (h - 3.0), p1 + nrm * 0.3 + Vector3.UP * (h - 3.0), p1 + nrm * 0.3 + Vector3.UP * (h - 1.6), p0 + nrm * 0.3 + Vector3.UP * (h - 1.6), nrm, nc)
		var top := base + Vector3.UP * h
		mb.flat_quad(top + corners[0], top + corners[1], top + corners[2], top + corners[3], Vector3.UP, body)
		if rng.randf() < 0.35:
			# antenna with a red beacon
			var ap := top + Vector3.UP * 10.0
			neon.flat_quad(top - bx * 0.6, top + bx * 0.6, ap + bx * 0.3, ap - bx * 0.3, bz, Color(0.8, 0.8, 0.9))
			neon.flat_quad(ap - bx * 1.2 + Vector3.UP * 0.2, ap + bx * 1.2 + Vector3.UP * 0.2, ap + bx * 1.2 + Vector3.UP * 2.6, ap - bx * 1.2 + Vector3.UP * 2.6, bz, Color(1.0, 0.2, 0.2))
	var mat := _mat(Color(0.07, 0.07, 0.13), Color(0.07, 0.07, 0.13), 0.0, 0.0)
	mat.set_shader_parameter("windows", 1.0)
	mat.set_shader_parameter("haze_start", 500.0)
	mat.set_shader_parameter("haze_end", 2200.0)
	mat.set_shader_parameter("haze_max", 0.55)
	var mi := MeshInstance3D.new()
	mi.name = "Skyline"
	mi.mesh = mb.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var nm := StandardMaterial3D.new()
	nm.vertex_color_use_as_albedo = true
	nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ni := MeshInstance3D.new()
	ni.name = "SkylineNeon"
	ni.mesh = neon.commit()
	ni.material_override = nm
	ni.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ni)
