extends "res://scripts/tracks/tour/sun_deck.gd"
## Mid-distance landmarks. One instanced silhouette and one accent material
## per district. Stay outside every road footprint, including overpasses.
var sites: Array[Vector3] = []
var accents := MB.new()
var night := false

func scatter(builder: TrackBuilder, reserved: Array[Vector3]) -> void:
	b = builder
	if b.heights.is_empty() or b.def.has("starway"):
		return
	rng.seed = int(b.def.get("seed",1)) + 41573
	var kind: String = b.th.scenery
	night = kind == "night"
	var wide := night or kind == "canyon"
	var radius := 11. if wide else 5.
	var places: Array[Transform3D] = []
	var colors: Array[Color] = []
	var td := b.td
	var spacing := 74 if wide else 43
	if Game.graphics == 0:
		spacing = int(spacing * 1.55)
	for i in range(78,td.n-55,spacing):
		var turn := td.fwd[i-30].dot(td.right[i+30])
		var outside := signf(turn) if absf(turn) > .08 else (1. if rng.randf() > .5 else -1.)
		for j in 2:
			var side := outside if j==0 else -outside
			var axis := b._flat_frame(i)
			var distance := rng.randf_range(36.,59.) if wide else rng.randf_range(23.,36.)
			var pos := td.pts[i] + axis.x * side * distance
			pos.y = b.height_at(pos.x,pos.z)
			if pos.y < .55 or absf(pos.y-td.pts[i].y)>13. or b.slope_at(pos.x,pos.z)<.84:
				continue
			if b.track_dist_at(pos.x,pos.z) < 17. + radius:
				continue
			if _near(pos,reserved,radius+9.) or _near(pos,sites,2.*radius):
				continue
			sites.append(pos)
			var scale_y := rng.randf_range(.66,1.45)
			var yaw := (PI if side>0. else 0.) + rng.randf_range(-.31,.31)
			places.append(Transform3D(axis.rotated(Vector3.UP,yaw).scaled_local(Vector3(1,scale_y,1)),pos))
			colors.append(Color.WHITE.lerp(Color(.74,.84,.98),rng.randf()))
	if places.is_empty():
		return
	match kind:
		"snow": _fir_grove()
		"canyon": _butte()
		"night": _hotel()
		_: _orchard()
	var block := b._multi(walls.commit(),places,colors,b._vmat(.82),not night)
	block.name = "District"
	block.visibility_range_end = 355. if wide else 226.
	if not accents.is_empty():
		var trim := b._vmat(.46).duplicate() as StandardMaterial3D
		if night:
			trim.emission_enabled = true
			trim.emission = Color("ffbc83")
			trim.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			trim.emission_energy_multiplier = 1.36
		b._multi(accents.commit(),places,[],trim,false).visibility_range_end=block.visibility_range_end

func _near(at: Vector3, points: Array[Vector3], gap: float) -> bool:
	for pt in points:
		if Vector2(at.x-pt.x,at.z-pt.z).length_squared() < gap*gap:
			return true
	return false

# Elliptical profiles. The same irregular rim follows every layer, so strata
# line up and the snow hangs over the darker tier of branches beneath it.
func _profile(at: Vector3, size: Vector3, rows: Array, palette: Array, teeth := 0.) -> void:
	const N := 16
	var start := walls.v.size()
	for j in rows.size():
		var c := Color(palette[j]).srgb_to_linear()
		for k in N:
			var a := TAU*k/N
			var dir := Vector3(cos(a),0,sin(a))
			var amount := .94+.07*sin(3.*a+.38)+.042*cos(5.*a)
			var tooth: float = teeth * float(k%2) * rows[j].x
			var point: Vector3 = dir*(rows[j].x*amount-tooth) + Vector3.UP*(rows[j].y+tooth*.18)
			var normal: Vector3 = (dir + Vector3.UP * rows[j].z).normalized()
			walls.add(at+size*point,(normal/size).normalized(),Vector2.ZERO,c)
		if j>0:
			for k in N:
				var a := start + (j-1)*N+k
				var next := start + (j-1)*N+(k+1)%N
				walls.quad(a,next,next+N,a+N)

func _fir_grove() -> void:
	for d in [-1,0,1]:
		var pos := Vector3(absf(d)*1.91,0.,d*2.64)
		var h: float = 1. if d==0 else (.59 if d>0 else .78)
		_box(walls,pos+Vector3.UP,Vector3(.48,7.,.48),"523644")
		for j in 4:
			var width := (2.98-.46*j)*h
			_profile(pos+Vector3.UP*(1.+j*2.14)*h,Vector3(width,h*4.34,width),
				[Vector3(.05,0,-1),Vector3(1,.03,.2),Vector3(.93,.12,.67),Vector3(.83,.16,.71),Vector3(0,1,1)],
				["132941","164046","2d6b72","a8c9e5","fffbec"],.21)

func _butte() -> void:
	for d in [-1,0,1]:
		var h: float = 19.5 if d==0 else (12. if d>0 else 8.6)
		var w := 6.2 if d==0 else 3.7
		_profile(Vector3(absf(d)*3.,-5.,d*5.44),Vector3(w,h+5.,w),
			[Vector3(1.25,0,0),Vector3(.93,.38,.16),Vector3(.75,.44,.85),
			Vector3(.76,.46,0),Vector3(.62,.72,.15),Vector3(.48,.76,1.),
			Vector3(.55,.78,-.2),Vector3(.52,.93,.15),Vector3(.45,.98,1.),Vector3(0,1.,3.)],
			["803731","b04c30","ffa35c","913325","da6438","ffae66","96352d","d87342","ffc581","ffdc88"])

func _orchard() -> void:
	compact = true
	for d in [-1,0,1]:
		var at := Vector3(absf(d)*1.6,0.,d*2.72)
		var h: float = 6.8 if d==0 else (3.7 if d==1 else 4.94)
		_oval(walls,at+Vector3.UP*(h*.4),Vector3(.35,h*.85,.37),"75402c")
		for j in 7:
			var angle := j*2.4
			var q := at+Vector3(cos(angle)*1.33,h+.34*j,sin(angle)*1.3)
			_oval(walls,q,Vector3(1.84,1.63,1.87),["115948","287352","67a244","adc852"][j/2])
			if j<4:
				_oval(accents,q+Vector3(1.37,.16,.53),Vector3(.38,.37,.4),"ffad32")

func _hotel() -> void:
	# Stepped penthouse, brass setback bands and two faces of lit rooms.
	for j in 3:
		var span := 12.8 - 2.3*j
		var base: float = [0.,19.,25.][j]
		var h: float = [19.,6.,4.][j]
		_box(walls,Vector3(0,base+h*.5-2.,0),Vector3(span,h+4.,span),"283255")
		for edge in [-.58,0.]:
			_box(accents,Vector3(0,base+h+edge,0),Vector3(span+.29,.15,span+.29),"ffcf78")
	for axis in [Basis.IDENTITY,Basis(Vector3.UP,PI*.5),Basis(Vector3.UP,-PI*.5)]:
		for i in 5:
			for k in 5:
				var loc: Vector3 = axis*Vector3(6.45,2.2+3.47*i,(k-2)*2.26)
				var lit := rng.randf()>.46
				_box(accents if lit else walls,loc,Vector3(.17,1.95,1.34),"ffd997" if lit else "5473ad",axis)
