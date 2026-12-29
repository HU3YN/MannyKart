extends RefCounted
## Keep the course IDs after Starway so old times stay attached to their races.
const NAMES := ["Aurelia Bay", "Moonpetal Lake"]
const BAY := [
	[0,0,12],[0,-143,19],[55,-237,33],[184,-238,38],[259,-139,32],
	[219,-55,28],[124,-53,21],[82,17,14],[146,83,9],[262,71,8],
	[301,144,9],[221,229,10],[81,265,14],[-55,229,22],[-198,234,30],
	[-261,157,34],[-219,72,38],[-240,-53,36],[-277,-166,28],
	[-195,-234,18],[-108,-198,14],[-91,-102,10],[-133,20,9],
	[-105,111,10],[-28,108,11]
]
const LAKE := [
	[0,0,9],[0,-127,6],[-50,-200,6],[-151,-224,6],[-211,-148,6],
	[-154,-74,6],[-84,-21,6],[-117,43,8],[-222,42,13],[-290,113,21],
	[-216,211,31],[-89,185,27],[-11,232,23],[75,199,17],[99,91,12],
	[197,69,10],[255,135,13],[322,93,16],[266,-18,20],[303,-142,25],
	[226,-238,36],[112,-196,31],[107,-96,26],[150,-34,22],
	[95,18,19],[34,128,16],[-30,102,12]
]

static func course(index: int) -> Dictionary:
	var day := index == 0
	var th := Themes.get_theme(0 if day else 3)
	var d := {"name":NAMES[index], "tour":index, "theme":th, "seed":4829 if day else 8137,
		"island_center":Vector2.ZERO, "island_radius":248. if day else 330., "hill_center":Vector2(30,151),
		"lagoon_center":Vector2(144,8) if day else Vector2(-336,-72), "lagoon_radius":120. if day else 40., "lighthouse":Vector2(-325,37),
		"control":[], "item_rows":[], "boost_pads":[]}
	for p in (BAY if day else LAKE):
		d.control.append(Vector4(p[0]*.91,p[1]*.91,p[2]*.78,10.75 if day else 10.2))
	th.road_cracks = .03
	if day:
		th.merge({"sunburst":true,"sky_top":Color("165bb6"),"sky_mid":Color("66a9eb"),"sky_horizon":Color("ffead4"),
			"sun_rot":Vector3(-33,-77,0),"sun_energy":1.38,"sun_color":Color("ffdbad"),"ambient":.53,
			"fog":Color("aec5ef"),"fog_density":.00086,"g1":Color("288872"),"g2":Color("9fc765"),
			"road":Color("807373"),"line":Color("fff7d9"),"barrier_a":Color("d89578"),"barrier_b":Color("ffdfbd")},true)
		d.crossings = [["glide",332,180,18],["jump",938,87,9],["cannon",1697,158,24]]
		d.item_rows = [.061,.249,.521,.812]
		d.boost_pads = [[.035,-3],[.296,3],[.45,-3],[.57,3],[.91,-3]]
	else:
		th.merge({"sky_top":Color("0e123e"),"sky_mid":Color("3e3b91"),"sky_horizon":Color("dc8ba5"),
			"skyline":false,"stars":1.,"clouds":.14,"ambient":.82,"sun_energy":1.22,"glow":.53,
			"fog":Color("58468c"),"fog_density":.0022,"road":Color("28274d"),"line":Color("ffdeaa"),
			"barrier_a":Color("57dacb"),"barrier_b":Color("fd8cac")},true)
		d.crossings = [["dive",172,415,14],["jump",1058,78,10],["glide",2060,198,19]]
		d.item_rows = [.045,.3,.538,.91]
		d.boost_pads = [[.086,3],[.237,-3],[.461,3],[.665,3],[.954,-3]]
	return d
