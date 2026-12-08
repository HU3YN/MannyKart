class_name MB
extends RefCounted
## Minimal indexed mesh builder. Triangles are auto-oriented so their front face
## matches the vertex normals (Godot treats clockwise triangles as front faces).

var v := PackedVector3Array()
var nm := PackedVector3Array()
var uv := PackedVector2Array()
var col := PackedColorArray()
var idx := PackedInt32Array()


func add(p: Vector3, n: Vector3, t := Vector2.ZERO, c := Color.WHITE) -> int:
	v.append(p)
	nm.append(n)
	uv.append(t)
	col.append(c)
	return v.size() - 1


func tri(a: int, b: int, c: int) -> void:
	var nn := nm[a] + nm[b] + nm[c]
	if (v[b] - v[a]).cross(v[c] - v[a]).dot(nn) > 0.0:
		idx.append(a); idx.append(c); idx.append(b)
	else:
		idx.append(a); idx.append(b); idx.append(c)


## Quad given in loop order a-b-c-d.
func quad(a: int, b: int, c: int, d: int) -> void:
	tri(a, b, c)
	tri(a, c, d)


## Flat-shaded quad from four points (adds its own vertices).
func flat_quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, c := Color.WHITE, uv0 := Vector2.ZERO, uv1 := Vector2.ONE) -> void:
	var a := add(p0, n, Vector2(uv0.x, uv0.y), c)
	var b := add(p1, n, Vector2(uv1.x, uv0.y), c)
	var cc := add(p2, n, Vector2(uv1.x, uv1.y), c)
	var d := add(p3, n, Vector2(uv0.x, uv1.y), c)
	quad(a, b, cc, d)


func is_empty() -> bool:
	return idx.is_empty()


func commit(mesh: ArrayMesh = null, material: Material = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if idx.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material:
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh
