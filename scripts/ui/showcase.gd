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
