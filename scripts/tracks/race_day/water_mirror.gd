extends SubViewport
## A single scenery reflection for the horizontal sea, frozen lake or oasis.
## The moving dive ribbons have no common plane and use their own surface shader.
const SCENERY := 1 << 19
var eye: Camera3D
var mirror: Camera3D
var surface: ShaderMaterial
var level: float
var pond: MeshInstance3D


func setup(source: Camera3D, geometry: Node3D, water: MeshInstance3D, env: Environment) -> void:
	eye = source
	surface = water.material_override
	level = water.global_position.y
	if water.name == "Oasis":
		pond = water
	# Opt scenery into one extra layer. Never sample this target from itself.
	for part in geometry.find_children("*","GeometryInstance3D",true,false):
		if part != water and (part is MeshInstance3D or part is MultiMeshInstance3D):
			part.layers |= SCENERY
	render_target_update_mode = UPDATE_DISABLED
	size = Vector2i(512,288)
	process_priority = 50
	mesh_lod_threshold = 5.
	canvas_cull_mask = 0
	mirror = Camera3D.new()
	mirror.cull_mask = SCENERY
	mirror.far = 540.
	# No secondary AO, bloom, motion history, colour grade or reflection pass.
	var clear := Environment.new()
	clear.background_mode = Environment.BG_SKY
	clear.sky = env.sky
	clear.ambient_light_source = env.ambient_light_source
	clear.ambient_light_energy = env.ambient_light_energy
	clear.ambient_light_color = env.ambient_light_color
	clear.fog_enabled = true
	clear.fog_density = .003
	clear.fog_light_color = env.fog_light_color
	clear.fog_sky_affect = 0.
	mirror.environment = clear
	add_child(mirror)
	surface.set_shader_parameter("planar_tex", get_texture())
	_process(0.)


func _process(_dt: float) -> void:
	var active := eye.cull_mask != 0 and eye.global_position.y > level + .12
	active = active and eye.get_viewport().scaling_3d_scale >= .85
	if pond:
		active = active and eye.global_position.distance_squared_to(pond.global_position) < 270.*270.
	if not active:
		render_target_update_mode = UPDATE_DISABLED
		surface.set_shader_parameter("planar", false)
		return
	var view := eye.get_viewport().get_visible_rect().size
	var resolution := Vector2i(512, maxi(1,roundi(512. * view.y / view.x)))
	if resolution != size:
		size = resolution
	var pos := eye.global_position
	pos.y = 2. * level - pos.y
	# Reflect the camera about Y, then invert its up axis to retain a right-handed
	# basis. The water shader undoes that second inversion in screen coordinates.
	mirror.global_transform = Transform3D(Basis.from_scale(Vector3(1,-1,1)) * eye.global_basis * Basis.from_scale(Vector3(1,-1,1)), pos)
	mirror.fov = eye.fov
	mirror.keep_aspect = eye.keep_aspect
	mirror.near = maxf(.1, level - pos.y)
	surface.set_shader_parameter("planar", true)
	render_target_update_mode = UPDATE_ALWAYS
