class_name TracksExtra
extends RefCounted
## Extra original track layouts. Same format as Tracks.sunset_lagoon():
## closed Catmull-Rom spline of Vector4(x, z, height, half_width), point 0 = start/finish.


## Desert canyon: long sweeping bends, a big climb to a 30 m mesa top, a fast hairpin and a long descent.
static func redrock_canyon() -> Dictionary:
	return {
		"name": "Redrock Canyon",
		"control": [
			Vector4(0, 0, 4, 9.5), Vector4(0, -120, 6, 9.5), Vector4(0, -172, 8, 9.5), Vector4(-38, -226, 11, 9.5),
			Vector4(-100, -256, 14, 9), Vector4(-168, -252, 16, 9), Vector4(-232, -218, 19, 9), Vector4(-268, -160, 22, 8.5),
			Vector4(-280, -90, 25, 8.5), Vector4(-275, -16, 28, 8.5), Vector4(-265, 52, 30, 8.5), Vector4(-250, 108, 30, 8.5),
			Vector4(-220, 144, 29, 9), Vector4(-185, 144, 28, 9), Vector4(-170, 112, 27, 9), Vector4(-175, 48, 25, 8.5),
			Vector4(-180, -24, 22, 8.5), Vector4(-176, -88, 19, 8.5), Vector4(-158, -130, 17, 9), Vector4(-122, -150, 15, 9),
			Vector4(-90, -132, 14, 9), Vector4(-82, -80, 13, 9), Vector4(-88, -10, 11, 9), Vector4(-95, 55, 9, 9.5),
			Vector4(-90, 115, 7, 9.5), Vector4(-62, 160, 5, 9.5), Vector4(-22, 174, 4, 9.5), Vector4(8, 150, 2, 9.5),
			Vector4(10, 100, 2, 9.5), Vector4(0, 50, 2, 9.5),
		],
		# Fractions of a lap.
		"item_rows": [0.15, 0.41, 0.76],
		"boost_pads": [[0.035, -3.5], [0.36, 3.5], [0.57, -3], [0.77, 3]],
		"island_center": Vector2(-102, -36),
		"island_radius": 361.0,
		"lagoon_center": Vector2(90, -60),
		"lagoon_radius": 45.0,
		"hill_center": Vector2(120, -210),
		"lighthouse": Vector2(100, 140),
		"seed": 23,
	}

## Snowy mountain road: long climb up a switchback notch to the summit, an S-chicane across the top, then a long downhill.
static func frostpeak_pass() -> Dictionary:
	return {
		"name": "Frostpeak Pass",
		"control": [
			Vector4(-80, 220, 2, 9.5), Vector4(40, 220, 4, 9.5), Vector4(95, 220, 5, 9.5), Vector4(165, 200, 7, 9),
			Vector4(215, 150, 9, 9), Vector4(240, 80, 11, 8.5), Vector4(240, 5, 13, 8.5), Vector4(215, -55, 15, 8.5),
			Vector4(160, -78, 16, 8.5), Vector4(105, -72, 17, 8.5), Vector4(62, -98, 18, 8.5), Vector4(45, -150, 20, 8.5),
			Vector4(40, -210, 22, 8.5), Vector4(10, -260, 24, 8.5), Vector4(-45, -275, 26, 8.5), Vector4(-100, -252, 26, 8),
			Vector4(-150, -276, 24, 8), Vector4(-200, -254, 22, 8), Vector4(-250, -235, 19, 8.5), Vector4(-280, -175, 16, 8.5),
			Vector4(-285, -95, 13, 9), Vector4(-265, -15, 10, 9), Vector4(-235, 60, 8, 9), Vector4(-215, 110, 6, 9),
			Vector4(-185, 180, 4, 9.5), Vector4(-140, 220, 2, 9.5),
		],
		# Fractions of a lap.
		"item_rows": [0.12, 0.44, 0.8],
		"boost_pads": [[0.04, 3.5], [0.24, -3], [0.75, 3], [0.86, -3.5]],
		"island_center": Vector2(-34, -22),
		"island_radius": 439.0,
		"lagoon_center": Vector2(-90, 40),
		"lagoon_radius": 55.0,
		"hill_center": Vector2(170, -200),
		"lighthouse": Vector2(60, 300),
		"seed": 41,
	}

## Night causeway over the sea: one flowing loop of wide fast curves with gentle rises.
static func starlight_causeway() -> Dictionary:
	return {
		"name": "Starlight Causeway",
		"control": [
			Vector4(150, 200, 3, 10.5), Vector4(30, 200, 3, 10.5), Vector4(-30, 200, 4, 10.5), Vector4(-110, 185, 5, 10),
			Vector4(-185, 145, 7, 10), Vector4(-240, 80, 9, 9.5), Vector4(-265, 0, 11, 9.5), Vector4(-255, -80, 12, 9.5),
			Vector4(-215, -150, 13, 9.5), Vector4(-150, -185, 14, 9.5), Vector4(-75, -180, 13, 9.5), Vector4(-15, -145, 11, 10),
			Vector4(40, -100, 9, 10), Vector4(105, -90, 8, 10), Vector4(170, -120, 9, 9.5), Vector4(230, -168, 11, 9.5),
			Vector4(292, -162, 12, 9.5), Vector4(326, -102, 11, 9.5), Vector4(320, -38, 9, 9.5), Vector4(300, 48, 7, 10),
			Vector4(282, 138, 5, 10), Vector4(238, 200, 4, 10.5),
		],
		# Fractions of a lap.
		"item_rows": [0.18, 0.5, 0.84],
		"boost_pads": [[0.05, -4], [0.27, 4], [0.62, 3], [0.84, -4]],
		"island_center": Vector2(36, -19),
		"island_radius": 438.0,
		"lagoon_center": Vector2(-90, 40),
		"lagoon_radius": 60.0,
		"hill_center": Vector2(170, -250),
		"lighthouse": Vector2(300, 265),
		"seed": 58,
	}


const HORIZONS_COUNT := 24

## Proposed layouts only. The slot is local to Horizons, never a Game.track_index.
## Keep this out of Tracks.get_track until traversal and menu support are available.
static func horizons_proposal(slot: int) -> Dictionary:
	if slot < 0 or slot >= HORIZONS_COUNT:
		return {}
	var d: Dictionary
	if slot < 4:
		d = load("res://scripts/tracks/horizons/routes.gd").route(slot)
	elif slot < 8:
		d = load("res://scripts/tracks/horizons/second_half.gd").course(slot)
	elif slot < 12:
		d = load("res://scripts/tracks/horizons/encore.gd").course(slot)
	elif slot < 16:
		d = load("res://scripts/tracks/horizons/horizons.gd").course(slot)
	elif slot < 20:
		d = load("res://scripts/tracks/horizons/wayfarer.gd").course(slot)
	else:
		d = load("res://scripts/tracks/horizons/marquee.gd").course(slot)
	d["crossings"] = load("res://scripts/tracks/horizons/sections.gd").LAYOUT[d.name].duplicate(true)
	return d
