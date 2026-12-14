class_name KartGear
extends Node3D
## Crossing gear for the Horizons courses, fitted to a kart's body: a glider that
## unfolds over the kart on a glide, and a propeller with a bubble trail under water.
## Only karts on a course with crossings get one; it is driven by Kart each frame.

var kart: Kart
var glider: Node3D
var _wings: Array[Node3D] = []
var prop: Node3D
var _blades: Node3D
var bubbles: GPUParticles3D
var _splash: GPUParticles3D
var open := 0.0            # glider: 0 folded away .. 1 spread
var wet := 0.0             # propeller: 0 tucked away .. 1 out and turning
var _spin := 0.0


func setup(k: Kart) -> void:
	kart = k
	var cd: Dictionary = k.char_data
	var fabric: Color = cd.get("kart", Color("ffd23f"))
	var trim: Color = cd.get("accent", Color.WHITE)
	var seat := Vector3(0, 0.45, 0.1)
	if k.model and k.model.seat_anchor:
		seat = k.model.seat_anchor.position
	_build_glider(seat, fabric, trim)
	_build_prop(seat, trim)
	_build_bubbles()


static func _mat(c: Color, rough := 0.55, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


static func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


## One wing half as a swept, slightly cambered sail (right side; the left is mirrored).
static func _sail(span: float, root_chord: float, tip_chord: float, sweep: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 6
	var rows := 3
	var verts: Array[Vector3] = []
	for i in seg + 1:
		var u := float(i) / seg
		var x := u * span
		var chord := lerpf(root_chord, tip_chord, u)
		var lead := -0.5 * root_chord + sweep * u
		for j in rows + 1:
			var v := float(j) / rows
			var camber := sin(v * PI) * 0.09 * (1.0 - 0.6 * u)
			verts.append(Vector3(x, camber - 0.06 * u, lead + v * chord))
	for i in seg:
		for j in rows:
			var a := i * (rows + 1) + j
			var b := a + rows + 1
			for tri in [[a, b, a + 1], [a + 1, b, b + 1]]:
				var p0: Vector3 = verts[tri[0]]
				var p1: Vector3 = verts[tri[1]]
				var p2: Vector3 = verts[tri[2]]
				var n := (p1 - p0).cross(p2 - p0).normalized()
				if n.y < 0.0:
					n = -n
				for p in [p0, p1, p2]:
					st.set_normal(n)
					st.set_uv(Vector2(p.x / span, (p.z + 0.5 * root_chord) / root_chord))
					st.add_vertex(p)
	return st.commit()


func _build_glider(seat: Vector3, fabric: Color, trim: Color) -> void:
	glider = Node3D.new()
	glider.name = "Glider"
	glider.position = seat + Vector3(0, 1.72, 0.22)
	add_child(glider)
	var sail := _mat(fabric.lerp(Color.WHITE, 0.12), 0.7)
	sail.cull_mode = BaseMaterial3D.CULL_DISABLED
	var spar := _mat(Color(0.12, 0.12, 0.15), 0.4)
	var tipc := _mat(trim, 0.4, 0.6)
	# keel and two struts down to the roll bar
	_part(glider, _cyl(0.045, 1.7), spar, Vector3(0, 0, 0.15), Vector3(PI / 2, 0, 0))
	for d in [-1.0, 1.0]:
		_part(glider, _cyl(0.035, 1.3), spar, Vector3(d * 0.3, -0.62, 0.35), Vector3(0, 0, d * 0.42))
	var mesh := _sail(2.35, 1.35, 0.55, 0.62)
	for d in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(d * 0.06, 0.02, 0)
		glider.add_child(pivot)
		var w := _part(pivot, mesh, sail, Vector3.ZERO)
		w.scale = Vector3(d, 1, 1)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		# leading-edge spar and a coloured tip fin
		var le := _part(pivot, _cyl(0.04, 2.5), spar, Vector3(d * 1.17, 0.02, -0.38), Vector3(0, -d * 0.255, PI / 2))
		le.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fin := BoxMesh.new()
		fin.size = Vector3(0.05, 0.34, 0.5)
		_part(pivot, fin, tipc, Vector3(d * 2.35, 0.1, 0.32))
		_wings.append(pivot)
	glider.visible = false


func _build_prop(seat: Vector3, trim: Color) -> void:
	prop = Node3D.new()
	prop.name = "Propeller"
	prop.position = Vector3(0, maxf(seat.y - 0.05, 0.3), 1.62)
	add_child(prop)
	var metal := _mat(Color(0.78, 0.8, 0.86), 0.3)
	metal.metallic = 0.6
	_part(prop, _cyl(0.06, 0.5), metal, Vector3(0, 0, -0.2), Vector3(PI / 2, 0, 0))
	var hub := SphereMesh.new()
	hub.radius = 0.12
	hub.height = 0.24
	_part(prop, hub, _mat(trim, 0.35), Vector3.ZERO)
	_blades = Node3D.new()
	prop.add_child(_blades)
	var blade := BoxMesh.new()
	blade.size = Vector3(0.11, 0.42, 0.035)
	var bm := _mat(trim.lerp(Color.WHITE, 0.25), 0.35)
	for i in 3:
		var a := i * TAU / 3.0
		var b := _part(_blades, blade, bm, Vector3(sin(a), cos(a), 0) * 0.24, Vector3(0.35, 0, -a))
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.scale = Vector3.ONE * 0.01
	prop.visible = false


func _build_bubbles() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.4, 1)
	pm.spread = 25.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, 2.6, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 1.0, 1.0, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	bubbles = GPUParticles3D.new()
	bubbles.amount = 40
	bubbles.lifetime = 1.4
	bubbles.local_coords = false
	bubbles.process_material = pm
	bubbles.draw_pass_1 = sm
	bubbles.emitting = false
	bubbles.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 10, 16))
	prop.add_child(bubbles)
	# a burst of spray on entering and leaving the water
	var sp := ParticleProcessMaterial.new()
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 55.0
	sp.initial_velocity_min = 4.0
	sp.initial_velocity_max = 8.0
	sp.gravity = Vector3(0, -18, 0)
	sp.scale_min = 0.7
	sp.scale_max = 1.6
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(1.0, 0.1, 1.4)
	var dm := SphereMesh.new()
	dm.radius = 0.09
	dm.height = 0.18
	dm.radial_segments = 6
	dm.rings = 3
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.9, 1.0, 1.0, 0.8)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.material = dmat
	_splash = GPUParticles3D.new()
	_splash.amount = 48
	_splash.lifetime = 0.9
	_splash.one_shot = true
	_splash.explosiveness = 0.95
	_splash.local_coords = false
	_splash.process_material = sp
	_splash.draw_pass_1 = dm
	_splash.emitting = false
	_splash.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 12, 16))
	add_child(_splash)


func splash() -> void:
	if _splash:
		_splash.restart()
		_splash.emitting = true


## Called by the kart each rendered frame.
func update(dt: float) -> void:
	var gliding: bool = not kart.fly.is_empty() and kart.fly[0] == "glide"
	# the sail snaps open off the lip and folds away a moment after touch-down
	open = move_toward(open, 1.0 if gliding else 0.0, dt * (3.2 if gliding else 2.4))
	glider.visible = open > 0.01
	if glider.visible:
		var e := open * open * (3.0 - 2.0 * open)
		for k in _wings.size():
			var d := -1.0 if k == 0 else 1.0
			var w := _wings[k]
			# folded: swept back along the keel and tipped up; open: a slight dihedral,
			# flexing with the dive and the bank
			var flex := kart.fly_dive * 0.22 if gliding else 0.0
			var bank := clampf(kart.fly_lat_v * 0.02, -0.18, 0.18) if gliding else 0.0
			w.rotation = Vector3(0.0, d * lerpf(1.25, 0.0, e) + d * flex, d * lerpf(1.2, -0.1, e) + bank * d)
			w.scale = Vector3.ONE * lerpf(0.35, 1.0, e)
		glider.scale = Vector3.ONE * lerpf(0.6, 1.0, e)
	var under := kart.immersion
	wet = move_toward(wet, 1.0 if under > 0.25 else 0.0, dt * 3.0)
	prop.visible = wet > 0.01
	if prop.visible:
		prop.scale = Vector3.ONE * (wet * wet * (3.0 - 2.0 * wet))
		_spin += dt * (8.0 + absf(kart.fspeed) * 1.4) * wet
		_blades.rotation.z = _spin
	bubbles.emitting = under > 0.4 and absf(kart.fspeed) > 2.0
	if bubbles.emitting:
		bubbles.amount_ratio = clampf(absf(kart.fspeed) / 25.0, 0.3, 1.0)
