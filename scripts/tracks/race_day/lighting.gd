extends RefCounted
## Compatibility shades in sRGB. Match the fill beneath the grandstands without
## adding a second shadow map or applying a linear colour LUT in display space.
static func balance(world: Node3D, course: Dictionary) -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a7baff") if night else Color("ccdcff")
	env.ambient_light_energy = .47 if night else .405
	env.adjustment_contrast = .95 if night else .98
	env.adjustment_saturation = 1.03
	env.adjustment_color_correction = null
	env.glow_intensity = .34
	env.glow_bloom = 0.
	key.light_energy = course.theme.sun_energy * (.96 if night else .49)
	if not night:
		key.light_color = key.light_color.lerp(Color("ffe1bc"),.32)
		key.shadow_blur = 1.52 if Game.graphics else 1.
		env.adjustment_saturation = .99
		env.adjustment_contrast = 1.035
	if course.theme.get("sunburst",false):
		# Keep shade cool. Raking sun brings out the fluting and casts
		# palm shadows across the road without another shadow map.
		env.ambient_light_color = Color("d4ddff")
		env.ambient_light_energy = .405
		env.adjustment_saturation = .995
		env.adjustment_contrast = 1.02
		key.light_energy = .825
		key.light_specular = .31
