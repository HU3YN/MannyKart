extends RefCounted
## Final four layouts. Coordinates are x, z, height, half-width in metres.
static func course(slot: int) -> Dictionary:
	var palette := Themes.get_theme([0,1,3,3][slot-8])
	var d := {"theme":palette, "seed": [981,413,240,316][slot-8], "island_center":Vector2(0,0),
		"island_radius":354.0,"hill_center":Vector2(-132,121),"lagoon_center":Vector2(314,115),
		"lagoon_radius":48.0,"lighthouse":Vector2(272,218)}
	var line: Array
	match slot:
		8:
			d.name = "Coral Canopy"
			d.item_rows = [.115,.324,.582,.853]
			d.boost_pads = [[.064,3],[.191,-3],[.378,3],[.55,-3],[.645,3],[.82,-3],[.923,3]]
			d.lagoon_center = Vector2(-117,-78)
			d.lagoon_radius = 85.0
			palette.merge({"sky_top":Color("0861a6"),"sky_mid":Color("18bbd2"),"sky_horizon":Color("a0efd5"),
				"sun_color":Color("f5fff8"),"sun_energy":1.68,"clouds":.26,"ambient":.6,
				"fog":Color("82dacc"),"fog_density":.0022,"sand":Color("f4dba6"),
				"g1":Color("129982"),"g2":Color("64bd80"),"road":Color("356575"),
				"line":Color("d8f8db"),"road_cracks":.1,"barrier_a":Color("ff705f"),"barrier_b":Color("fff2cd")},true)
			# Pier, two scalloped coves, crest over the reef and a fast last sweeper.
			line = [[0,0,5,10],[0,-90,5,10],[0,-167,6,10],[-46,-228,8,9],[-121,-227,9,9],
				[-182,-167,8,9],[-241,-110,6,10],[-251,-29,5,10],[-206,19,5,9],[-134,7,5,9],
				[-84,40,6,9],[-108,99,9,9],[-171,140,14,9],[-172,201,18,9],[-105,237,18,10],
				[-14,209,14,10],[61,145,9,9],[129,161,7,9],[186,193,6,9],[244,164,5,10],
				[263,77,5,10],[208,11,5,9],[216,-58,6,9],[235,-128,10,9],[183,-173,13,9],
				[112,-147,13,9],[87,-71,10,9],[115,7,7,9],[90,72,5,9],[29,85,5,10]]
		9:
			d.name = "Sunstone Steps"
			d.item_rows = [.12,.337,.546,.795]
			d.boost_pads = [[.043,-3],[.154,3],[.28,3],[.438,-3],[.617,3],[.735,-3],[.91,-3]]
			palette.merge({"sky_top":Color("543170"),"sky_mid":Color("ea7560"),"sky_horizon":Color("ffd990"),
				"sun_rot":Vector3(-28,30,0),"sun_energy":1.78,"sun_color":Color("ffcb96"),"clouds":.27,
				"ambient":.69,"fog":Color("ed9b7c"),"fog_density":.0018,"g1":Color("bb7350"),"g2":Color("e4aa5c"),
				"road":Color("705054"),"road_cracks":.45,"line":Color("ffe2a9"),"road_bleach":.3,
				"barrier_a":Color("137878"),"barrier_b":Color("ebb04b")},true)
			# Ascending switchbacks lead into the high plateau. The outer loop descends.
			line = [[0,0,6,10],[0,-80,7,10],[0,-159,11,10],[41,-215,16,9],[114,-231,21,9],
				[160,-186,26,9],[129,-119,31,9],[73,-69,35,9],[83,-6,39,9],[144,3,43,9],
				[203,-45,46,10],[238,-137,49,10],[285,-138,50,9],[297,-65,47,9],[255,36,43,9],
				[182,93,40,9],[132,165,37,9],[65,203,32,10],[-32,211,28,10],[-120,171,25,9],
				[-183,139,22,9],[-241,81,20,9],[-266,3,18,10],[-268,-109,16,10],[-203,-195,13,10],
				[-117,-193,11,9],[-87,-126,9,9],[-145,-44,8,9],[-129,37,7,9],[-68,96,6,9],[0,75,6,10]]
		10:
			d.name = "Lantern Hollow"
			d.item_rows = [.107,.316,.59,.813]
			d.boost_pads = [[.06,3],[.22,-3],[.384,3],[.582,-3],[.695,-3],[.905,3]]
			palette.merge({"sky_top":Color("141d42"),"sky_mid":Color("305573"),"sky_horizon":Color("e8a2a0"),
				"sun_color":Color("d6c6fa"),"sun_energy":1.35,"ambient":.78,"clouds":.28,"skyline":false,"stars":.64,
				"fog":Color("417e84"),"fog_density":.0033,"g1":Color("175b57"),"g2":Color("187774"),
				"road":Color("353654"),"line":Color("ffe3a4"),"glow":.22,"barrier_a":Color("23655f"),
				"barrier_b":Color("92d6ba"),"barrier_glow":false},true)
			# Compact forest sprint with alternating left and right drifts after the bridge.
			line = [[0,0,9,10],[0,-80,8,10],[-7,-142,7,9],[-52,-186,5,9],[-112,-175,5,9],
				[-132,-118,6,9],[-95,-59,8,9],[-104,2,12,9],[-166,35,16,9],[-212,94,18,10],
				[-190,166,22,10],[-120,197,25,9],[-57,162,25,9],[15,159,22,9],[99,196,17,9],
				[169,179,12,9],[192,115,9,9],[145,50,7,9],[153,-7,6,9],[208,-81,5,10],
				[194,-163,6,10],[126,-192,8,9],[70,-143,10,9],[81,-69,13,9],[86,20,11,9],[43,76,10,10],[3,56,9,10]]
		11:
			d.name = "Encore Avenue"
			d.item_rows = [.094,.311,.54,.757,.885]
			d.boost_pads = [[.044,-3],[.081,3],[.24,3],[.365,-3],[.505,-3],[.652,3],[.79,3],[.916,-3]]
			palette.merge({"sky_top":Color("100935"),"sky_mid":Color("281675"),"sky_horizon":Color("f56085"),
				"fog":Color("44377b"),"fog_density":.002,"clouds":.18,"ambient":.84,"sun_energy":1.32,
				"road":Color("292344"),"line":Color("ffeb97"),"glow":.84,"road_cracks":.14,
				"barrier_a":Color("a536a9"),"barrier_b":Color("ff985c")},true)
			# Grandstand straight, hairpin at the vinyl wall, high speed stadium return.
			line = [[0,0,6,11],[0,-108,6,11],[0,-176,8,10],[-44,-241,11,10],[-125,-247,15,10],
				[-188,-192,17,10],[-180,-123,18,9],[-104,-86,19,9],[-72,-20,22,9],[-129,23,23,9],
				[-204,19,24,9],[-261,61,25,10],[-245,147,22,10],[-182,210,18,10],[-104,215,15,10],
				[-45,189,13,9],[35,172,11,9],[114,232,9,9],[195,223,8,10],[251,167,7,10],
				[245,91,6,9],[198,23,8,9],[216,-59,11,10],[246,-149,15,10],[210,-216,17,10],
				[139,-223,18,10],[89,-155,16,10],[90,-63,12,10],[124,24,8,10],[92,93,7,9],[30,99,6,10]]
	d.control = []
	for p in line:
		d.control.append(Vector4(p[0],p[1],p[2],p[3]))
	return d
