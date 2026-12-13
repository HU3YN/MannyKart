extends RefCounted
## X, Z, elevation and half width, all in metres.
static func course(slot: int) -> Dictionary:
	var i := slot-12
	var th := Themes.get_theme([0,1,3,2][i])
	var d := {"theme":th,"seed":[731,581,867,625][i],"island_center":Vector2.ZERO,
		"island_radius":378.0,"hill_center":Vector2(-130,94),"lagoon_center":Vector2(336,128),
		"lagoon_radius":50.0,"lighthouse":Vector2(314,175),"district":i}
	var line: Array
	match i:
		0:
			d.name = "Skyport Express"
			d.item_rows = [.148,.365,.591,.84]
			d.boost_pads = [[.042,3],[.214,-3],[.335,2],[.558,-2],[.767,3],[.905,-3]]
			th.merge({"sky_top":Color("2a72da"),"sky_mid":Color("55c0f8"),"sky_horizon":Color("ffecbf"),
				"sun_color":Color("fff2d5"),"sun_energy":1.75,"clouds":.55,"ambient":.59,
				"fog":Color("a9d7e5"),"fog_density":.00155,"g1":Color("41af84"),"g2":Color("96d972"),
				"road":Color("35496b"),"line":Color("ffffdc"),"road_cracks":.07,
				"barrier_a":Color("e94136"),"barrier_b":Color("ffdd85")},true)
			# Runway, north launch, cargo slalom, then the terminal loop.
			line = [[0,0,12,11],[0,-108,13,11],[3,-212,18,11],[66,-272,22,10],[168,-272,23,11],
				[258,-241,22,11],[292,-149,17,10],[287,-32,12,10],[254,81,10,10],[183,119,9,9],
				[127,77,9,9],[145,-1,10,9],[186,-85,13,9],[149,-146,15,9],[83,-112,16,9],
				[77,-7,17,10],[71,113,20,10],[25,199,21,9],[-75,227,20,9],[-182,202,18,10],
				[-240,114,15,11],[-247,3,12,11],[-235,-122,11,11],[-171,-181,9,9],
				[-101,-141,10,9],[-91,-51,11,9],[-139,28,12,9],[-100,104,11,9],[-27,99,11,10]]
		1:
			d.name = "Fossil Falls"
			d.item_rows = [.104,.32,.55,.79]
			d.boost_pads = [[.043,-3],[.19,3],[.39,-3],[.64,3],[.72,2],[.925,-3]]
			th.merge({"sky_top":Color("304588"),"sky_mid":Color("b37584"),"sky_horizon":Color("ffcf86"),
				"sun_rot":Vector3(-26,-15,0),"sun_color":Color("ffdcac"),"sun_energy":1.84,"ambient":.72,
				"fog":Color("f49d60"),"fog_density":.002,"g1":Color("8e4432"),"g2":Color("df7a46"),
				"road":Color("643536"),"road_cracks":.61,"line":Color("ffdf95"),
				"barrier_a":Color("db4025"),"barrier_b":Color("ebac49")},true)
			# Climb between the ribs, crest, then drop twice around the caldera.
			line = [[0,0,18,10],[0,-86,22,10],[-22,-155,29,9],[-102,-178,35,9],
				[-171,-140,41,9],[-179,-63,48,9],[-113,-8,53,9],[-93,63,56,9],[-153,105,55,9],
				[-234,89,51,9],[-272,146,45,9],[-223,211,38,9],[-127,236,30,10],[-25,222,21,10],
				[39,163,16,9],[118,195,13,9],[193,220,11,10],[260,173,10,10],[262,81,12,9],
				[196,25,19,9],[138,-41,25,9],[165,-113,31,9],[247,-157,36,9],[231,-233,38,10],
				[145,-253,33,10],[81,-192,26,10],[83,-96,19,10],[90,3,14,10],[47,74,14,9],[4,59,16,9]]
		2:
			d.name = "Tideglass Ruins"
			d.item_rows = [.139,.346,.603,.859]
			d.boost_pads = [[.063,3],[.201,-3],[.294,3],[.43,-3],[.56,3],[.772,-2],[.929,3]]
			th.merge({"sky_top":Color("15164d"),"sky_mid":Color("165387"),"sky_horizon":Color("32cec4"),
				"clouds":.27,"skyline":false,"glow":.47,"ambient":.86,"stars":.8,"sun_energy":1.52,
				"sun_color":Color("b4ddff"),"fog":Color("206496"),"fog_density":.0037,
				"g1":Color("0b405b"),"g2":Color("266f77"),"road":Color("1c3a58"),"road_cracks":.15,
				"line":Color("9effff"),"barrier_a":Color("1be3cc"),"barrier_b":Color("846ffa")},true)
			# Two submerged basins, divided by an elevated hairpin.
			line = [[0,0,23,10],[0,-85,20,10],[14,-172,10,10],[73,-214,6,9],[153,-200,6,9],
				[221,-145,7,9],[216,-72,6,9],[139,-56,7,9],[78,-4,7,9],[106,68,9,9],
				[194,99,15,9],[224,166,22,9],[171,220,28,9],[87,204,25,9],[16,171,18,10],
				[-74,201,10,10],[-154,187,6,9],[-193,120,5,9],[-159,53,6,9],[-89,21,6,9],
				[-94,-57,7,9],[-176,-79,8,9],[-202,-145,9,9],[-154,-206,12,9],
				[-83,-180,18,9],[-73,-97,24,9],[-59,-16,26,9],[-53,63,26,9],[-6,73,25,10]]
		3:
			d.name = "Kitepeak Ridge"
			d.item_rows = [.102,.368,.532,.883]
			d.boost_pads = [[.044,2],[.137,-3],[.326,3],[.485,-3],[.589,3],[.865,-3],[.937,3]]
			th.merge({"sky_top":Color("4b53bc"),"sky_mid":Color("a587ea"),"sky_horizon":Color("ffd0bc"),
				"clouds":.48,"sun_rot":Vector3(-24,30,0),"ambient":.68,"sun_energy":1.83,
				"sun_color":Color("ffe3b9"),"fog":Color("d3bfe8"),"fog_density":.00145,
				"road":Color("413b78"),"line":Color("fff3c2"),"road_cracks":.04,
				"barrier_a":Color("a13dab"),"barrier_b":Color("ffab3e")},true)
			# Two broad valleys separated by a tight climb to a second summit.
			line = [[0,0,37,10],[0,-101,44,10],[-44,-198,54,10],[-126,-228,61,10],[-217,-195,63,10],
				[-258,-92,56,10],[-262,36,44,11],[-250,157,31,11],[-195,245,23,10],[-119,237,22,9],
				[-95,155,29,9],[-155,73,35,9],[-170,-16,43,9],[-113,-65,49,9],
				[-67,1,53,9],[-50,104,56,9],[11,183,60,10],[113,224,62,10],[208,206,56,10],
				[257,113,47,11],[265,-14,34,11],[260,-139,22,11],[201,-228,15,10],[123,-207,15,9],
				[92,-131,19,9],[147,-51,23,9],[164,40,29,9],[104,101,33,9],[22,87,34,10]]
	d.control = []
	for p in line:
		var scale_xz := [0.89,1.0,1.0,0.875][i] as float
		d.control.append(Vector4(p[0]*scale_xz,p[1]*scale_xz,p[2],p[3]))
	return d
