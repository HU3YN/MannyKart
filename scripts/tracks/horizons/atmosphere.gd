extends RefCounted
## One billboard batch per course. Each particle starts at a different phase
## so the animation continues smoothly when the racing camera turns a corner.
static func build(b: TrackBuilder) -> void:
	# Colour, cycles per second, size, aspect, rising, spacing along the route.
	var styles := {
		"Frostlight Palace":["deefff",.104,.165,1.,false,1],
		"Sugarpine Village":["fffaff",.097,.15,1.,false,1],
		"Moonbell Summit":["ff9fbf",.094,.21,.52,false,2],
		"Petalwind Downs":["ffe373",.109,.19,.57,false,3],
		"Emberkeep":["ff9836",.17,.14,2.,true,2],
		"Aurora Station":["a8feff",.063,.14,1.,false,2],
		"Lantern Hollow":["ffe369",.078,.22,1.,true,1],
		"Coral Canopy":["bcfffc",.147,.28,1.,true,2],
		"Encore Avenue":["ff6ac3",.11,.24,.41,false,3]
	}
	if not styles.has(b.def.name):
		return
	var v: Array = styles[b.def.name]
	var random := RandomNumberGenerator.new()
	random.seed = b.def.seed + 114
	var mm := MultiMesh.new()
	mm.mesh = QuadMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = b.td.n/int(v[5])
	for j in mm.instance_count:
		var offset := random.randf_range(6,23) * (1 if j%2 else -1)
		mm.set_instance_transform(j,Transform3D(Basis.IDENTITY,b.td.point_at(j*int(v[5]),offset)))
		mm.set_instance_custom_data(j,Color(random.randf(),random.randf(),random.randf(),1))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/horizons/flurry.gdshader")
	mat.set_shader_parameter("tint",Color(v[0]))
	mat.set_shader_parameter("speed",v[1])
	mat.set_shader_parameter("radius",v[2])
	mat.set_shader_parameter("length_ratio",v[3])
	mat.set_shader_parameter("rise",1. if v[4] else 0.)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.extra_cull_margin = 22.
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(node)
