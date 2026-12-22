extends TextureRect
## One transparent turntable, independent of the finished race.
var model: KartModel
var elapsed := 0.

func build(data: Dictionary, celebrate: bool, metal: Color) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	expand_mode = EXPAND_IGNORE_SIZE
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.size = Vector2i(size * (.75 if Game.graphics == 0 else 1.))
	vp.msaa_3d = Viewport.MSAA_2X if Game.graphics < 2 else Viewport.MSAA_4X
	add_child(vp)
	texture = vp.get_texture()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e0eaff")
	env.ambient_light_energy = .47
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var cam := Camera3D.new()
	cam.environment = env
	vp.add_child(cam)
	_light(vp, Vector3(-35,-26,0), Color("ffeed8"), 1.07)
	_light(vp, Vector3(-22,148,0), Color("c0ebff"), 1.31)
	model = KartModel.new()
	model.build(data)
	vp.add_child(model)
	# Measure before adding the transparent tyre contact patch.
	var box := AABB()
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if part.is_visible_in_tree() and part.mesh:
			box = box.merge(part.global_transform * part.get_aabb())
	preload("res://scripts/ui/showcase.gd").new().detail(model)
	var radius := maxf(1.78, maxf(box.size.z * .51, box.size.x * .62))
	_drum(vp,radius,.19,-.16,Color("152347"))
	_drum(vp,radius+.012,.046,-.087,metal,true)
	_drum(vp,radius,.068,-.034,Color("35466b"))
	var focus := Vector3.UP * (box.end.y * .33)
	var span := maxf(box.end.y + 1.42, 2.56 * radius * size.y / size.x)
	cam.fov = 30.
	cam.position = focus + Vector3(0,.132,1.).normalized() * span / (2. * tan(deg_to_rad(cam.fov) * .5))
	cam.look_at(focus)
	model.rotation.y = PI - .99
	if celebrate:
		model.react("cheer")


func _light(vp: SubViewport, angles: Vector3, color: Color, power: float) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = angles
	lamp.light_color = color
	lamp.light_energy = power
	lamp.light_specular = .52
	vp.add_child(lamp)


func _drum(vp: SubViewport, radius: float, h: float, y: float, color: Color, lit := false) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 96
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = h
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = .48
	if lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vp.add_child(U.mesh_node(mesh, mat, Vector3.UP * y))


func _process(dt: float) -> void:
	if model:
		elapsed += dt
		model.rotation.y = PI - .59 - .4 * exp(-4. * elapsed) + .085 * sin(elapsed * 1.14)
		model.animate(minf(dt, .05), 0., 0.)
