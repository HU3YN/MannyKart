class_name Themes
extends RefCounted
## Look of each track: sky, light, fog, ground palette, road colours and scenery set.
## The world uses softer, slightly greyed colours with plenty of variation inside each
## hue so the bright racers stay the most saturated thing on screen.
## "grade" is read by Game.make_environment (tonemap / colour grade / fog scatter),
## "mute" + "fol_a"/"fol_b" desaturate and vary the ground and foliage, "rock_c" is
## the accent hue rock drifts toward, "dust" the pale colour that gathers on flats.
## Round 7: richer, cleaner ground colour, stronger key sun against a cooler, lower sky
## fill, and a baked colour-grade LUT (grade_lut) for vibrance and split toning.

static var _lut_cache := {}


## 3D colour-grade LUT used as Environment.adjustment_color_correction (display space).
## vib: vibrance (lifts muted colours more than already-rich ones, leaves greys alone),
## curve: gentle S-curve on luminance, split: warm highlights (hi) / cool shade (lo).
static func grade_lut(gr: Dictionary) -> ImageTexture3D:
	var vib: float = gr.get("vib", 0.3)
	var curve: float = gr.get("curve", 0.12)
	var split: float = gr.get("split", 0.5)
	var hi: Color = gr.get("hi", Color(1.03, 1.0, 0.95))
	var lo: Color = gr.get("lo", Color(0.95, 0.98, 1.06))
	var key := "%.3f|%.3f|%.3f|%s|%s" % [vib, curve, split, hi, lo]
	if _lut_cache.has(key):
		return _lut_cache[key]
	const N := 32
	var imgs: Array[Image] = []
	for bi in N:
		var img := Image.create(N, N, false, Image.FORMAT_RGBAH)
		for gi in N:
			for ri in N:
				# texel centres: Godot samples the LUT with the colour as the raw coordinate
				var c := Vector3((ri + 0.5) / N, (gi + 0.5) / N, (bi + 0.5) / N)
				var l := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				# S-curve on luminance, hue and saturation kept
				var l2 := l - curve * sin(TAU * l) / TAU
				if l > 0.0005:
					c *= l2 / l
				l = l2
				# vibrance: greys stay grey, soft colours gain the most
				var mx := maxf(c.x, maxf(c.y, c.z))
				var mn := minf(c.x, minf(c.y, c.z))
				var sat := (mx - mn) / maxf(mx, 0.001)
				var f := 1.0 + vib * smoothstep(0.02, 0.14, sat) * (1.0 - sat) * (1.0 - sat)
				c = Vector3(l, l, l) + (c - Vector3(l, l, l)) * f
				# split tone: sunlit warmth, cool shade
				var wh := smoothstep(0.45, 0.95, l) * split
				var wl := (1.0 - smoothstep(0.04, 0.5, l)) * split
				c.x *= lerpf(1.0, hi.r, wh) * lerpf(1.0, lo.r, wl)
				c.y *= lerpf(1.0, hi.g, wh) * lerpf(1.0, lo.g, wl)
				c.z *= lerpf(1.0, hi.b, wh) * lerpf(1.0, lo.b, wl)
				img.set_pixel(ri, gi, Color(clampf(c.x, 0.0, 1.0), clampf(c.y, 0.0, 1.0), clampf(c.z, 0.0, 1.0)))
		imgs.append(img)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGBAH, N, N, N, false, imgs)
	_lut_cache[key] = tex
	return tex


static func get_theme(i: int) -> Dictionary:
	match i:
		1: return {
			# Redrock Canyon: dusty high noon, pale peach haze swallowing the far mesas
			"sky_top": Color(0.27, 0.47, 0.80), "sky_mid": Color(0.56, 0.70, 0.88), "sky_horizon": Color(0.97, 0.87, 0.75),
			"sky_ground": Color(0.80, 0.64, 0.52), "sun_tint": Color(1.0, 0.88, 0.70), "clouds": 0.28, "stars": 0.0,
			"sun_color": Color(1.0, 0.91, 0.78), "sun_energy": 2.05, "sun_rot": Vector3(-46, 55, 0), "ambient": 0.6,
			"fog": Color(0.96, 0.86, 0.76), "fog_density": 0.0028,
			"sand": Color(0.87, 0.67, 0.50), "wet": Color(0.68, 0.49, 0.37), "g1": Color(0.80, 0.58, 0.42), "g2": Color(0.90, 0.74, 0.58),
			"rock": Color(0.70, 0.42, 0.32), "peak": Color(0.93, 0.80, 0.67),
			"rock_c": Color(0.60, 0.35, 0.27), "dust": Color(0.95, 0.85, 0.74), "mute": 0.06,
			"fol_a": Vector3(1.0, 0.98, 0.9), "fol_b": Vector3(0.9, 0.94, 0.86), "fol_mute": 0.12,
			"road": Color(0.39, 0.355, 0.335), "line": Color(0.97, 0.93, 0.82), "glow": 0.0,
			"road_bleach": 0.55, "road_cracks": 1.5, "road_edge_dust": 0.35,
			"stone_warm": Color(0.66, 0.58, 0.51), "stone_cool": Color(0.47, 0.45, 0.44),
			"barrier_a": Color(0.91, 0.88, 0.83), "barrier_b": Color(0.72, 0.48, 0.34),
			"water": false, "scenery": "canyon",
			"grade": {"exposure": 1.0, "sat": 1.06, "contrast": 1.06, "aerial": 0.85, "scatter": 0.5,
				"vib": 0.35, "curve": 0.14, "split": 0.6, "hi": Color(1.03, 1.0, 0.95), "lo": Color(0.95, 0.98, 1.07)},
		}
		2: return {
			# Frostpeak Pass: cold crisp light, low sun, blue shade, misty far peaks
			"sky_top": Color(0.17, 0.35, 0.70), "sky_mid": Color(0.50, 0.66, 0.88), "sky_horizon": Color(0.86, 0.90, 0.96),
			"sky_ground": Color(0.76, 0.81, 0.89), "sun_tint": Color(1.0, 0.95, 0.88), "clouds": 0.5, "stars": 0.0,
			"sun_color": Color(1.0, 0.93, 0.84), "sun_energy": 1.7, "sun_rot": Vector3(-31, -120, 0), "ambient": 0.64,
			"fog": Color(0.80, 0.86, 0.94), "fog_density": 0.0026,
			"sand": Color(0.87, 0.89, 0.93), "wet": Color(0.66, 0.74, 0.84), "g1": Color(0.85, 0.88, 0.93), "g2": Color(0.77, 0.83, 0.91),
			"rock": Color(0.46, 0.48, 0.55), "peak": Color(0.97, 0.98, 1.0),
			"rock_c": Color(0.42, 0.40, 0.44), "dust": Color(0.95, 0.94, 0.92), "mute": 0.0,
			"fol_a": Vector3(1.0, 1.0, 1.0), "fol_b": Vector3(0.86, 0.95, 1.02), "fol_mute": 0.1,
			"road": Color(0.29, 0.30, 0.34), "line": Color(0.80, 0.91, 0.98), "glow": 0.0,
			"road_cracks": 1.25, "road_edge_dust": 0.15,
			"stone_warm": Color(0.58, 0.58, 0.6), "stone_cool": Color(0.36, 0.39, 0.44),
			"barrier_a": Color(0.91, 0.92, 0.94), "barrier_b": Color(0.60, 0.31, 0.37),
			"water": true, "water_frozen": true, "scenery": "snow",
			"grade": {"exposure": 0.92, "sat": 1.06, "contrast": 1.06, "aerial": 0.8, "scatter": 0.25,
				"vib": 0.4, "curve": 0.14, "split": 0.7, "hi": Color(1.03, 1.0, 0.96), "lo": Color(0.94, 0.98, 1.08)},
		}
		3: return {
			# Starlight Causeway: night, violet haze, neon kept bright against a dim world
			"sky_top": Color(0.01, 0.01, 0.06), "sky_mid": Color(0.05, 0.04, 0.19), "sky_horizon": Color(0.27, 0.12, 0.40),
			"sky_ground": Color(0.02, 0.02, 0.08), "sun_tint": Color(0.7, 0.8, 1.0), "clouds": 0.42, "stars": 1.0,
			"sun_color": Color(0.62, 0.70, 1.0), "sun_energy": 0.95, "sun_rot": Vector3(-36, 20, 0), "ambient": 0.66,
			"fog": Color(0.15, 0.11, 0.28), "fog_density": 0.0019,
			"sand": Color(0.21, 0.22, 0.27), "wet": Color(0.10, 0.11, 0.16), "g1": Color(0.12, 0.16, 0.20), "g2": Color(0.16, 0.16, 0.23),
			"rock": Color(0.21, 0.19, 0.29), "peak": Color(0.27, 0.24, 0.38),
			"rock_c": Color(0.16, 0.18, 0.26), "dust": Color(0.24, 0.22, 0.34), "mute": 0.15,
			"fol_a": Vector3(1.0, 1.0, 1.0), "fol_b": Vector3(0.85, 0.92, 1.1), "fol_mute": 0.25,
			"road": Color(0.17, 0.17, 0.22), "line": Color(0.25, 0.92, 0.85), "glow": 1.0,
			"road_cracks": 0.8, "road_edge_dust": 0.1,
			"stone_warm": Color(0.3, 0.28, 0.32), "stone_cool": Color(0.17, 0.18, 0.24),
			"barrier_a": Color(0.08, 0.36, 0.44), "barrier_b": Color(0.40, 0.13, 0.36), "barrier_glow": true,
			"water": true, "scenery": "night",
			"grade": {"exposure": 1.0, "sat": 1.08, "contrast": 1.05, "aerial": 0.6, "scatter": 0.1,
				"vib": 0.3, "curve": 0.1, "split": 0.5, "hi": Color(1.02, 0.99, 1.0), "lo": Color(0.97, 0.97, 1.06)},
		}
	return {
		# Sunset Lagoon: warm late-afternoon sun, softer greens, honey haze over the sea
		"sky_top": Color(0.13, 0.37, 0.82), "sky_mid": Color(0.40, 0.64, 0.93), "sky_horizon": Color(0.90, 0.90, 0.86),
		"sky_ground": Color(0.52, 0.60, 0.66), "sun_tint": Color(1.0, 0.86, 0.66), "clouds": 0.48, "stars": 0.0,
		"sun_color": Color(1.0, 0.89, 0.74), "sun_energy": 1.95, "sun_rot": Vector3(-40, -35, 0), "ambient": 0.62,
		"fog": Color(0.78, 0.85, 0.93), "fog_density": 0.0015,
		"sand": Color(0.92, 0.84, 0.66), "wet": Color(0.74, 0.65, 0.50), "g1": Color(0.29, 0.51, 0.22), "g2": Color(0.45, 0.62, 0.27),
		"rock": Color(0.63, 0.59, 0.53), "peak": Color(0.36, 0.55, 0.27),
		"rock_c": Color(0.58, 0.52, 0.44), "dust": Color(0.80, 0.78, 0.52), "mute": 0.0,
		"fol_a": Vector3(1.04, 1.0, 0.86), "fol_b": Vector3(0.86, 0.96, 0.98), "fol_mute": 0.1,
		"road": Color(0.32, 0.32, 0.335), "line": Color(0.95, 0.93, 0.86), "glow": 0.0,
		"road_cracks": 1.0, "road_edge_dust": 0.3,
		"stone_warm": Color(0.62, 0.58, 0.53), "stone_cool": Color(0.40, 0.41, 0.45),
		"barrier_a": Color(0.91, 0.91, 0.9), "barrier_b": Color(0.28, 0.48, 0.63),
		"water": true, "scenery": "tropical",
		"grade": {"exposure": 1.0, "sat": 1.06, "contrast": 1.06, "aerial": 0.8, "scatter": 0.4,
			"vib": 0.38, "curve": 0.14, "split": 0.6, "hi": Color(1.03, 1.0, 0.95), "lo": Color(0.95, 0.98, 1.07)},
	}
