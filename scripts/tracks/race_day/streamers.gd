extends MultiMeshInstance3D
## One local burst, driven by the same lens that the countdown already controls.
## No contact bodies, timers in the race simulation or global random draws.
var lamp: MeshInstance3D
var elapsed := 0.0

func prepare(lens: MeshInstance3D, key: int, count: int) -> void:
	lamp = lens
	name = "Streamers"
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paper := QuadMesh.new()
	paper.size = Vector2(.103,.28)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/race_day/streamers.gdshader")
	material_override = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	var palette := [Color("ff3660"),Color("1eb6ff"),Color("ffcb24"),Color("29efb1"),Color.WHITE]
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = paper
	multimesh.instance_count = count
	multimesh.custom_aabb = AABB(Vector3(-16,-4,-9),Vector3(32,24,18))
	for i in count:
		multimesh.set_instance_transform(i,Transform3D.IDENTITY)
		multimesh.set_instance_color(i,palette[i % palette.size()].srgb_to_linear())
		multimesh.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),-1. if i%2 else 1.))


func _process(dt: float) -> void:
	if not visible:
		var lens := lamp.material_override as StandardMaterial3D
		if not lens or not lens.emission_enabled or lens.emission.g <= lens.emission.r:
			return
		visible = true
	elapsed += dt
	(material_override as ShaderMaterial).set_shader_parameter("elapsed", elapsed)
	if elapsed > 3.2:
		queue_free()
