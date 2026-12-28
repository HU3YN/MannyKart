extends "res://scripts/tracks/horizons/wayfarer_props.gd"
## Static pieces share the Horizons spatial batches. Each flypast or floating
## lantern gets a single local transform, independent of its ornament count.
const TEAL := "066570"
const BRASS_EDGE := "ffce69"
const ROSE := "fe7478"
const VIOLET := "52379b"
const WATERLILY := "ff90c1"

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	if b.def.tour == 0:
		_bay()
	else:
		_lake()
	_flush()


var palms: Array[Transform3D] = []


func _bay() -> void:
	for i in [672, 1250, 2010, 2405]:
		_place(i)
		for side in [-1,1]:
			for j in 3:
				var x: float = side*(15.2+j*2.3)
				var h := 18.-j*3.
				_put(0,Vector3(x,h*.5-6,0),Vector3(2.44,h+12,4),TEAL if j%2==0 else IVORY)
				_put(0,Vector3(x,h*.5,2.1),Vector3(.28,h, .24),BRASS_EDGE,Basis.IDENTITY,true)
				_put(0,Vector3(x,h,0),Vector3(2.6,.75,4.3),BRASS_EDGE)
		_put(0,Vector3.UP*15,Vector3(31,3.5,3.8),TEAL)
		for y in [13.2,16.7]:
			_put(0,Vector3.UP*y,Vector3(32,.4,4.1),BRASS_EDGE)
		# Stepped wings and a fluted sunrise crest.
		for d in [-1,1]:
			for j in 3:
				var w := 10.-2.*j
				_put(0,Vector3(d*(3.+w*.5),17.-j*1.12,2.14),Vector3(w,.66,.65),IVORY,Basis(Vector3.BACK,d*.12))
		var crest := Vector3(0,17.4,2.7)
		for j in 13:
			var ray := Basis(Vector3.BACK,(j-6)*.218)
			_put(0,crest+ray.y*5.1,Vector3(.51,4.2 if j%2==0 else 2.9,.62),BRASS_EDGE,ray)
		_disc(crest,4.75,1.2,TEAL)
		_disc(crest+Vector3.BACK*.64,4.12,.45,BRASS_EDGE,true)
		_disc(crest+Vector3.BACK*.95,3.5,.4,ROSE)
		for j in 3:
			_put(0,crest+Vector3(0,-j*.88,1.22),Vector3(6.9-j*.56,.41,.18),BRASS_EDGE,Basis.IDENTITY,true)
	for i in range(103,td.n-80,174):
		for side in [-1,1]:
			if _site(i,side*53.,20.) and frame.origin.y > 0.:
				_hotel(rng.randi_range(4,8))
	for i in range(66,td.n-55,41):
		for side in [-1,1]:
			if i < 260: # Keep the sea side clear opposite the gallery.
				continue
			if not _site(i,side*23.,5.) or frame.origin.y < 0.: continue
			if (i/41+side)%3 != 0:
				_palm(side)
				continue
			_put(1,Vector3.UP*3.,Vector3(.4,14,.4),IVORY)
			for j in 8:
				var ang := Basis(Vector3.UP,j*PI/4)
				_put(2,Vector3.UP*9.+ang.z*2.8,Vector3(1.38,.4,3.61),ROSE if j%2 else IVORY,ang*Basis(Vector3.RIGHT,.3))
			_put(2,Vector3.UP*10.,Vector3.ONE*.81,BRASS_EDGE)
	_flying(199,true,.42)
	for i in [804,1425,2230]:
		_flying(i,true,1.)
	for i in [td.n - 22, td.n - 7, 10]:
		for side in [-1, 1]:
			if _site(i, side * 23., 5.):
				_palm(side)
	if not palms.is_empty():
		var tree := TrackBuilder.P.palm(2, 13., 2.4, Color("8aba45"), Color("174d35"))
		b._multi(tree, palms, [], b._foliage_mat(.07, .42, 0., 3.))
	_sailing_club()
	# Prebuild the finish flypast with the track, outside the shot itself.
	var plane := Node3D.new()
	plane.name = "BayFlypast"
	plane.hide()
	b.root.add_child(plane)
	var fixed := chunks
	chunks = {}
	frame = Transform3D.IDENTITY
	_seaplane()
	_flush(plane)
	chunks = fixed


func _palm(side: int) -> void:
	# Use the sculpted, wind-responsive palm mesh with its native LODs.
	var basis := frame.basis.rotated(Vector3.UP, side*rng.randf_range(.45, 1.9))
	var height := rng.randf_range(1., 1.34)
	palms.append(Transform3D(basis.scaled_local(Vector3(1.06,height,1.06)), frame.origin-Vector3.UP*.65))


func _hotel(floors: int) -> void:
	# Ocean liners with curved balconies on the cliff side.
	for j in floors:
		var height := j*5.
		var at := Vector3.UP*height
		var r := 14. if j < floors-2 else 10.
		_put(1,at,Vector3(r,5.1,r),TEAL)
		_put(1,at+Vector3.UP*2.5,Vector3(r+1.6,.91,r+1.6),IVORY)
		_put(1,at+Vector3.UP*1.9,Vector3(r+1.5,.31,r+1.5),BRASS_EDGE)
		for k in 12:
			var a := Basis(Vector3.UP,k*PI/6)
			_put(0,at+a.z*r,Vector3(.6,4.4,.7),IVORY,a)
	var top := Vector3.UP*(floors*5.-2.)
	_put(2,top,Vector3(8,6,8),ROSE)
	_put(1,top+Vector3.UP*7.,Vector3(.21,9,.21),BRASS_EDGE)
	_put(0,top+Vector3(2.7,10,0),Vector3(5.5,2.4,.22),TEAL)


func _lake() -> void:
	for i in [116,746,1285,1690,2410]:
		_place(i)
		_arch(19.,19.,.88,VIOLET,MINT)
		_lotus(Vector3(0,19.2,1),.92)
		for d in [-1,1]:
			_put(1,Vector3(d*19.,-4.,0),Vector3(1.6,12.,1.6),VIOLET)
			for k in 3:
				var end := Vector3(d*(10+k*2),11.-k*1.3,0)
				_beam(end,end+Vector3.UP*4.8,.08,BRASS_EDGE)
				_put(2,end,Vector3(.84,1.38,.84),BRASS_EDGE if k%2 else MINT,Basis.IDENTITY,true)
	for i in range(65,td.n-48,59):
		for side in [-1,1]:
			if not _site(i,side*rng.randf_range(30.,43.),11.): continue
			var h := rng.randf_range(6.,14.)
			_beam(Vector3.DOWN*4.,Vector3.UP*h,.53,JADE)
			_lotus(Vector3.UP*h,rng.randf_range(.66,1.29))
	for i in [132,632,995,1550,1964,2440]:
		_flying(i,false,1.)
	for i in [295,412,514]:
		_flying(i,false,.34)


func _lotus(at: Vector3, size: float) -> void:
	_put(2,at,Vector3(6.3,.66,6.3)*size,JADE)
	for j in 9:
		var a := Basis(Vector3.UP,TAU*j/9.)
		_put(2,at+(a.z*3.4+Vector3.UP*1.64)*size,Vector3(1.63,.93,3.2)*size,
			WATERLILY if j%2 else "b66bef",a*Basis(Vector3.RIGHT,-.47))
	_put(2,at+Vector3.UP*2.4*size,Vector3(2.16,1.77,2.16)*size,BRASS_EDGE,Basis.IDENTITY,true)


func _flying(i: int, plane: bool, size: float) -> void:
	_place(i)
	var anchor := Node3D.new()
	b.root.add_child(anchor)
	var pos := Vector3(-27 if plane else 30*size,33 if plane else 27*size,0)
	anchor.transform = frame*Transform3D(Basis(Vector3.BACK,.16 if plane else 0.).scaled(Vector3.ONE*size),pos)
	var motion := anchor.create_tween().set_loops()
	if plane:
		# Fly through in one direction and reset beyond the fog volume.
		var center := anchor.position
		if i == 199:
			# Cross the headland at an oblique angle, far beyond the course.
			center = td.pts[103] + Vector3(-69.,36.,-151.)
			anchor.basis = Basis(Vector3.UP,-.23).scaled(Vector3.ONE*size)
			anchor.position = center - Vector3.RIGHT*372.
			motion.tween_property(anchor,"position",center+Vector3.RIGHT*372.,49.)
			motion.custom_step(14.4)
		else:
			anchor.position -= frame.basis.x*490.
			motion.tween_property(anchor,"position",center+frame.basis.x*490.,27.)
			motion.custom_step(12.8 + (i%7)*.18)
	else:
		motion.set_trans(Tween.TRANS_SINE)
		motion.tween_property(anchor,"position:y",anchor.position.y+3.*size,2.6)
		motion.tween_property(anchor,"position:y",anchor.position.y,2.6)
	var fixed := chunks
	chunks = {}
	frame = Transform3D.IDENTITY
	if plane:
		_seaplane()
	else:
		_jelly(i)
	_flush(anchor)
	chunks = fixed


func _seaplane() -> void:
	_put(2,Vector3.ZERO,Vector3(12,2.38,2.38),IVORY)
	_put(2,Vector3(3,1.4,0),Vector3(4.5,2.2,1.88),TEAL)
	_put(2,Vector3(-9,2.2,0),Vector3(2.25,4.4,.51),ROSE,Basis(Vector3.BACK,.48))
	_put(2,Vector3(-9,0,0),Vector3(2.43,.46,6),TEAL)
	_put(2,Vector3(1,-.66,0),Vector3(3.25,.62,16.),ROSE)
	_put(2,Vector3(10,0,0),Vector3(2.4,2.,2.),ROSE)
	for d in [-1,1]:
		_put(2,Vector3(1,-.66,d*13.),Vector3(2.04,.53,1.15),IVORY)
		_put(2,Vector3(1,-4.6,d*3.),Vector3(6.62,.81,1.17),TEAL)
		for x in [-3,4]:
			_beam(Vector3(x,-1,0),Vector3(x,-4.6,d*3),.22,BRASS_EDGE)
		for x in [-5,-3,-1]:
			_put(2,Vector3(x,.6,d*2.13),Vector3(.57,.66,.27),TEAL)


func _jelly(i: int) -> void:
	var hue := WATERLILY if i%2 else MINT
	_put(2,Vector3.UP,Vector3(8.3,6.2,8.3),VIOLET)
	for j in 12:
		var a := Basis(Vector3.UP,TAU*j/12.)
		_put(2,a.z*6.78,Vector3(1.94,1.3,1.94),hue,Basis.IDENTITY,true)
		if j%2: continue
		var last := a.z*4.27
		for k in 6:
			var tip := a.z*(4.27+sin(k*1.4+j)*1.35)+Vector3.DOWN*(k+1)*1.58
			_beam(last,tip,.21,hue,true)
			last = tip
		_put(2,last,Vector3.ONE*.49,BRASS_EDGE,Basis.IDENTITY,true)
	for side in [-1,1]:
		_put(2,Vector3(side*2.63,2.74,7.39),Vector3(.68,1.23,.55),INK)
		_put(2,Vector3(side*2.58,3.15,7.85),Vector3.ONE*.32,IVORY,Basis.IDENTITY,true)


# The hulls sit outside the driveable surface, including both sides of a
# crossing. Hull, cabin and rigging use the same spatial batches as the town.
func _sailing_club() -> void:
	var sails := SurfaceTool.new()
	sails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boats := 0
	for i in [56, 186, 348, 401, 464, 505, 723, 902, 977, 1106, 1403, 1596, 1768, 2085, 2255, 2450]:
		for side in [-1,1]:
			_place(i,side*(52.+(i%47)))
			var pos := frame.origin
			if b.height_at(pos.x,pos.z) > -2. or b.track_dist_at(pos.x,pos.z) < 42.:
				continue
			if not _reserve(i,side*(52.+(i%47)),15.):
				continue
			boats += 1
			frame.origin.y = 0.
			frame.basis = frame.basis.rotated(Vector3.UP,side*.31).scaled_local(Vector3.ONE*(.82+.06*(i%6)))
			var hull: String = [TEAL,"b63b2b","23468a","b87528"][boats%4]
			_put(2,Vector3.ZERO,Vector3(11,2.2,3.2),hull)
			_put(2,Vector3.UP*.95,Vector3(11.3,1.23,3.36),IVORY)
			_put(2,Vector3(-1.2,1.8,0),Vector3(4.7,1.27,2.18),INK)
			_put(2,Vector3(-1.2,2.45,0),Vector3(5.1,.63,2.38),IVORY)
			_beam(Vector3.UP*2,Vector3.UP*24,.132,IVORY)
			_beam(Vector3.UP*4.,Vector3(-10,4,0),.104,BRASS_EDGE)
			for d in [-1,1]:
				_beam(Vector3.UP*22.,Vector3(d*10.,1.4,0),.053,IVORY)
				for j in 8:
					var tint := Color(hull if j in [1,5] else IVORY).srgb_to_linear()
					for k in 5:
						for corner: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
							var t := (k+corner.x)*.2
							var h := (j+corner.y)*.125
							var width := (9.6 if d<0 else 8.2)*(1.-h*.97)
							var cloth := Vector3(d*(.27+width*t),4.+h*(18. if d<0 else 14.),sin(PI*t)*width*.17)
							sails.set_color(tint)
							sails.add_vertex(frame*cloth)
	if boats:
		sails.generate_normals()
		sails.index()
		var mat := StandardMaterial3D.new()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .87
		b._add_mesh(sails.commit(),mat,"HarborSails",false)
