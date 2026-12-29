extends RefCounted
## Compatibility shades in sRGB. Match the fill beneath the grandstands without
## adding a second shadow map or applying a linear colour LUT in display space.
static func balance(world: Node3D, course: Dictionary) -> void:
	var ldr := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	# These courses have their own animated or location-specific lighting.
	if course.has("starway") or course.get("marquee", -1) in [0,1,2]:
		return
	var env: Environment
	var key: DirectionalLight3D
	for node in world.get_children():
		if node is WorldEnvironment:
			env = node.environment
		elif node is DirectionalLight3D:
			key = node
	if not env or not key:
		return
	var night: bool = course.theme.stars > .5
	var winter: bool = course.theme.scenery == "snow"
	var canyon: bool = course.theme.scenery == "canyon"
	# Keep the authored sun direction. Tighten contact with the road and
	# soften the shadow edge without increasing the shadow map resolution.
	key.shadow_normal_bias = .69
	key.shadow_blur = 2.25 if Game.graphics else 1.18
	env.fog_sun_scatter = .12 if night else .18
	env.fog_aerial_perspective = .23 if winter else .38
	var coast: bool = course.theme.get("sunburst",false)
	if coast:
		key.shadow_blur = 2.68 if Game.graphics else 1.32
		key.directional_shadow_split_1 = .21
		key.directional_shadow_blend_splits = Game.graphics > 0
		env.fog_aerial_perspective = .49
	if not ldr:
		# ACES has headroom for specular peaks. Preserve the authored sky
		# radiance and the Ultra contact-shadow and reflection settings.
		env.tonemap_exposure *= .97 if not winter else .91
		env.ambient_light_energy *= .93 if not night else 1.12
		key.light_specular = .49
		if coast:
			env.ambient_light_energy = .68
			key.light_energy = 1.78
			env.adjustment_saturation = 1.025
			env.adjustment_contrast = 1.035
		return
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b3bfff") if night else Color("d7d9f2")
	env.ambient_light_energy = .49 if night else .384
	env.adjustment_contrast = .98 if night else 1.025
	env.adjustment_saturation = .98
	env.adjustment_color_correction = null
	env.glow_intensity = .27
	env.glow_bloom = 0.
	key.light_energy = course.theme.sun_energy * (.79 if night else .465)
	key.light_specular = .46
	if winter:
		env.ambient_light_color = Color("a0beef")
		env.ambient_light_energy = .369
		key.light_energy = .685
		key.light_color = Color("ffe5d0")
	elif canyon:
		# Separate orange rock from the pale sky and retain sand texture.
		env.ambient_light_color = Color("c3c9ef")
		key.light_energy = .765
		key.light_color = Color("ffdab9")
	elif not night:
		key.light_color = key.light_color.lerp(Color("ffe1bc"),.32)
	if coast:
		env.ambient_light_color = Color("c9d4f9")
		env.ambient_light_energy = .421
		key.light_energy = .81
		env.adjustment_contrast = 1.012
		key.light_specular = .37
