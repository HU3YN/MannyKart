extends RefCounted
## The menu gets its own copy of each visible mesh so race meshes, colours,
## animation pivots and collision geometry are unaffected by baked shading.
const SHADOWS := preload("res://assets/ui/showcase.res")
var cache := {}


func shade(part: MeshInstance3D) -> void:
	var source := part.mesh as ArrayMesh
	if not source or source.get_surface_count() != 1:
		return
	if cache.has(source):
		part.mesh = cache[source]
		return
	var arrays := source.surface_get_arrays(0)
	# Fall back to the original whenever a model is replaced or reindexed.
	var key := "v%x_%x" % [hash(arrays[Mesh.ARRAY_VERTEX]), hash(arrays[Mesh.ARRAY_INDEX])]
	if not SHADOWS.has_meta(key):
		return
	var weights: PackedByteArray = SHADOWS.get_meta(key)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if colors.size() != weights.size():
		return
	for i in weights.size():
		var c := colors[i]
		var ao := 1. - .44 * weights[i] / 255.
		colors[i] = Color(c.r * ao, c.g * ao, c.b * ao, c.a)
	arrays[Mesh.ARRAY_COLOR] = colors
	var shaded := ArrayMesh.new()
	shaded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	cache[source] = shaded
	part.mesh = shaded


# Menu materials are per-kart. Never change the shared race material.
func detail(km: KartModel) -> void:
	if km._kmat:
		km._kmat.set_shader_parameter("showcase", true)
		km._kmat.set_shader_parameter("saturation", 1.)
		km._kmat.set_shader_parameter("soft_saturation", .99)
		km._kmat.set_shader_parameter("slot_saturation", 1.04)
		km._kmat.set_shader_parameter("velvet_rim", .46)
		km._kmat.set_shader_parameter("velvet_glow", .065)
		km._kmat.set_shader_parameter("paint_gloss", .92)
	for part in km.find_children("*", "MeshInstance3D", true, false):
		part.lod_bias = 4.
		shade(part)
		if part.material_override == KartModel.shared_material():
			part.material_override = km._kmat
	var shadow := MeshInstance3D.new()
	var patch := PlaneMesh.new()
	patch.size = Vector2(3.6,4.2)
	shadow.mesh = patch
	shadow.position.y = .019
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var contact := ShaderMaterial.new()
	contact.shader = preload("res://scripts/ui/contact.gdshader")
	var hubs: Array[Vector2] = []
	for w in km._wheel_defs:
		hubs.append(Vector2(w[0].x, w[0].z))
	contact.set_shader_parameter("hubs", hubs)
	contact.set_shader_parameter("bike", km._bike)
	shadow.material_override = contact
	km.add_child(shadow)
	km.set_meta("contact", shadow)
