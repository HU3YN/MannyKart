class_name SunnyLight
## A warm, sunny pass over a course's own light, for daytime courses only: warmer
## sunlight, brighter fill in the shade (softer shadows), richer colour and a warm
## haze far off. Night and dusk courses are left as they are.
## Costs nothing per frame: it only changes light and environment values, so the
## laptop path keeps its speed.
##
## apply_env() runs once when the race is built. apply_sun() runs after it and again
## whenever something re-grades the sun (Starway's light changes along the route),
## because those values are set fresh each time.


## 0 at night or dusk, 1 in full daylight.
static func daylight(env: Environment, sun: DirectionalLight3D) -> float:
	var stars := 0.0
	if env.sky and env.sky.sky_material is ShaderMaterial:
		var v = (env.sky.sky_material as ShaderMaterial).get_shader_parameter("stars")
		if v != null:
			stars = float(v)
	return clampf(1.0 - stars * 1.5, 0.0, 1.0) * smoothstep(0.9, 1.4, sun.light_energy)


static func apply_env(env: Environment, sun: DirectionalLight3D, theme: Dictionary) -> void:
	var day := daylight(env, sun)
	if day <= 0.01:
		return
	# richer colour
	env.adjustment_saturation += 0.15 * day
	env.adjustment_contrast += 0.0 * day
	# warm the grade's highlights, keep the shade a clean blue, more vibrance
	var gr: Dictionary = (theme.get("grade", {}) as Dictionary).duplicate()
	gr["vib"] = float(gr.get("vib", 0.3)) + 0.12 * day
	gr["split"] = float(gr.get("split", 0.5)) + 0.1 * day
	gr["hi"] = (gr.get("hi", Color(1.03, 1.0, 0.95)) as Color).lerp(Color(1.07, 1.0, 0.88), day)
	gr["lo"] = (gr.get("lo", Color(0.95, 0.98, 1.06)) as Color).lerp(Color(0.94, 0.98, 1.08), day)
	if env.adjustment_enabled:
		env.adjustment_color_correction = Themes.grade_lut(gr)
	# a warm, bright haze in the distance, like a sunny coast
	env.fog_light_color = env.fog_light_color.lerp(Color(1.0, 0.92, 0.82), 0.12 * day)
	# softer shadow edges (the filter's radius, not its sample count)
	if sun.shadow_enabled and Game.graphics > 0:
		sun.shadow_blur = maxf(sun.shadow_blur, 1.6)


static func apply_sun(env: Environment, sun: DirectionalLight3D) -> void:
	var day := daylight(env, sun)
	if day <= 0.01:
		return
	sun.light_color = sun.light_color.lerp(Color(1.0, 0.86, 0.66), 0.45 * day)
	sun.light_energy *= 1.0 + 0.15 * day
	# brighter fill: shadows read soft and coloured, never black
	env.ambient_light_energy *= 1.0 + 0.25 * day
	env.tonemap_exposure += 0.06 * day


## A deeper, clearer blue overhead on daytime skies (the horizon keeps its colour).
static func sky_top(theme: Dictionary) -> Color:
	var top: Color = theme["sky_top"]
	var day := clampf(1.0 - float(theme.get("stars", 0.0)) * 1.5, 0.0, 1.0) * smoothstep(0.9, 1.4, float(theme.get("sun_energy", 1.5)))
	return top.lerp(Color(0.16, 0.42, 0.88), 0.35 * day)
