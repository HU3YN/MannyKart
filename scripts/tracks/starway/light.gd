extends RefCounted
## Continuous solar gradient. The camera can turn round and cross a border
## in either direction without resetting the sky or reloading the world.
static func grade(env: Environment, sun: DirectionalLight3D, pos: Vector3) -> void:
	var city := smoothstep(151.,275.,-pos.x)
	var snow := smoothstep(103.,218.,-pos.z)
	var sky := env.sky.sky_material as ShaderMaterial
	if sky == null: return
	sky.set_shader_parameter("top_color", Color("1863d3").lerp(Color("22226b"),snow).lerp(Color("180f50"),city))
	sky.set_shader_parameter("mid_color", Color("68c7fc").lerp(Color("5575c2"),snow).lerp(Color("713fbb"),city))
	sky.set_shader_parameter("horizon_color", Color("ffe9c0").lerp(Color("ffc5be"),snow).lerp(Color("f3618a"),city))
	sky.set_shader_parameter("cloud_cover", .44-.33*city)
	sky.set_shader_parameter("stars",maxf(city,snow*.64))
	env.fog_light_color = Color("ffe8c6").lerp(Color("afc9fd"),snow).lerp(Color("7748ad"),city)
	if env.volumetric_fog_enabled:
		env.volumetric_fog_albedo = env.fog_light_color
	env.fog_density = .00084+city*.0011+snow*.00038
	env.tonemap_exposure = .91
	env.adjustment_contrast = 1.035
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e6eeff").lerp(Color("b6c8ff"),snow).lerp(Color("a7a6ff"),city)
	env.ambient_light_energy = .63-.09*city
	sun.light_energy = 1.44-.41*city-.21*snow
	sun.light_color = Color("fff1d3").lerp(Color("f7e0ff"),snow).lerp(Color("f6bddd"),city)
	# Compatibility adds the key and sky in display space. Preserve the
	# continuous blend at district boundaries while leaving room for paint.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		env.ambient_light_energy = .38+.06*city
		sun.light_energy *= .57
