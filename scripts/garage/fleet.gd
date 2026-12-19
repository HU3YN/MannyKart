extends RefCounted
## IDs are saved in settings. Each model uses one of the original handling classes.
const MODELS := [
	{"id":"light", "name":"Buggy", "type":"Kart", "weight":"light"},
	{"id":"medium", "name":"Classic", "type":"Kart", "weight":"medium"},
	{"id":"heavy", "name":"Muscle", "type":"Kart", "weight":"heavy"},
	{"id":"pip", "name":"Pocket Pop", "type":"Microcar", "weight":"light"},
	{"id":"mistral", "name":"Mistral", "type":"Roadster", "weight":"medium"},
	{"id":"comet", "name":"Comet GP", "type":"Formula", "weight":"light"},
	{"id":"arrow", "name":"Nightfall", "type":"Supercar", "weight":"medium"},
	{"id":"jet", "name":"Stingray", "type":"Speedster", "weight":"light"},
	{"id":"rally", "name":"Switchback", "type":"Rally car", "weight":"medium"},
	{"id":"dune", "name":"Sandstorm", "type":"Desert racer", "weight":"medium"},
	{"id":"titan", "name":"Big Stomp", "type":"Monster truck", "weight":"heavy"},
	{"id":"rig", "name":"Long Haul", "type":"Semi truck", "weight":"heavy"},
	{"id":"sport", "name":"Vortex", "type":"Sport bike", "weight":"medium"},
	{"id":"cross", "name":"Wildcat", "type":"Dirt bike", "weight":"light"},
	{"id":"cruise", "name":"Outlaw", "type":"Chopper", "weight":"heavy"},
]
const RIMS := ["", "turbine", "deepdish", "spokes5", "six", "steel", "star", "flower", "leaf", "plain"]
const RIM_NAMES := ["Stock", "Turbo", "Dish", "Five", "Hex", "Steel", "Star", "Bloom", "Leaf", "Disc"]
const FINISHES := ["Gloss", "Satin", "Metallic", "Pearl"]

static func index(id: String) -> int:
	for i in MODELS.size():
		if MODELS[i].id == id:
			return i
	return -1

static func weight(id: String) -> String:
	var i := index(id)
	return MODELS[i].weight if i >= 0 else "medium"
