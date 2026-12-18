extends RefCounted
## Marquee Cup. Ordered spline handles in metres (x, z, height, half-width).
static func course(slot: int) -> Dictionary:
	var i := slot - 20
	var theme := Themes.get_theme([0,2,3,1][i])
	var d := {"theme":theme, "seed":[1732,632,904,708][i], "marquee":i,
		"island_center":Vector2.ZERO, "island_radius":432., "hill_center":Vector2(-103,87),
		"lagoon_center":Vector2(344,165), "lagoon_radius":40., "lighthouse":Vector2(316,212)}
	var line: Array
	match i:
		0:
			d.name = "Honeybell Vale"
			# A lazy river horseshoe, hard right through the hives, then a hilltop sprint.
			line = [[0,0,17,11],[0,-98,12,11],[57,-173,6,10],[162,-191,5,10],
				[244,-138,4,10],[258,-43,5,10],[210,34,7,10],[131,38,10,10],
				[116,-43,16,9],[59,-67,20,9],[49,29,23,10],[92,116,25,10],
				[170,169,30,10],[139,233,31,10],[16,239,28,11],[-104,192,20,11],
				[-210,111,12,11],[-239,10,10,10],[-219,-120,15,10],[-136,-198,21,9],
				[-67,-137,26,9],[-111,-42,29,9],[-119,55,26,10],[-46,110,20,10],[0,76,17,11]]
			theme.merge({"sky_top":Color("165fbf"),"sky_mid":Color("56afed"),"sky_horizon":Color("fbe6bf"),
				"sun_rot":Vector3(-41,29,0),"clouds":.41,"sun_energy":1.37,"sun_color":Color("ffedc4"),"ambient":.68,"fog":Color("f3e4bf"),
				"fog_density":.00073,"g1":Color("329658"),"g2":Color("a5cd4c"),"road":Color("996748"),
				"barrier_a":Color("ff9e17"),"barrier_b":Color("276e73")},true)
		1:
			d.name = "Frostlight Palace"
			# Climb the staircase of bends, drop off the ridge, sweep around the lake.
			line = [[0,0,32,11],[0,-93,38,10],[-54,-165,46,9],[-135,-132,50,9],
				[-183,-205,55,9],[-255,-186,59,10],[-269,-63,53,11],[-265,67,41,11],
				[-262,185,30,11],[-191,241,24,10],[-100,207,20,10],[-86,105,25,9],
				[-159,51,32,9],[-163,-32,35,9],[-89,-65,38,10],[-63,32,42,10],
				[36,146,45,10],[153,193,40,10],[247,139,35,11],[278,15,25,11],
				[251,-102,16,11],[171,-208,13,10],[89,-178,19,10],[97,-81,25,9],[166,9,29,9],
				[102,75,30,10],[22,82,31,10]]
			theme.merge({"sky_top":Color("101741"),"sky_mid":Color("475787"),"sky_horizon":Color("927ab4"),
				"sun_energy":.99,"ambient":.63,"sun_color":Color("ffd9bb"),"sun_rot":Vector3(-39,-42,0),
				"fog":Color("566ba5"),"fog_density":.0021,"road":Color("467393"),
				"barrier_a":Color("dbf4ff"),"barrier_b":Color("35579c")},true)
		2:
			d.name = "Riviera Royale"
			# Boardwalk drag strip, two bays, compact inner city chicane.
			line = [[0,0,12,11],[0,-131,15,11],[49,-217,21,10],[159,-232,24,11],
				[257,-192,21,11],[282,-97,12,10],[203,-62,7,9],[117,-109,5,9],
				[66,-48,5,9],[115,31,5,10],[220,56,7,10],[253,153,10,9],[169,215,14,9],
				[49,219,20,11],[-93,219,26,11],[-215,211,29,11],[-268,129,25,9],[-209,56,18,9],
				[-143,116,16,9],[-106,54,13,9],[-136,-22,11,10],[-223,-73,13,10],
				[-232,-179,18,10],[-151,-215,24,10],[-76,-146,22,10],[-57,-35,18,9],[-48,77,14,9],[20,94,13,10]]
			theme.merge({"sky_top":Color("080b2c"),"sky_mid":Color("29207c"),"sky_horizon":Color("d65983"),
				"stars":1.,"clouds":.09,"glow":.68,"sun_energy":1.24,
				"sun_color":Color("d4dfff"),"sun_rot":Vector3(-51,-24,0),"ambient":.71,"fog":Color("67478f"),
				"fog_density":.0034,"road":Color("29213f"),"barrier_a":Color("e44979"),"barrier_b":Color("43cbdc")},true)
		3:
			d.name = "Sunlion Sands"
			# High outer rim and a fast descent split by a rocky inland corkscrew.
			line = [[0,0,20,11],[0,-92,21,11],[79,-146,29,10],[174,-80,35,10],
				[243,-135,41,10],[209,-219,46,10],[97,-256,49,11],[-36,-254,43,11],
				[-187,-242,29,11],[-272,-157,20,10],[-248,-48,15,9],[-163,-74,19,9],
				[-108,-147,27,9],[-57,-76,32,10],[-90,37,36,10],[-210,97,42,10],
				[-242,190,45,10],[-141,238,42,10],[-27,188,36,10],[81,216,31,10],
				[185,230,24,11],[257,146,16,11],[253,36,12,10],[144,14,11,9],
				[80,91,13,9],[9,77,17,10]]
			theme.merge({"sky_top":Color("293f81"),"sky_mid":Color("98627c"),"sky_horizon":Color("ffcb6c"),
				"sun_rot":Vector3(-22,40,0),"sun_energy":1.97,"sun_color":Color("ffdf94"),"ambient":.69,
				"fog":Color("d98147"),"fog_density":.0022,"road":Color("633230"),
				"barrier_a":Color("047c83"),"barrier_b":Color("ffc340")},true)
	d.control = []
	for p in line:
		var scale_xz: float = [.97,.85,.87,.86][i]
		d.control.append(Vector4(p[0]*scale_xz,p[1]*scale_xz,p[2],p[3]))
	d.item_rows = [.071,.396,.643,.888]
	d.boost_pads = [[.05,3],[.161,-3],[.339,3],[.454,-3],[.664,3],[.933,-3]]
	theme.merge({"line":Color("ffefc3"),"road_cracks":.055},true)
	return d
