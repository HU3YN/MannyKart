extends "res://scripts/tracks/tour/sun_deck.gd"
## Each block faces the racing line. Leave the opposite bank open for the
## sea and group the repeating meshes by neighbourhood for distance culling.
## Start, end, town side, facade palette, spectator terrace centres.
const BLOCKS := [
	[232,325,1,0,[]],
	[524,662,1,1,[591,600]],
	[685,837,-1,2,[751,760]],
	[838,933,1,0,[]],
	[1037,1219,1,2,[1114,1123]],
	[1220,1396,1,0,[1302,1311]],
	[1396,1520,1,1,[]],
	[1520,1689,1,2,[1604,1613]],
	[1868,1996,1,0,[]],
	[2019,2170,1,1,[2064,2073]],
	[2170,2323,-1,0,[]],
	[2323,2504,1,2,[2441,2450]]
]
const STUCCO := ["e78a72","f2b97b","eb9784","ffc896","d96c61"]
const SHADES := ["097d79","bd4543","296579"]
var palms: Mesh
var blossom: Mesh
var fan_meshes: Array[Mesh] = []
var fans := ShaderMaterial.new()


func build(builder: TrackBuilder) -> void:
	super.build(builder)
	rng.seed = b.def.seed + 1109
	palms = _palm()
	blossom = _flowers()
	fans.shader = FANS
	for species in 3:
		fan_meshes.append(_fan(species))
	for crossing in b.def.crossings:
		_landing(crossing[1]+crossing[2])
		_flush_block()
	for block in BLOCKS:
		_district(block[0],block[1],block[2],block[3],block[4])
		_flush_block()


func _street(i: int, side: int, setback: float) -> Transform3D:
	var base := b._flat_frame(i)
	var edge := b.td.hw[i]+TrackData.SHOULDER
	var at := b.td.point_at(i,edge*side) + base.x*side*setback
	return Transform3D(base.rotated(Vector3.UP,PI) if side > 0 else base,at)


func _district(start: int, end: int, side: int, style: int, stands: Array) -> void:
	for i in stands:
		frame = _street(i,side,1.64)
		_terrace(i)
	# Wide corner lots frame the view through a bend. Reserve openings
	# by the gantries, the two edges of each flight and the cheering fans.
	for i in range(start+9,end-5,19):
		if b.spans.in_gap(i,14) or absf(b.td.curv[i]) > .031:
			continue
		if not stands.is_empty() and absf(i-stands[0]-4.5) < 19.:
			continue
		frame = _street(i,side,rng.randf_range(6.12,8.22))
		var rear := frame*Vector3(-11.,0.,0.)
		if b.track_dist_at(rear.x,rear.z) < 22.:
			continue
		_villa(style,rng.randi_range(1,3),i)
	for i in range(start+4,end,5):
		if b.spans.in_gap(i,5):
			continue
		var town := _street(i,side,1.16)
		var sea := _street(i,-side,1.14)
		var j := (i-start)/5
		if j%4 == 0:
			beds.append(sea.scaled_local(Vector3(1.25,1.54,1.92)).translated_local(Vector3(0,.53,0)))
		if j%7 == 3 or j%7 == 4:
			beds.append(town.scaled_local(Vector3(1.42,1.74,1.95)).translated_local(Vector3(0,.49,0)))
		if j%4 != 1 and j%11 != 0:
			continue
		if not stands.is_empty() and absf(i-stands[0]-4.5) < 11.:
			continue
		var base := sea if j%11 == 0 else town
		base.origin -= base.basis.x*1.22
		base.origin.y -= .69
		var size := rng.randf_range(.74,1.06)
		base.basis = base.basis.rotated(Vector3.UP,rng.randf_range(-1.55,1.55)).scaled(Vector3.ONE*size)
		trees.append(base)


func _flush_block() -> void:
	if not walls.is_empty():
		var street := b._add_mesh(walls.commit(),b._vmat(.82),"Riviera")
		street.visibility_range_end = 332.
		street.visibility_range_end_margin = 24.
	if not silk.is_empty():
		b._add_mesh(silk.commit(),b._vmat(.85,true),"Sunshades",false).visibility_range_end = 199.
	if not brass.is_empty():
		b._add_mesh(brass.commit(),b._vmat(.64),"GiltRails",false).visibility_range_end = 152.
	for species in 3:
		if groups[species].is_empty():
			continue
		var crowd := b._multi(fan_meshes[species],groups[species],shirts[species],fans,false,true)
		crowd.visibility_range_end = 98. if Game.graphics else 68.
		crowd.extra_cull_margin = .45
	if not trees.is_empty():
		var grove := b._multi(palms,trees,[],b._vmat(.78,true))
		grove.visibility_range_end = 225.
		grove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Game.graphics else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not beds.is_empty():
		b._multi(blossom,beds,[],b._vmat(.83,true),false).visibility_range_end = 114. if Game.graphics else 73.
	walls = MB.new()
	brass = MB.new()
	silk = MB.new()
	trees = []
	beds = []
	groups = [[],[],[]]
	shirts = [[],[],[]]


func _fan(kind: int) -> Mesh:
	# The camera sees these stands across the width of the road. Use the
	# smaller crowd mesh for the grid as well as the other neighbourhoods.
	var previous := compact
	compact = true
	var mesh := super._fan(kind)
	compact = previous
	return mesh


# Folded petals over a leafy core, with no alpha-tested cards.
func _flowers() -> Mesh:
	var m := MB.new()
	for j in 5:
		var at := Vector3(.09,.24+sin(j*2.)*.18,j*.49-.98)
		_oval(m,at,Vector3(.48,.49,.47),"296039" if j%2 else "294832")
		for k in 12:
			var a := k*2.4+j*.74
			var n := Vector3(.44+cos(a),rng.randf_range(-.74,1.),sin(a)).normalized()
			var p := at+n*.466
			var hue := Color(["da296d","ff62a1","ef2385","ffa2ad"][k%4]).srgb_to_linear()
			var axis := n.cross(Vector3.UP).normalized().rotated(n,a)*(.105+.044*cos(3.72*k+j))
			var tip := axis.cross(n)
			var v := m.add(p-axis,n,Vector2.ZERO,hue)
			m.add(p+tip*.71+axis*.42,n,Vector2.ZERO,hue.lightened(.19))
			m.add(p+axis,n,Vector2.ZERO,hue.darkened(.21))
			m.add(p-tip*.91+n*.068,n,Vector2.ZERO,hue)
			m.quad(v,v+1,v+2,v+3)
	return m.commit()


func _villa(style: int, floors: int, station: int) -> void:
	var color: String = STUCCO[(station+style)%STUCCO.size()]
	var shade: String = SHADES[style]
	var roof := 7.+floors*3.6
	# Continue the warm stone plinth down to the water on exposed cliffs.
	var foot := maxf(6.,frame.origin.y+2.)
	_box(walls,Vector3(-5.,(roof-foot)*.5,0),Vector3(10.,roof+foot,15.8),color)
	_box(walls,Vector3(-3.,-foot*.5,0),Vector3(13.4,foot+1.5,16.),"bc8260")
	_box(walls,Vector3(-3.,.7,0),Vector3(13.8,.34,16.4),CREAM)
	for k in 3:
		_box(walls,Vector3(-5.,roof-.4+.33*k,0),Vector3(10.54+.54*k,.36,16.24+.52*k),CREAM if k!=1 else STONE)
	_box(walls,Vector3(-5.,roof+.8,0),Vector3(9.9,.7,15.8),color)
	_box(walls,Vector3(-5.,roof+1.24,0),Vector3(10.4,.26,16.24),LINEN)
	for z in [-7.64,-2.55,2.55,7.64]:
		_box(walls,Vector3(.1,3.5,z),Vector3(.5,6.1,.56),CREAM)
		_box(walls,Vector3(.1,4.55,z),Vector3(.64,.34,.85),LINEN)
		_box(walls,Vector3(.14,1.6,z),Vector3(.65,1.47,.78),STONE)
	for z in [-5.1,0.,5.1]:
		_box(walls,Vector3(.035,2.68,z),Vector3(.17,3.8,4.45),INK)
		for j in 12:
			var angle := PI*(j+.5)/12.
			var radial := Vector3(0,sin(angle),cos(angle))
			var tilt := Basis(Vector3.RIGHT,-angle)
			var center := Vector3(.082,4.5,z)
			_box(walls,center+radial*1.105,Vector3(.14,.61,2.23),INK,tilt)
			_box(walls,center+radial*2.24,Vector3(.34,.64,.25),CREAM,tilt)
		for dz in [-1.42,0.,1.42]:
			_box(brass,Vector3(.16,2.79,z+dz),Vector3(.08,3.84,.1),GILT)
		# The curved stripe panels and valance use a single two-sided skin.
		for stripe in 11:
			var cloth := LINEN if stripe%2 else shade
			var edge := Vector3(.1,4.72,z+(stripe-5)*.44)
			for angle in [.16,.48,.93,1.52]:
				var next := edge+Vector3(cos(angle),-sin(angle),0)*(.32 if angle>1. else 1.)
				var span := Vector3.BACK*.221
				var n := frame.basis*Vector3(sin(angle),cos(angle),0)
				silk.flat_quad(frame*(edge-span),frame*(edge+span),frame*(next+span),frame*(next-span),n,Color(cloth).srgb_to_linear())
				edge = next
		beds.append(frame*Transform3D(Basis.from_scale(Vector3(1.,1.34,1.32)),Vector3(3.31,.94,z-1.)))
	for level in floors:
		var y := 6.91+level*3.6
		_box(walls,Vector3(-4.7,y,0),Vector3(11.87,.34,16.41),CREAM)
		_box(walls,Vector3(.99,y+.58,0),Vector3(.26,1.03,16.),color)
		_box(walls,Vector3(1.,y+1.12,0),Vector3(.37,.14,16.31),LINEN)
		for j in 5:
			var z := (j-2)*3.
			_box(walls,Vector3(.048,y+1.69,z),Vector3(.23,2.67,1.83),INK)
			for d in [-1,1]:
				_box(walls,Vector3(.16,y+1.7,z+1.19*d),Vector3(.14,2.66,.43),shade)
		for side in [-1,1]:
			for j in 3:
				_box(walls,Vector3(-2.-3.*j,y+1.7,side*7.92),Vector3(1.75,2.4,.16),INK)
		if level == 0:
			for j in 4:
				beds.append(frame*Transform3D(Basis.from_scale(Vector3(1.45,1.8,1.46)),Vector3(1.17,y+1.13,4.*j-6.)))
	_harbour_side(floors,foot,shade)
	# A curved glass stair tower breaks the roofline at alternating corners.
	if station%3 != 0:
		_bay_window(roof,5.3 if station%2 else -5.3)


# The cannon and glider see the reverse of each block. Keep these details
# single-sided and batched with the same street as the shopfronts.
func _harbour_side(floors: int, foot: float, shade: String) -> void:
	var back := frame*Transform3D(Basis(Vector3.UP,PI),Vector3(-10.,0.,0.))
	for level in floors:
		var y := 8.61+level*3.6
		for j in 5:
			var z := (j-2)*3.
			_panel(back,Vector3(.04,y,z),1.68,2.48,CREAM)
			_panel(back,Vector3(.085,y,z),1.38,2.21,INK)
			for d in [-1,1]:
				_panel(back,Vector3(.07,y,z+.99*d),.35,2.38,shade)
	for face in [back,
			frame*Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(-5.,0.,7.9)),
			frame*Transform3D(Basis(Vector3.UP,PI*.5),Vector3(-5.,0.,-7.9))]:
		var count := 4 if face == back else 3
		var span := 3.9 if face == back else 3.23
		for k in count:
			# A lower arcade supports the promenade over the water.
			var z := (k-(count-1)*.5)*span
			_arch(face,Vector3(.07,4.45,z),span*.37,3.39,INK)
			if foot > 8.:
				_arch(face,Vector3(.19,-3.67,z),span*.408,foot-4.25,"624743")


func _panel(face: Transform3D, at: Vector3, width: float, height: float, tint: String) -> void:
	var p := face*at
	var u := face.basis.z*width*.5
	var v := face.basis.y*height*.5
	walls.flat_quad(p-u-v,p+u-v,p+u+v,p-u+v,face.basis.x,Color(tint).srgb_to_linear())


func _arch(face: Transform3D, spring: Vector3, radius: float, drop: float, tint: String) -> void:
	_panel(face,spring-Vector3.UP*drop*.5,radius*2.,drop,tint)
	var p := face*spring
	var n := face.basis.x
	var hub := walls.add(p,n,Vector2.ZERO,Color(tint).srgb_to_linear())
	for j in 7:
		var dir := face.basis*Vector3(0,sin(j*PI/6.),cos(j*PI/6.))
		var inner := walls.add(p+dir*radius,n,Vector2.ZERO,Color(tint).srgb_to_linear())
		var rim := walls.add(p+dir*(radius+.24),n,Vector2.ZERO,Color(CREAM).srgb_to_linear())
		if j > 0:
			walls.tri(hub,inner-2,inner)
			walls.quad(inner-2,inner,rim,rim-2)


func _bay_window(roof: float, z: float) -> void:
	var center := Vector3(-.07,0,z)
	for j in 12:
		var angle := PI*((j+.5)/12.-.5)
		var tilt := Basis(Vector3.UP,-angle)
		var radial := tilt.x
		_box(walls,center+radial*2.05+Vector3.UP*((roof+8.)*.5),Vector3(.14,roof-6.,.56),"366175")
		_box(brass,center+radial*2.15+Vector3.UP*((roof+8.)*.5),Vector3(.12,roof-6.,.064),GILT)
		for h in [6.74,7.97,roof,roof+1.43,roof+1.88]:
			_box(walls,center+radial*1.21+Vector3.UP*h,Vector3(2.42,.32,.65),CREAM if h!=7.97 else STONE)
	_box(walls,center+Vector3.UP*(roof+1.16),Vector3(1.,2.52,4.27),STONE)


# Bank the stone facing with the landing deck. The top edge stays below
# the coloured crossing marker, even at the outside of a banked bend.
func _landing(i: int) -> void:
	frame = Transform3D(b.td.basis_at(i), b.td.pts[i])
	var height := frame.origin.y + 9.
	var top := -1.4
	_box(walls,Vector3(0,top-height*.5,.73),Vector3(33.,height,2.4),"b98872")
	for x in [-12.,-6.,0.,6.,12.]:
		var spring := -5.
		_box(walls,Vector3(x,spring-height*.5,2.),Vector3(4.93,height,.41),"584452")
		for j in 14:
			var a := PI*(j+.5)/14.
			var axis := Vector3(cos(a),sin(a),0)
			var center := Vector3(x,spring,2.)
			var tilt := Basis(Vector3.BACK,a)
			_box(walls,center+axis*1.24,Vector3(2.5,.57,.4),"584452",tilt)
			_box(walls,center+axis*2.66,Vector3(.46,.612,1.06),CREAM if j%2 else "edbd91",tilt)
	for x in [-15.,-9.,-3.,3.,9.,15.]:
		_box(walls,Vector3(x,-5.-height*.5,2.16),Vector3(1.05,height,1.16),"dcb18e")
		# The flared foot slopes into the rock, hiding the join at the base.
		_box(walls,Vector3(x,-6.31-height*.5,2.4),Vector3(1.34,height,1.4),"b88467",Basis(Vector3.RIGHT,-.035))
		_box(walls,Vector3(x,-6.22,2.35),Vector3(1.47,.31,1.59),CREAM)
		_box(walls,Vector3(x,-5.,2.24),Vector3(1.42,.49,1.32),LINEN)
		_box(walls,Vector3(x,-5.36,2.23),Vector3(1.29,.2,1.19),STONE)
		var basket := frame*Transform3D(Basis(Vector3.UP,-PI*.5).scaled_local(Vector3(1.31,1.62,1.5)),Vector3(x,-2.46,2.74))
		beds.append(basket)
	_box(walls,Vector3(0,-1.62,1.3),Vector3(33.45,.56,3.3),LINEN)
