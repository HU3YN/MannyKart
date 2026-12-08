class_name U
extends RefCounted
## Small helpers for materials and procedural meshes.

static var _mat_cache: Dictionary = {}


static func mat(color: Color, rough := 0.55, metal := 0.0, clearcoat := 0.0, rim := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f|%.2f" % [color.to_html(), rough, metal, clearcoat, rim]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.15
	if rim > 0.0:
		m.rim_enabled = true
		m.rim = rim
		m.rim_tint = 0.6
	_mat_cache[key] = m
	return m


static func emissive(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "E%s|%.2f" % [color.to_html(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	_mat_cache[key] = m
	return m


static func vcol_mat(rough := 0.8, cull_off := false) -> StandardMaterial3D:
	var key := "V%.2f|%s" % [rough, cull_off]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	if cull_off:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[key] = m
	return m


static func mesh_node(mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if material:
		mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	return mi


static func sphere(r: float, segs := 24, rings := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = rings
	return s


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cyl(r_top: float, r_bottom: float, h: float, segs := 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 20
	c.rings = 6
	return c


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 24
	t.ring_segments = 10
	return t


## Appends a primitive mesh into a SurfaceTool with a transform and a flat vertex colour.
static func append_colored(st: SurfaceTool, mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		idx = arrays[Mesh.ARRAY_INDEX]
	var basis_n := xf.basis.inverse().transposed()
	if idx.size() > 0:
		for i in idx:
			st.set_color(color)
			st.set_normal((basis_n * norms[i]).normalized())
			st.add_vertex(xf * verts[i])
	else:
		for i in verts.size():
			st.set_color(color)
			st.set_normal((basis_n * norms[i]).normalized())
			st.add_vertex(xf * verts[i])


## Noise-displaced low-poly sphere (rocks, bushes, islands).
static func lumpy_sphere(r: float, amount: float, seed_val: int, segs := 10, rings := 7, color := Color.WHITE, flat := true) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 1.2 / maxf(r, 0.1)
	var base := sphere(r, segs, rings)
	var arrays := base.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if flat:
		st.set_smooth_group(-1)
	var moved := PackedVector3Array()
	moved.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var n := v.normalized() if v.length() > 0.0001 else Vector3.UP
		# Weld seam vertices by sampling noise from the position only.
		var d := noise.get_noise_3dv(v * 1.0) * amount
		moved[i] = v + n * d
	for i in idx:
		st.set_color(color)
		st.add_vertex(moved[i])
	if not flat:
		st.index()
	st.generate_normals()
	return st.commit()
