extends RefCounted
## Additional Starway Cup races. Keep the earlier destinations and record keys stable.
const NAMES := ["Koi Gardens", "Orbit Arcade"]

static func course(index: int) -> Dictionary:
	var garden := index == 0
	var theme := Themes.get_theme(0 if garden else 3)
	var d := {"name": NAMES[index], "theme": theme, "seed": 4173 if garden else 6017,
		"finale": index, "island_center": Vector2.ZERO, "island_radius": 387.,
		"lagoon_center": Vector2(-337,-90), "lagoon_radius": 38.,
		"hill_center": Vector2(14,92), "lighthouse": Vector2(-327,64)}
	var line: Array
	if garden:
		# Two garden ponds linked by a long underwater sweep and a high return ridge.
		line = [[0,0,10],[0,-105,7],[62,-172,5],[157,-171,5],[234,-92,5],[205,17,5],
			[119,44,6],[80,-26,9],[38,33,14],[96,110,17],[183,152,21],[161,229,24],
			[54,252,30],[-76,214,31],[-171,161,24],[-255,51,17],[-227,-76,14],
			[-159,-186,20],[-63,-159,22],[-84,-56,19],[-133,18,15],[-72,99,13],[0,76,11]]
		theme.merge({"sky_top":Color("237ab7"), "sky_mid":Color("6edbd8"), "sky_horizon":Color("ffd4a1"),
			"sun_energy":1.48,"sun_rot":Vector3(-36,-27,0),"sun_color":Color("ffedd3"),"ambient":.68,
			"fog":Color("ffdda9"),"fog_density":.0016,"road":Color("715366"),"g1":Color("178666"),
			"g2":Color("aec85c"),"line":Color("fff0c9"),"barrier_a":Color("e24639"),"barrier_b":Color("fff6dc")},true)
		d.crossings = [["dive",238,350,14],["jump",841,74,9],["glide",1290,168,17]]
	else:
		# A pinball plunger straight, outer orbit and a pair of linked slaloms.
		line = [[0,0,22],[0,-136,28],[-62,-232,32],[-195,-220,27],[-273,-90,18],
			[-250,69,11],[-186,180,14],[-100,155,20],[-110,42,26],[-172,-37,28],
			[-121,-117,25],[-63,-48,21],[-40,103,16],[44,215,11],[207,227,13],
			[278,123,19],[201,53,25],[120,78,28],[89,-7,27],[180,-66,21],[251,-166,16],
			[160,-224,14],[73,-156,15],[52,-49,17],[48,69,21],[-4,86,22]]
		theme.merge({"sky_top":Color("080e3f"),"sky_mid":Color("362376"),"sky_horizon":Color("c43f90"),
			"skyline":false,"stars":1.,"clouds":.05,"ambient":.85,"sun_energy":1.25,"glow":.65,
			"fog":Color("6239aa"),"fog_density":.0024,"road":Color("202054"),"line":Color("ffda5b"),
			"barrier_a":Color("39edef"),"barrier_b":Color("ff4083")},true)
		d.crossings = [["cannon",231,153,26],["glide",708,184,18],["jump",1321,72,9],["cannon",1740,158,25]]
	theme.road_cracks = .05
	d.control = []
	var scale_xz := 1.0 if garden else .84
	for p in line:
		d.control.append(Vector4(p[0]*scale_xz,p[1]*scale_xz,p[2],10.5))
	d.item_rows = [.066,.267,.467,.862]
	d.boost_pads = [[.049,-3],[.407,3],[.489,-3],[.775,3],[.921,-3]]
	return d
