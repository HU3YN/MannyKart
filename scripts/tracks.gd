class_name Tracks
extends RefCounted
## Track definitions. Each track is a closed spline of Vector4(x, z, height, half_width)
## plus placement data for item rows, boost pads and landmarks.


static func sunset_lagoon() -> Dictionary:
	return {
		"name": "Sunset Lagoon",
		"control": [
			Vector4(0, 0, 2, 9), Vector4(0, -90, 2, 9), Vector4(-8, -170, 4, 9),
			Vector4(-50, -230, 8, 8.5), Vector4(-120, -250, 12, 8.5), Vector4(-190, -225, 15, 8.5),
			Vector4(-225, -165, 17, 8.5), Vector4(-215, -100, 18, 8), Vector4(-170, -70, 17, 8),
			Vector4(-130, -95, 15, 8), Vector4(-90, -120, 13, 8.5), Vector4(-50, -95, 12, 8.5),
			Vector4(-55, -45, 11, 8.5), Vector4(-110, -10, 9, 8.5), Vector4(-170, 20, 7, 8.5),
			Vector4(-205, 80, 5, 9), Vector4(-180, 150, 3, 9), Vector4(-110, 190, 2, 9),
			Vector4(-30, 200, 2, 9), Vector4(50, 185, 3, 9), Vector4(110, 140, 5, 8.5),
			Vector4(128, 80, 6, 8.5), Vector4(100, 38, 5, 8.5), Vector4(55, 42, 4, 8.5),
			Vector4(18, 30, 2, 9),
		],
		# Fractions of a lap.
		"item_rows": [0.16, 0.46, 0.75],
		"boost_pads": [[0.055, -3.5], [0.40, 3.0], [0.635, -3.0], [0.62, 3.5]],
		"island_center": Vector2(-50, -20),
		"island_radius": 330.0,
		"lagoon_center": Vector2(-45, 105),
		"lagoon_radius": 70.0,
		"hill_center": Vector2(-150, -160),
		"lighthouse": Vector2(175, 215),
		"seed": 7,
	}


static func get_track(i: int) -> Dictionary:
	var fn: String = ["", "redrock_canyon", "frostpeak_pass", "starlight_causeway"][clampi(i, 0, 3)]
	var d: Dictionary = sunset_lagoon()
	if fn != "" and ResourceLoader.exists("res://scripts/tracks_extra.gd"):
		var extra: GDScript = load("res://scripts/tracks_extra.gd")
		d = extra.call(fn)
	d["theme"] = Themes.get_theme(i)
	return d
