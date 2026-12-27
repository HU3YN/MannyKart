extends RefCounted
## The road and karts share a single stationary, world-oriented panorama.
## Only the current district is resident. Never feed a previous bake back in.
static func panorama(course: Dictionary) -> Texture2D:
	if Engine.has_meta(&"baking_reflections"):
		return null
	var district := "lagoon"
	if course.get("sunburst", false) or course.theme.get("sunburst", false):
		district = "bay"
	elif course.get("tour", -1) == 1:
		district = "moon"
	elif course.theme.get("stars", 0.) > .5:
		district = "city" if course.theme.scenery == "night" else "moon"
	elif course.theme.scenery == "canyon":
		district = "mesa"
	elif course.theme.scenery == "snow":
		district = "alpine"
	return load("res://assets/tracks/reflections/%s.webp" % district)

static func bind_road(mat: ShaderMaterial, course: Dictionary) -> void:
	if Game.graphics == 0 or course.has("starway"):
		return
	var probe := panorama(course)
	if probe:
		mat.set_shader_parameter("horizon_map", probe)
		mat.set_shader_parameter("road_sheen", true)
