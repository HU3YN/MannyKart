extends RefCounted
## World coordinates are (east, south). Each district owns a third of the circuit.
const NAMES := ["Honeybell Vale", "Frostlight Palace", "Riviera Royale"]
const ROAD := [[0,310],[95,310],[182,279],[238,207],[194,124],[207,70],
	[325,31],[361,-45],[310,-117],[212,-129],[150,-200],[102,-321],
	[-9,-354],[-91,-297],[-133,-204],[-235,-195],[-334,-128],[-344,-31],
	[-241,28],[-219,95],[-280,175],[-263,257],[-166,310],[-80,310]]
const SPOKES := [1,7,12,17,21]
const SEED := 50327
const RADIUS := 446.
const TARGETS := [Vector2(0,0),Vector2(57,186),Vector2(211,-26),Vector2(-6,-217),
	Vector2(-178,-16),Vector2(-167,163),Vector2(170,284),Vector2(318,29),
	Vector2(125,-270),Vector2(-224,-195),Vector2(-267,157),Vector2(-77,310)]

static func point(i:int) -> Vector2:
	return Vector2(ROAD[i][0], ROAD[i][1])

static func ground(p:Vector2) -> float:
	var peak := exp(-p.distance_squared_to(Vector2(0,-310))/57000.)
	return 5. + peak*31. + 3.4*sin(p.x*.012)*sin(p.y*.019)

static func normal(p:Vector2) -> Vector3:
	return Vector3(ground(p-Vector2.RIGHT)-ground(p+Vector2.RIGHT),2.,
		ground(p-Vector2.DOWN)-ground(p+Vector2.DOWN)).normalized()

static func course(open := false) -> Dictionary:
	var th := Themes.get_theme(0).duplicate(true)
	th.merge({"sky_top":Color("235bc4"),"sky_mid":Color("5ec5ff"),"sky_horizon":Color("ffdeb2"),
		"sun_rot":Vector3(-47,36,0),"sun_energy":1.37,"ambient":.72,"fog":Color("b8d9f8"),
		"fog_density":.00165,"barrier_a":Color("fff5dd"),"barrier_b":Color("1ea9ab"),
		"road":Color("655866"),"clouds":.36},true)
	var control := []
	for j in ROAD.size():
		var p := point(j)
		control.append(Vector4(p.x,p.y,ground(p),11.))
	return {"name":"Starway Rally","theme":th,"seed":SEED,"control":control,"explore":open,
		"crossings":[] if open else [["jump",310,68,10],["glide",916,171,22],["cannon",1648,143,27]],
		"item_rows":[] if open else [.045,.226,.365,.536,.663,.820,.935],
		"boost_pads":[[.091,-4],[.091,4],[.278,0],[.503,5],[.58,-4],[.633,2],[.86,-4],[.86,5]]}

## In the open variant the kerbs follow the terrain instead of using racing camber.
static func fit_open(td: TrackData) -> void:
	for j in td.n:
		var p := Vector2(td.pts[j].x,td.pts[j].z)
		td.pts[j].y = ground(p)
		td.up[j] = normal(p)
		td.fwd[j] = td.fwd[j].slide(td.up[j]).normalized()
		td.right[j] = td.fwd[j].cross(td.up[j]).normalized()
		td.bank[j] = 0.
