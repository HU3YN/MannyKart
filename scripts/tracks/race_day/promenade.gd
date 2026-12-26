extends "res://scripts/tracks/tour/sun_deck.gd"
## Towns follow the land outside the circuit. Keep the same clearances around
## bridges and other stretches of road, including stretches at another height.
var lots: Array[Vector3] = []
var snow := false
var night := false
var desert := false
var lamps := MB.new()

func build(builder: TrackBuilder) -> void:
	b = builder
	if b.heights.is_empty() or b.def.has("starway"):
		return
	snow = b.th.scenery == "snow"
	night = b.th.stars > .4
	desert = b.th.scenery == "canyon"
	rng.seed = int(b.def.get("seed",1)) + 7601
	var td := b.td
	compact = true
	var inns: Array[Transform3D] = []
	var villas: Array[Transform3D] = []
	var tints: Array[Color] = []
	# Leave the pits and sign gantries open. Use a small cluster on the
	# outside of selected corners, where the chase camera looks through the bend.
	for i in range(128,td.n-80,116):
		var turn := td.fwd[i-39].dot(td.right[i+39])
		var side := signf(turn) if absf(turn)>.065 else (1. if rng.randf()>.5 else -1.)
		for k in 4:
			var station := i + k*17
			var offset := rng.randf_range(36.,59.) + (15. if k%2 else 0.)
			var basis := b._flat_frame(station)
			var p := td.pts[station] + basis.x*offset*side
			p.y = b.height_at(p.x,p.z)
			if p.y < .45 or p.y < td.pts[station].y-11. or p.y>td.pts[station].y+19.:
				continue
			if b.slope_at(p.x,p.z)<.72 or b.track_dist_at(p.x,p.z)<26. or _occupied(p):
				continue
			lots.append(p)
			var yaw := rng.randf_range(-.27,.27)+(PI if side>0. else 0.)
			var size := rng.randf_range(.78,1.06)
			var xf := Transform3D(basis.rotated(Vector3.UP,yaw).scaled(Vector3.ONE*size),p)
			if k == 0:
				inns.append(xf)
			else:
				villas.append(xf)
				tints.append([Color.WHITE,Color(.98,.69,.51),Color(.73,.89,1.)][rng.randi()%3])
			if not snow and not desert:
				for d in [-1.,1.]:
					var at := xf * Vector3(1.,0.,d*7.35)
					at.y=b.height_at(at.x,at.z)
					if at.y>.25 and b.track_dist_at(at.x,at.z)>19.:
						trees.append(Transform3D(Basis.from_scale(Vector3(1.,rng.randf_range(.74,1.19),1.)),at))
		if lots.size()>=34:
			break
	_borders()
	if not villas.is_empty():
		_row(villas,tints,2)
	if not inns.is_empty():
		_row(inns,[],4)
	if not trees.is_empty():
		var topiary := MB.new()
		_oval(topiary,Vector3(0,1.,0),Vector3(.35,3.4,.35),"67432e")
		_oval(topiary,Vector3(0,6.,0),Vector3(1.37,5.6,1.47),"225749",0.,0.,10)
		_oval(topiary,Vector3(-.1,9.,.12),Vector3(.95,4.7,.92),"407847")
		b._multi(topiary.commit(),trees,[],b._vmat(.82)).visibility_range_end = 264.

func _occupied(p: Vector3) -> bool:
	for q in lots:
		if Vector2(p.x-q.x,p.z-q.z).length_squared()<310.:
			return true
	return false

func _row(xforms: Array, tints: Array, floors: int) -> void:
	var house := MB.new()
	lamps = MB.new()
	var eave := floors*3.58 + .82
	var plaster := "eda96e" if desert else ("a15844" if snow else ("32446b" if night else "ffdeac"))
	var tile := "eff8ff" if snow else ("902f4c" if night else "c55738")
	var trim := "ecb272" if not night else "c785ad"
	_box(house,Vector3(0,eave*.5-3.,0),Vector3(9.,eave+6.,12.),plaster)
	_box(house,Vector3(0,eave-.08,0),Vector3(9.7,.47,12.6),CREAM)
	_box(house,Vector3(0,eave+.19,0),Vector3(9.9,.22,12.9),tile)
	var pitch := .52 if snow else .26
	for sign_x in [-1.,1.]:
		if not desert:
			_box(house,Vector3(sign_x*2.44,eave+.33+2.44*tan(pitch),0),
					Vector3(5.03/cos(pitch),.35,12.85),tile,Basis(Vector3.BACK,-pitch*sign_x))
		else:
			_box(house,Vector3(sign_x*4.4,eave+.48,0),Vector3(.26,.59,12.),plaster)
		for side in [-1.,1.]:
			_box(house,Vector3(sign_x*4.4,eave*.5,side*5.96),Vector3(.5,eave,.44),trim)
	_box(house,Vector3(-1.6,eave+1.,3.),Vector3(1.29,4.5,1.14),plaster)
	_box(house,Vector3(-1.6,eave+3.25,3.),Vector3(1.49,.4,1.38),tile)
	for floor_idx in floors:
		var y := 2.15+floor_idx*3.58
		_box(house,Vector3(4.61,y-1.44,0),Vector3(.43,.3,12.4),CREAM)
		for z in [-4.,0.,4.]:
			_box(house,Vector3(4.51,y,z),Vector3(.25,2.64,1.99),CREAM)
			_box(lamps,Vector3(4.66,y,z),Vector3(.14,2.33,1.57),"ffc575" if night else "244458")
			_box(house,Vector3(4.75,y+.46,z),Vector3(.1,.12,1.78),trim)
			for d in [-1.,1.]:
				_box(house,Vector3(4.66,y,z+d*1.33),Vector3(.24,2.52,.68),"23686b" if not snow else "633927")
			_box(house,Vector3(4.94,y-1.1,z),Vector3(1.05,.27,2.86),CREAM)
			_box(house,Vector3(5.18,y-.89,z),Vector3(.55,.41,2.63),"bc4672" if not snow else "dcecff")
	var block := b._multi(house.commit(),xforms,tints,b._vmat(.76))
	block.visibility_range_end = 330.
	var glass := b._vmat(.36).duplicate() as StandardMaterial3D
	if night:
		glass.emission_enabled = true
		glass.emission = Color("ffac5d")
		glass.emission_energy_multiplier = .84
	b._multi(lamps.commit(),xforms,[],glass,false).visibility_range_end = 332.


# Trios of planters along dry verges. Orient the flowers towards the track
# and sample the ground at both ends to keep them clear of drops and bridges.
func _borders() -> void:
	var td := b.td
	var planters: Array[Transform3D] = []
	for station in range(82,td.n-60,69):
		var side := -1. if (station/69)%2 else 1.
		for j in 3:
			var i := station+j*4
			var basis := b._flat_frame(i)
			var p := td.pts[i]+basis.x*side*(td.hw[i]+TrackData.SHOULDER+2.52)
			var h := b.height_at(p.x,p.z)
			if absf(h-p.y)>.67 or h<.3 or b.slope_at(p.x,p.z)<.93:
				continue
			if b.track_dist_at(p.x,p.z)<td.hw[i]+TrackData.SHOULDER-.6:
				continue
			p.y = h
			planters.append(Transform3D(basis.rotated(Vector3.UP,PI if side>0. else 0.),p))
	if planters.is_empty():
		return
	var m := MB.new()
	frame = Transform3D.IDENTITY
	_box(m,Vector3(0,.35,0),Vector3(1.18,1.64,3.8),"a65843" if not night else "213052")
	_box(m,Vector3(0,1.16,0),Vector3(1.31,.17,3.92),CREAM)
	for j in 9:
		var z := (j-4)*.41
		var at := Vector3(.08,1.39+rng.randf_range(-.07,.14),z)
		_oval(m,at,Vector3(.68,.51,.54),"185046" if j%2 else "487442")
		_oval(m,at+Vector3(.37,.21,0),Vector3(.44,.29,.37),
			"f1f7ff" if snow else ("ffbe44" if desert else ("e74798" if j%2 else "c32155")))
	b._multi(m.commit(),planters,[],b._vmat(.81),false).visibility_range_end=123.
