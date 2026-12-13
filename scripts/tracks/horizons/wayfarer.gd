extends RefCounted
## Wayfarer Cup. X, Z, elevation, half width in metres. Slots append to Horizons.
static func course(slot: int) -> Dictionary:
	var i := slot - 16
	var theme := Themes.get_theme([1,0,2,3][i])
	var d := {"theme":theme, "seed":[396,127,408,816][i], "wayfarer":i,
		"island_center":Vector2.ZERO, "island_radius":408., "hill_center":Vector2(122,-193),
		"lagoon_center":Vector2(341,157), "lagoon_radius":39., "lighthouse":Vector2(320,212)}
	var line: Array
	match slot:
		16:
			d.name = "Brassrail Junction"
			d.item_rows = [.135,.385,.65,.905]
			d.boost_pads = [[.05,-2],[.192,3],[.35,-3],[.53,3],[.685,-3],[.83,2]]
			theme.merge({"sky_top":Color("283462"),"sky_mid":Color("ba647f"),"sky_horizon":Color("ffce90"),
				"sun_rot":Vector3(-24,-78,0),"sun_color":Color("ffe1b6"),"sun_energy":1.72,"ambient":.68,
				"fog":Color("df8665"),"fog_density":.0022,"g1":Color("824331"),"g2":Color("e19b56"),
				"road":Color("433f50"),"line":Color("ffdd8e"),"road_cracks":.13,
				"barrier_a":Color("19574d"),"barrier_b":Color("ffbe46")},true)
			# Station straight, canyon horseshoe, tight switchback, downhill return.
			line = [[0,0,13,11],[0,-110,13,11],[-6,-205,18,10],[-72,-257,23,10],
				[-174,-247,32,10],[-247,-171,38,9],[-260,-51,41,9],[-218,21,39,9],
				[-156,1,35,9],[-152,-100,31,9],[-98,-138,28,9],[-66,-79,25,9],
				[-78,43,26,10],[-136,117,32,10],[-223,148,39,10],[-238,217,44,9],
				[-145,253,41,10],[-19,229,33,10],[103,187,24,11],[217,130,17,10],
				[257,51,15,9],[225,-27,14,9],[129,-46,12,10],[56,39,12,10],[3,64,13,10]]
		17:
			d.name = "Orchard Rapids"
			d.item_rows = [.12,.30,.57,.81]
			d.boost_pads = [[.05,2],[.22,-3],[.354,3],[.535,-3],[.75,-2],[.895,3]]
			theme.merge({"sky_top":Color("2867a9"),"sky_mid":Color("6bbed9"),"sky_horizon":Color("ffecb0"),
				"sun_energy":1.74,"ambient":.62,"sun_color":Color("fff0cc"),"fog":Color("e1b973"),"fog_density":.002,
				"g1":Color("92aa3d"),"g2":Color("d2cc48"),"road":Color("79514b"),"line":Color("ffdf89"),
				"road_cracks":.16,"barrier_a":Color("d44341"),"barrier_b":Color("fada85")},true)
			# Twin millponds, hillside orchard and a fast, sweeping S.
			line = [[0,0,16,11],[0,-89,11,10],[44,-165,6,10],[137,-180,5,9],
				[194,-123,5,9],[188,-40,6,9],[123,23,8,10],[132,93,14,9],
				[221,146,22,10],[242,224,26,10],[163,256,29,10],[59,216,31,9],
				[-21,137,26,9],[-127,144,19,9],[-206,203,14,10],[-271,151,9,10],
				[-245,55,5,10],[-151,8,5,10],[-136,-68,6,9],[-214,-145,7,9],
				[-213,-225,13,10],[-125,-251,20,10],[-69,-178,25,9],[-78,-46,24,9],[-62,64,19,9],[-11,85,16,10]]
		18:
			d.name = "Nimbus Regatta"
			d.item_rows = [.13,.35,.595,.86]
			d.boost_pads = [[.046,3],[.145,-3],[.339,2],[.56,-3],[.628,3],[.88,-3]]
			theme.merge({"sky_top":Color("2857c4"),"sky_mid":Color("67c4ef"),"sky_horizon":Color("bce4fa"),
				"sun_rot":Vector3(-32,49,0),"sun_energy":1.26,"ambient":.46,"clouds":.28,"sun_color":Color("fff5e3"),"fog":Color("6aa3df"),
				"fog_density":.00135,"road":Color("374c82"),"line":Color("ffdd8c"),"road_cracks":.05,
				"barrier_a":Color("205caa"),"barrier_b":Color("f64d67")},true)
			# Two ridge launches on opposite headings with a dipping crescent between.
			line = [[0,0,35,11],[0,-115,45,11],[-60,-201,51,11],[-153,-222,50,10],
				[-239,-184,48,10],[-277,-66,39,11],[-280,76,26,11],[-231,174,18,10],
				[-132,189,17,9],[-89,103,20,9],[-141,13,26,10],[-142,-72,31,9],
				[-78,-83,32,9],[-52,8,35,10],[-25,137,43,10],[40,215,53,10],
				[152,242,57,10],[248,198,54,11],[286,78,45,11],[276,-83,30,11],
				[216,-207,20,11],[116,-208,17,9],[75,-130,19,9],[132,-14,24,10],
				[115,78,31,9],[33,87,33,10]]
		19:
			d.name = "Starforge Loop"
			d.item_rows = [.112,.313,.594,.876]
			d.boost_pads = [[.04,3],[.135,-3],[.30,2],[.409,-3],[.566,3],[.72,-3],[.918,3]]
			theme.merge({"sky_top":Color("09082d"),"sky_mid":Color("28236c"),"sky_horizon":Color("ad529b"),
				"sun_energy":1.5,"sun_color":Color("e4dbff"),"clouds":.04,"stars":1.,"skyline":false,
				"ambient":.77,"glow":.78,"fog":Color("4e4194"),"fog_density":.00175,
				"road":Color("25274e"),"line":Color("ffd789"),"road_cracks":.02,
				"barrier_a":Color("ff7855"),"barrier_b":Color("6ae2ff")},true)
			# Long outer orbit followed by the return spiral around the reactor.
			line = [[0,0,15,11],[0,-103,17,11],[-48,-187,23,10],[-149,-222,30,10],
				[-239,-158,34,10],[-258,-34,28,11],[-205,106,19,11],[-102,208,12,10],
				[43,256,10,10],[186,212,15,10],[264,114,22,11],[269,-31,32,11],
				[216,-165,42,11],[110,-240,45,9],[38,-211,41,9],[77,-139,34,9],
				[162,-64,28,10],[174,48,21,10],[106,121,15,9],[-8,136,13,10],
				[-112,59,16,9],[-153,-43,22,10],[-105,-109,26,9],[-61,-43,23,9],[-65,32,18,9],[-10,72,15,10]]
	d.control = []
	for p in line:
		var scale_xz: float = [.96,.92,.885,.865][i]
		d.control.append(Vector4(p[0]*scale_xz,p[1]*scale_xz,p[2],p[3]))
	return d
