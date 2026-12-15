extends RefCounted
## Metres from the line, span, peak height above the guide or depth of the pool.
## Air spans leave the sampled guide intact for rank, targeting, AI and map queries.
const LAYOUT := {
	"Honeybell Vale":[["dive",146,438,14],["jump",867,72,8],["glide",1333,146,17]],
	"Frostlight Palace":[["glide",426,224,22],["jump",1297,86,9],["glide",1672,196,19]],
	"Riviera Royale":[["cannon",240,112,25],["dive",576,318,14],["cannon",1164,182,26]],
	"Sunlion Sands":[["glide",525,182,20],["cannon",1335,114,24],["jump",1798,74,9]],
	"Citrus Quay":[["dive",225,347,12],["jump",1476,65,7]],
	"Clockwork Canyon":[["cannon",1250,122,22]],
	"Sugarpine Village":[["jump",692,72,8],["jump",1325,62,6]],
	"Moonbell Summit":[["glide",2017,174,16]],
	"Petalwind Downs":[["glide",1195,126,12]],
	"Emberkeep":[["jump",814,67,8],["cannon",1100,154,24]],
	"Aurora Station":[["glide",1580,137,14]],
	"Prism Overdrive":[["cannon",1136,145,23],["jump",1862,72,7]],
	"Coral Canopy":[["dive",185,620,16],["dive",1510,574,15]],
	"Sunstone Steps":[["jump",1477,80,9],["jump",1728,69,7]],
	"Lantern Hollow":[["dive",455,266,11],["glide",1627,115,12]],
	"Encore Avenue":[["cannon",1080,153,24]],
	"Skyport Express":[["cannon",584,174,27],["glide",1189,166,17],["cannon",1728,173,26]],
	"Fossil Falls":[["jump",306,71,7],["jump",874,89,10],["jump",1517,77,9],["jump",2170,104,11]],
	"Tideglass Ruins":[["dive",100,801,19],["jump",1156,78,7],["dive",1330,729,16]],
	"Brassrail Junction":[["jump",503,84,8],["cannon",1015,155,24],["jump",1653,80,9]],
	"Orchard Rapids":[["dive",190,386,14],["jump",900,72,7],["dive",1360,425,16]],
	"Nimbus Regatta":[["glide",430,244,21],["jump",1178,88,8],["glide",1651,300,24]],
	"Starforge Loop":[["cannon",531,167,26],["glide",1171,186,16],["cannon",1650,145,23]],
	"Kitepeak Ridge":[["glide",389,282,23],["jump",1379,79,9],["glide",1650,303,24]]
}
static func height(s: Array, t: float) -> float:
	var arc := 4.0*t*(1.0-t)
	if s[0]=="glide":
		arc *= 1.15-.4*t
	return arc*float(s[3])

static func depth(s: Array, at: float) -> float:
	var edge := minf(at-s[1],s[1]+s[2]-at)
	return lerpf(-2.,s[3],smoothstep(-5.,66.,edge))

static func target(s: Array, index: int) -> float:
	return (1. if (int(s[1])+index)%2==0 else -1.) * (4.5 if s[0]=="glide" else 2.8)

static func rings(s: Array) -> int:
	return 3 if s[0]=="glide" else (2 if s[0]=="cannon" else 0)


# The builder and future race logic can use the same lookup without changing TrackData.
var sections: Array
var depths := PackedFloat32Array()
var _air := PackedInt32Array()

func _init(layout: Array, sample_count: int) -> void:
	sections = layout
	depths.resize(sample_count)
	_air.resize(sample_count)
	for j in sections.size():
		var s: Array = sections[j]
		for i in range(s[1], s[1] + s[2]):
			if s[0] == "dive":
				depths[i] = maxf(0.0, depth(s, i))
			else:
				_air[i] = j + 1

func in_gap(i: int, margin := 0) -> bool:
	# No span wraps the grid. Margins used for roadside props are shorter than a span.
	var n := _air.size()
	return _air[posmod(i, n)] != 0 or (margin > 0 and (
		_air[posmod(i - margin, n)] != 0 or _air[posmod(i + margin, n)] != 0))

func launch_at(i: int) -> Array:
	var slot := _air[posmod(i, _air.size())]
	return sections[slot - 1] if slot else []
