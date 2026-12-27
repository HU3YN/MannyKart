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
	preload("res://scripts/tracks/race_day/landmarks.gd").new().scatter(b,lots)
	if b.th.scenery == "tropical" and not night:
		_seafront()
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


# Low colonnades around the outside of bends, with open views on the
# waterfront side. Local +X faces the asphalt. Keep the racing line and
# takeoff/landing corridors free of scenery even on stacked sections.
func _seafront() -> void:
	var td := b.td
	var palms: Array[Transform3D] = []
	var arcades: Array[Transform3D] = []
	var drapes: Array[Transform3D] = []
	var tints: Array[Color] = []
	var avenue: bool = b.def.get("name","") == "Sunset Lagoon"
	var spacing := 108 if avenue else 156
	# Cluster flowers at the grid without planting trees inside the pit lane.
	for station in range(-80,104,9):
		var i := td.widx(station)
		for side: float in [-1.,1.]:
			var barrier := td.hw[i]+TrackData.SHOULDER
			var base := td.point_at(i,side*(barrier+1.12))
			var facing := b._flat_frame(i).rotated(Vector3.UP,PI if side>0. else 0.)
			if absf(base.y-b.height_at(base.x,base.z))<1.2:
				if station<0 or side>0.:
					drapes.append(Transform3D(facing,base))
				if (station<0 or station>80) and (i/9)%2==0:
					palms.append(Transform3D(facing.scaled(Vector3.ONE*.81),base-Vector3.UP*.64))
	for start in range(119,td.n-82,spacing):
		var outside := -1. if td.fwd[start-23].dot(td.right[start+23]) > 0. else 1.
		for j in range(0,8):
			var i := start+j*8
			var edge := td.hw[i]+TrackData.SHOULDER
			var basis := b._flat_frame(i)
			for side: float in [-1.,1.]:
				if j%2 == 0 and (side == outside or j%4 == 0):
					var at := td.point_at(i,(edge+2.6)*side)
					var h := b.height_at(at.x,at.z)
					if h > .15 and absf(h-at.y)<2.3 and b.track_dist_at(at.x,at.z)>edge-.4:
						at.y = h-.36
						var size := rng.randf_range(.64,.91)
						var turn := Basis(Vector3.UP,rng.randf_range(-1.1,1.1)+(PI if side>0. else 0.))
						palms.append(Transform3D(basis*turn.scaled(Vector3.ONE*size),at))
			if absf(td.curv[i])>.033:
				continue
			var facing := basis.rotated(Vector3.UP,PI if outside>0. else 0.)
			if j in [1,3,5]:
				var foundation := td.point_at(i,(edge+7.4)*outside)
				var floor_y := b.height_at(foundation.x,foundation.z)
				var rear := foundation-facing.x*7.5
				if floor_y<.3 or absf(floor_y-foundation.y)>2.9 or b.track_dist_at(rear.x,rear.z)<edge+6. or b.track_dist_at(foundation.x,foundation.z)<edge+3.:
					continue
				foundation.y = floor_y
				arcades.append(Transform3D(facing,foundation))
				tints.append([Color.WHITE,Color("ffcfba"),Color("ffe2b8")][(start/spacing)%3])
			else:
				var ledge := td.point_at(i,(edge+1.15)*outside)
				if absf(ledge.y-b.height_at(ledge.x,ledge.z))<.92:
					drapes.append(Transform3D(facing,ledge))
	frame = Transform3D.IDENTITY
	# These compact batches are culled separately, so distant fronds
	# and flowers don't stay in the draw list for the entire circuit.
	var canvas := b._vmat(.78,true)
	if not palms.is_empty():
		var palm := _palm()
		for j in range(0,palms.size(),10):
			var row := b._multi(palm,palms.slice(j,j+10),[],canvas)
			row.visibility_range_end = 212.
			if Game.graphics > 0:
				row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not arcades.is_empty():
		var arcade := _arcade()
		for j in range(0,arcades.size(),6):
			var row := b._multi(arcade,arcades.slice(j,j+6),tints.slice(j,j+6),canvas)
			row.visibility_range_end = 259.
			if Game.graphics > 0:
				row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not drapes.is_empty():
		var pavilion := _balustrade()
		for j in range(0,drapes.size(),6):
			b._multi(pavilion,drapes.slice(j,j+6),[],canvas,false).visibility_range_end=144.


func _balustrade() -> Mesh:
	var m := MB.new()
	_box(m,Vector3(-.44,.5,0.),Vector3(1.1,2.1,7.5),STONE)
	for z in [-3.62,0.,3.62]:
		_box(m,Vector3(0,1.75,z),Vector3(.19,1.25,.16),GILT)
		_oval(m,Vector3(0.,2.41,z),Vector3(.16,.18,.16),GILT)
	for h in [1.69,2.23]:
		_box(m,Vector3(0.,h,0.),Vector3(.16,.11,7.4),GILT)
	silk = m
	for z in [-1.8,1.8]:
		_swag(z)
	for j in 11:
		var z := j*.68-3.4
		var center := Vector3(.03,1.28+.16*cos(z*2.),z)
		_oval(m,center,Vector3(.52,.41,.57),"1d6140")
		for k in 2:
			var tip := center+Vector3(.39,.15+.21*sin(k*2.4+j),.34*(k-.5))
			_oval(m,tip,Vector3(.22,.23,.26),["df2460","ff7999","af1a52"][(k+j)%3])
	return m.commit()


func _arcade() -> Mesh:
	var m := MB.new()
	_box(m,Vector3(-4.,2.,0.),Vector3(7.,15.,15.8),"e99770")
	for y in [4.78,9.44]:
		_box(m,Vector3(-3.6,y,0.),Vector3(8.75,.51,16.09),CREAM)
		_box(m,Vector3(-3.6,y+.28,0.),Vector3(8.89,.12,16.18),GILT)
	for z in [-6.,-2.,2.,6.]:
		# Recessed arched windows, shutters, striped awnings and terraces.
		for h in [0.,4.74]:
			var base := Vector3(-.36,h,z)
			_box(m,base+Vector3(0.,1.29,0.),Vector3(.35,3.52,2.9),INK)
			# A continuous stone arch replaces individual wedge boxes.
			var mid := base+Vector3(.19,3.,0.)
			var cream := Color(LINEN).srgb_to_linear()
			var shade := Color(INK).srgb_to_linear()
			var hub := m.add(mid,Vector3.RIGHT,Vector2.ZERO,shade)
			for j in 13:
				var a := PI*j/12.
				var radial := Vector3(0,sin(a),cos(a))
				var edge := m.add(mid+radial*1.46,Vector3.RIGHT,Vector2.ZERO,shade)
				m.add(mid+radial*1.45,Vector3.RIGHT,Vector2.ZERO,cream)
				m.add(mid+radial*1.69,Vector3.RIGHT,Vector2.ZERO,cream)
				if j:
					m.tri(hub,edge-3,edge)
					m.quad(edge-2,edge-1,edge+2,edge+1)
			_box(m,base+Vector3(.21,2.21,0.),Vector3(.12,.12,2.9),GILT)
			_box(m,base+Vector3(.21,2.3,0.),Vector3(.13,4.02,.11),GILT)
		for j in 9:
			var color := LINEN if j%2 else JADE
			_box(m,Vector3(.42,3.81,z+(j-4)*.398),Vector3(2.14,.15,.4),color,Basis(Vector3.BACK,-.35))
			_box(m,Vector3(1.39,3.31,z+(j-4)*.398),Vector3(.11,.38,.4),color)
		for j in 4:
			_oval(m,Vector3(.67,5.59+.15*sin(j*3.1),z-1.42+j*.94),Vector3(.48,.46,.65),"de477a" if j%3 else "236044")
	for z in [-7.96,-4.,0.,4.,7.96]:
		_box(m,Vector3(.01,2.42,z),Vector3(.84,14.,.52),CREAM)
		_box(m,Vector3(.06,9.89,z),Vector3(1.12,1.,.87),LINEN)
		_box(m,Vector3(.46,6.98,z),Vector3(.14,3.01,.2),STONE)
	_box(m,Vector3(.63,5.93,0.),Vector3(.13,.11,16.),GILT)
	_box(m,Vector3(-.17,10.08,0.),Vector3(.94,.43,16.1),CORAL)
	return m.commit()
