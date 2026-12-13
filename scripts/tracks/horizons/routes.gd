extends RefCounted
## Festival courses 1–4, with their route geometry and lighting.

static func route(slot: int) -> Dictionary:
	if slot == 1:
		return clockwork()
	if slot == 2:
		return sugarpine()
	var day := slot == 0
	var theme := Themes.get_theme(slot)
	if day:
		theme.merge({"clouds":.29,"sun_energy":1.75,"sky_top": Color("137ccc"), "sky_mid": Color("6ec9f3"),
			"sun_rot": Vector3(-42, -32, 0), "sun_color": Color("fff1d4"),
			"barrier_a": Color("fff2c4"), "barrier_b": Color("008c9c"),
			"road": Color("505968"), "road_cracks": 0.28, "road_edge_dust": 0.10}, true)
	else:
		theme.merge({"sky_top": Color("131a46"), "sky_mid": Color("443475"),
			"sky_horizon": Color("eb8184"), "fog": Color("523e76"),
			"sun_color": Color("eac8ff"), "sun_energy": 1.36, "ambient": 0.83,
			"barrier_a": Color("ae3947"), "barrier_b": Color("463362"),
			"road": Color("383252"), "line": Color("ffc586"), "road_cracks": 0.22}, true)
	var d := quay() if day else summit()
	d["theme"] = theme
	return d

static func quay() -> Dictionary:
	# Boardwalk straight, headland, twin coves, market switchback and marina.
	return {
		"name":"Citrus Quay", "seed": 126, "island_center":Vector2(85,-10),
		"island_radius": 301.0, "hill_center": Vector2(155,-168),
		"lagoon_center": Vector2(-103,-129), "lagoon_radius": 139.0,
		"lighthouse": Vector2(-178,-291),
		"item_rows":[0.10,0.36,0.62,0.85],
		"boost_pads":[[0.066,-3],[0.245,3.5],[0.426,-3.5],[0.59,3],[0.715,-3],[0.88,3]],
		"control":[
			Vector4(0,0,4,10),Vector4(0,-85,4,10),Vector4(0,-151,5,9.5),
			Vector4(28,-208,8,9),Vector4(96,-244,13,9),Vector4(173,-250,17,9),
			Vector4(224,-218,19,9),Vector4(215,-174,18,9),Vector4(158,-151,15,9),
			Vector4(125,-112,13,9),Vector4(136,-69,10,9),Vector4(196,-58,7,9),
			Vector4(256,-91,6,9.5),Vector4(315,-84,5,9.5),Vector4(346,-33,5,10),
			Vector4(322,26,4,10),Vector4(252,80,5,9),Vector4(231,140,6,9),
			Vector4(266,202,8,9),Vector4(245,255,11,9),Vector4(179,268,13,9),
			Vector4(135,224,10,9),Vector4(69,199,7,9),Vector4(-14,222,6,9),
			Vector4(-97,207,5,9),Vector4(-128,155,4,9),Vector4(-106,108,4,9),
			Vector4(-42,92,4,9),Vector4(-5,62,4,10)
		]}

static func summit() -> Dictionary:
	# Staircase ascent, high ridge esses, bell tower turn and descent to the lake.
	return {
		"name":"Moonbell Summit", "seed": 774, "island_center":Vector2(-40,0),
		"island_radius": 372.0, "hill_center":Vector2(-114,-155),
		"lagoon_center":Vector2(80,134), "lagoon_radius":84.0,
		"lighthouse":Vector2(264,294),
		"item_rows":[0.105,0.344,0.553,0.798],
		"boost_pads":[[0.04,3],[0.18,-3],[0.302,3],[0.47,-3.5],[0.615,3.5],[0.77,-3],[0.925,3]],
		"control":[
			Vector4(0,0,6,10),Vector4(0,-90,8,10),Vector4(-12,-151,12,9.5),
			Vector4(-64,-184,16,9),Vector4(-134,-164,20,9),Vector4(-178,-115,24,9),
			Vector4(-153,-62,28,9),Vector4(-91,-36,30,9),Vector4(-78,10,33,9),
			Vector4(-115,42,36,9),Vector4(-185,38,38,9),Vector4(-248,-11,40,9),
			Vector4(-269,-95,41,9),Vector4(-250,-183,42,9.5),Vector4(-191,-259,43,9.5),
			Vector4(-112,-292,44,9),Vector4(-27,-278,43,9),Vector4(43,-229,40,9),
			Vector4(117,-232,38,9),Vector4(176,-258,36,9),Vector4(224,-222,34,9),
			Vector4(213,-161,30,9),Vector4(144,-123,26,9),Vector4(101,-68,23,9),
			Vector4(134,-16,20,9.5),Vector4(222,27,16,10),Vector4(255,97,13,10),
			Vector4(230,167,10,9),Vector4(158,226,7,9),Vector4(70,243,5,9),
			Vector4(9,217,4,9),Vector4(-12,155,4,9.5),Vector4(0,79,5,10)
		]}


static func clockwork() -> Dictionary:
	# Wide station straight, the elevated flywheel loop, the ravine and a winding return.
	var theme := Themes.get_theme(1)
	theme.merge({"sky_top": Color("195999"), "sky_mid": Color("65bbdf"),
		"sky_horizon": Color("ffdaa8"), "fog": Color("fbd3aa"), "fog_density": 0.0019,
		"sun_rot": Vector3(-38,-32,0), "sun_color": Color("ffe2be"),
		"barrier_a": Color("e4ad55"), "barrier_b": Color("287073"),
		"road": Color("61535b"),"road_cracks": 0.55,"road_edge_dust":0.25},true)
	return {"name":"Clockwork Canyon", "theme":theme, "seed": 317,
		"island_center":Vector2(19,15), "island_radius": 382.0,
		"hill_center":Vector2(140,-152), "lagoon_center":Vector2(-105,69),
		"lagoon_radius":58.0, "lighthouse":Vector2(-307,200),
		"item_rows":[0.103,0.339,0.55,0.804],
		"boost_pads":[[0.047,-3.5],[0.197,3.5],[0.28,-3.5],[0.45,3],[0.581,3],[0.728,-3],[0.912,3]],
		"control":[
			Vector4(0,0,6,10),Vector4(0,-73,6,10),Vector4(0,-141,7,10),
			Vector4(-31,-193,10,9),Vector4(-98,-207,14,9),Vector4(-162,-170,19,9),
			Vector4(-177,-115,22,9),Vector4(-151,-52,24,9),Vector4(-93,-20,26,9),
			Vector4(-59,25,28,9),Vector4(-84,78,30,9),Vector4(-150,83,31,9),
			Vector4(-206,32,32,9),Vector4(-253,-48,33,10),Vector4(-264,-136,34,10),
			Vector4(-223,-222,32,10),Vector4(-133,-284,29,10),Vector4(-28,-296,25,9.5),
			Vector4(44,-249,21,9.5),Vector4(68,-178,17,9),Vector4(70,-97,13,9),
			Vector4(116,-57,10,9),Vector4(177,-89,8,9),Vector4(210,-138,7,9),
			Vector4(260,-131,6,9),Vector4(283,-66,6,9),Vector4(246,-4,7,9),
			Vector4(192,19,9,9),Vector4(184,76,11,9),Vector4(215,142,13,9),
			Vector4(183,201,12,9.5),Vector4(118,228,10,10),Vector4(48,202,8,10),
			Vector4(5,148,6,10),Vector4(0,72,6,10)
		]}


static func sugarpine() -> Dictionary:
	# Promenade, three sugar bowls, a long lakeside drift and the downhill bakery run.
	var theme := Themes.get_theme(2)
	theme.merge({"sky_top":Color("4f76c5"),"sky_mid":Color("96cbf6"),
		"sky_horizon":Color("ffdfde"),"fog":Color("c4dbef"), "fog_density":0.00165,
		"sun_rot":Vector3(-35,-30,0),"sun_color":Color("ffe2d6"),"sun_energy":1.51,"clouds":.35,
		"barrier_a":Color("fff1df"),"barrier_b":Color("d94a54"),
		"road":Color("606079"),"road_cracks":0.15,"line":Color("fff2db")},true)
	return {"name":"Sugarpine Village","theme":theme,"seed": 778,
		"island_center":Vector2(-12,12),"island_radius":384.0,
		"hill_center":Vector2(191,-154), "lagoon_center":Vector2(-125,117),
		"lagoon_radius":85.0,"lighthouse":Vector2(286,184),
		"item_rows":[0.138,0.345,0.567,0.821],
		"boost_pads":[[0.061,3.5],[0.212,-3],[0.414,3],[0.622,-3],[0.734,3.5],[0.898,-3]],
		"control":[
			Vector4(0,0,6,10),Vector4(0,-85,6,10),Vector4(5,-144,7,10),
			Vector4(46,-195,11,9.5),Vector4(111,-191,15,9.5),Vector4(154,-131,19,9),
			Vector4(144,-66,23,9),Vector4(95,0,26,9),Vector4(109,60,28,9),
			Vector4(172,62,30,9),Vector4(215,4,32,9),Vector4(242,-87,33,9),
			Vector4(236,-184,34,10),Vector4(185,-248,33,10),Vector4(80,-283,31,10),
			Vector4(-12,-271,28,9),Vector4(-88,-208,24,9),Vector4(-166,-210,21,9),
			Vector4(-221,-237,18,9),Vector4(-274,-216,15,9),Vector4(-285,-147,12,9),
			Vector4(-222,-87,10,9),Vector4(-133,-89,8,9),Vector4(-91,-52,7,9),
			Vector4(-124,-1,6,9),Vector4(-212,18,5,9),Vector4(-258,86,5,10),
			Vector4(-230,175,5,10),Vector4(-153,230,5,10),Vector4(-68,224,5,10),
			Vector4(-4,170,5,10),Vector4(0,88,6,10)
		]}
