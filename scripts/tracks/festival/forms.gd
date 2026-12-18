extends RefCounted
## Share the Blender meshes at a fixed silhouette quality between all spatial cells.
## The enum also indexes the mesh table. The low three batch-key bits still
## describe the original primitive type and whether it emits light.
enum { PANEL, POST, SMALL, BUD, CROWN, ORB, GLOBE, CHAMFER, CUSHION, DRUM, SPIRE, FIR, PEAK, PILLAR }
const SCENE = preload("res://assets/tracks/soft/profiles.glb")
static var snow_peak: ShaderMaterial
static var snow_branch: ShaderMaterial
static var meshes := []
static var tram: ArrayMesh
static var paint: Mesh

static func snow(height: float, ripple: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/soft/snow.gdshader")
	mat.set_shader_parameter("snow_line",height)
	mat.set_shader_parameter("ripple",ripple)
	return mat


static func prepare() -> void:
	if meshes: return
	snow_peak = snow(.18,.025)
	snow_branch = snow(-.17,.036)
	var model := SCENE.instantiate()
	var post := U.cyl(1,1,1,10)
	post.rings = 0
	var tiny := U.cyl(.22,1,1,8)
	tiny.rings = 0
	meshes = [U.box(Vector3.ONE), post, tiny]
	var keys := ["Bud","Crown","Orb","Globe","Chamfer","Cushion","Drum","Spire","Fir","Peak"]
	for key in keys: meshes.append(model.get_node(key).mesh)
	var straight := U.cyl(1,1,1,28)
	straight.rings = 0
	meshes.append(straight)
	# One reusable trim surface and one interchangeable livery per cabin.
	var trim := SurfaceTool.new()
	trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in model.get_children():
		if part.name in keys: continue
		if part.name == "Paint":
			paint = part.mesh
			continue
		var mat: StandardMaterial3D = part.mesh.surface_get_material(0)
		var color := mat.albedo_color.srgb_to_linear()
		if part.name.begins_with("Vista") or part.name.begins_with("Panorama") or part.name.begins_with("Lamp"):
			color.a = 0.
		U.append_colored(trim,part.mesh,part.transform,color)
	trim.index()
	tram = trim.commit()
	model.free()

static func choose(kind: int, size: Vector3, hero: bool, neon: bool) -> int:
	var extent := size[size.max_axis_index()]
	match kind:
		0:
			if hero and extent >= 5.: return CUSHION
			if extent >= 7. and size[size.min_axis_index()] >= .35: return CHAMFER
			return PANEL
		1:
			if size.x >= 4. and size.y < size.x*2.: return DRUM
			if size.x >= 1.4 or neon: return PILLAR
			return POST
		2:
			if hero and extent >= 7.: return GLOBE
			if (hero and extent >= 1.5) or extent >= 8.: return ORB
			if extent >= 4. or hero: return CROWN
			return BUD
		_:
			if size.x >= 42.: return PEAK
			if size.x >= 8.: return SPIRE
			if size.x >= 2.: return FIR
			return SMALL
