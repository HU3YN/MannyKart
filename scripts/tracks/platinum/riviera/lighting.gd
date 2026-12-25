extends RefCounted

static func install(parent: Node3D, env: Environment) -> void:
	env.adjustment_color_correction = null
	env.adjustment_contrast = 1.035
	env.adjustment_saturation = 1.03
	env.tonemap_exposure = 1.1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = .22
	env.ambient_light_color = Color("bcb8ff")
	env.ambient_light_energy = .54
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = .31
	env.glow_bloom = .0
	env.glow_hdr_threshold = .94
	env.ssr_enabled = Game.screen_effects()
	env.ssr_max_steps = 64 if Game.graphics == 2 else 42
	env.ssr_fade_in = .12
	env.ssr_fade_out = 1.65
	env.fog_aerial_perspective = .32

	# Desaturate very distant windows where they approach subpixel sizes.
	var skyline := parent.find_child("Skyline",true,false) as MeshInstance3D
	if skyline:
		var facade := skyline.material_override as ShaderMaterial
		facade.set_shader_parameter("haze_color",Color("8c5aa1"))
		facade.set_shader_parameter("haze_start",220.)
		facade.set_shader_parameter("haze_end",1420.)
		facade.set_shader_parameter("windows",.25)
