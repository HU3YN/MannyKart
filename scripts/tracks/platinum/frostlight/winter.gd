extends RefCounted

static func install(parent: Node3D, env: Environment) -> void:
	env.adjustment_color_correction = null
	env.adjustment_saturation = 1.03
	env.adjustment_contrast = 1.035
	env.tonemap_exposure = .94
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_bloom = 0.
	env.glow_intensity = .28
	env.glow_hdr_threshold = .95
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = .26
	env.ambient_light_color = Color("c0d6ff")
	env.ambient_light_energy = .52
	env.fog_aerial_perspective = .13
	env.ssr_enabled = Game.screen_effects()
	env.ssr_max_steps = 48 if Game.graphics == 2 else 32
	var polar := ShaderMaterial.new()
	polar.shader = preload("res://assets/tracks/platinum/frostlight/polar.gdshader")
	env.sky.sky_material = polar
	var curtains := MeshInstance3D.new()
	curtains.name = "Aurora"
	var dome := SphereMesh.new()
	dome.radius = 3150.
	dome.height = 6300.
	curtains.mesh = dome
	curtains.extra_cull_margin = 600.
	curtains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var aurora := ShaderMaterial.new()
	aurora.shader = preload("res://assets/tracks/platinum/frostlight/curtain.gdshader")
	curtains.material_override = aurora
	parent.add_child(curtains)
