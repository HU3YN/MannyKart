extends RefCounted
## Road axes match KartModel. Build each shell once, then recolour at the shader.
## The cockpit and grip spacing are shared with the seated GLB drivers.
const K = preload("res://scripts/kart_model.gd")
static var cache := {}
var batch := K.Batch.new()
var body := {"plate": [], "exhaust": []}
var paint := K.L(Color.WHITE, .32, 2., 0., .06, 0., K.K_PAINT)
var shade := K.L(Color.WHITE, .32, 4., 0., .06, 0., K.K_PAINT)
var trim := K.L(Color.WHITE, .32, 6., 0., .06, 0., K.K_PAINT)
var alloy := K.metal(Color("d6e1ee"), .24)
var gold := K.metal(Color("ffc365"), .23)
var dark := K.plastic(Color("202438"))
var black := K.plastic(Color("0c1020"))
var leather := K.fabric(Color("343044"))
var glass := K.L(Color("163658"), .17, .3, .68)
var beam := K.LE(Color("e0f9ff"), 1.5)
var tail := K.LE(Color("ff2440"), 1.25)
var enamel := K.plastic(Color("fff4d9"))
var amber := K.LE(Color("ffae2e"), .94)

func build(id: String) -> Dictionary:
	if cache.has(id):
		return cache[id]
	body.bike = id in ["sport", "cruise", "cross"]
	match id:
		"pip":
			_layout(.44, .55, .68, .64, .235, .26, .24, "rib")
			_micro()
		"mistral":
			_layout(.53, .879, .93, .904, .401, .457, .322, "rib")
			_roadster()
		"comet", "jet", "arrow":
			_speed(id)
		"dune", "rally":
			_rally(id == "dune")
		"rig", "titan":
			_truck(id == "rig")
		"sport", "cruise", "cross":
			_motorcycle(id)
	_tail_detail(id)
	# Lower cushion, contrasting piping and recessed seat back.
	var y: float = body.seat.y
	var w := .44 if body.bike else .71
	_box(0,y-.056,.3,w,.12,.54,leather,.055)
	if not body.bike:
		_box(0,y+.14,.585,w,.51,.135,dark,.064,-.13)
		_box(0,y+.36,.625,w-.04,.12,.14,trim,.054)
	body.mesh = K._finish_mesh(batch.g)
	cache[id] = body
	return body

func _layout(seat: float, axle: float, front: float, rear: float, rf: float, rr: float, width: float, tread: String) -> void:
	body.seat = Vector3(0,seat,.3)
	body.tread = tread
	body.wheels = []
	for side in [-1,1]:
		body.wheels.append([Vector3(side*axle,rf,-front),rf,width])
	for side in [-1,1]:
		body.wheels.append([Vector3(side*axle,rr,rear),rr,width*1.16])
	if not body.bike:
		for j in [0,2]:
			var pos: Vector3 = body.wheels[j][0]
			_rod(pos,Vector3(axle,pos.y,pos.z),.053,dark)

func _box(x: float,y: float,z: float,w: float,h: float,l: float,mat: K.Look,r := .032,pitch := 0.,taper := Vector2.ONE) -> void:
	batch.add(K.rbox(Vector3(w,h,l),r,taper),mat,K.T(Vector3(x,y,z),Vector3(pitch,0,0)))

func _oval(x: float,y: float,z: float,w: float,h: float,l: float,mat: K.Look,pitch := 0.) -> void:
	batch.add(K.sph(1.,28,14),mat,K.T(Vector3(x,y,z),Vector3(pitch,0,0),Vector3(w,h,l)*.5))

func _rod(a: Vector3,b: Vector3,r: float,mat: K.Look) -> void:
	batch.add(K.cyl(r,r,a.distance_to(b),16),mat,K.TA((a+b)*.5,b-a))

func _pipe(x: float,y: float,z: float,r: float) -> void:
	var tip := Vector3(x,y,z)
	_rod(tip-Vector3.BACK*.38,tip,r,alloy)
	_rod(tip,tip+Vector3.BACK*.009,r*.78,black)
	body.exhaust.append(K.T(tip))

func _lamp(x: float,y: float,z: float,r: float,mat: K.Look) -> void:
	var p := Vector3(x,y,z)
	_rod(p+Vector3.BACK*.09,p,r,alloy)
	_oval(x,y,z,r*1.72,r*1.72,r*.72,mat)

func _wing(y: float,z: float,w: float) -> void:
	for d in [-1,1]:
		_box(d*.34,y-.2,z,.052,.44,.115,dark,.018,-.29)
		_box(d*w*.5,y+.015,z,.055,.2,.36,trim,.021,.15)
	_box(0,y,z,w,.095,.34,paint,.045,.16)
	_box(0,y+.019,z+.158,w,.048,.047,trim,.02)

func _micro() -> void:
	# A short city bubble with a wraparound chrome belt and a split windshield.
	_box(0,.31,0,.92,.32,1.85,shade,.15)
	_box(0,.39,0,.95,.066,1.91,alloy)
	_box(0,.495,-.02,.955,.24,1.91,paint,.118)
	_oval(0,.565,-.59,.92,.35,.82,paint)
	_oval(0,.61,-.39,.78,.43,.32,glass)
	_oval(0,.69,-.73,.28,.065,.4,trim,.19)
	_box(0,.415,-.967,.426,.144,.058,black,.028)
	_box(0,.264,-.957,.92,.08,.125,alloy)
	for d in [-1,1]:
		_lamp(d*.323,.544,-.949,.105,beam)
		_box(d*.43,.584,.215,.093,.13,.67,trim,.044)
		_box(d*.315,.49,.933,.17,.13,.066,tail)
		_oval(d*.55,.665,-.22,.175,.105,.12,trim)
	_oval(0,.58,.76,.89,.24,.43,paint)
	_box(0,.595,.932,.39,.052,.053,trim)
	_pipe(0,.23,1.01,.069)

# Stations run from radiator to tail. Each is (z, half-width, underside,
# crown). The paint, coachline and leather lip follow one continuous surface.
const MISTRAL := [
	Vector4(-1.43,.277,.277,.606), Vector4(-1.392,.337,.224,.709),
	Vector4(-1.29,.382,.195,.815), Vector4(-1.17,.409,.186,.876),
	Vector4(-1.03,.431,.18,.931), Vector4(-.88,.448,.178,.963),
	Vector4(-.66,.47,.175,.988), Vector4(-.45,.482,.17,.999),
	Vector4(-.31,.49,.17,.994), Vector4(-.23,.5,.168,.961),
	Vector4(-.16,.509,.161,.86), Vector4(-.05,.522,.158,.724),
	Vector4(.085,.528,.155,.677), Vector4(.25,.529,.154,.67),
	Vector4(.42,.538,.154,.685), Vector4(.55,.566,.156,.765),
	Vector4(.67,.59,.167,.945), Vector4(.73,.61,.175,1.023),
	Vector4(.812,.63,.187,1.055), Vector4(.95,.649,.191,1.029),
	Vector4(1.114,.655,.209,.973), Vector4(1.218,.647,.226,.881),
	Vector4(1.282,.638,.248,.77), Vector4(1.327,.601,.266,.657),
	Vector4(1.347,.545,.285,.518), Vector4(1.349,.447,.31,.401),
	Vector4(1.35,.23,.327,.36), Vector4(1.35,.001,.34,.341)
]

func _panel(i: int, angle: float) -> Vector3:
	var s: Vector4 = MISTRAL[clampi(i,0,MISTRAL.size()-1)]
	var x := sin(angle)
	var y := cos(angle)
	return Vector3(s.y*signf(x)*pow(absf(x),.86), lerpf(s.z,s.w,.5+.5*signf(y)*pow(absf(y),.79)), s.x)


func _coachwork() -> void:
	var shell := K.Geo.new()
	var stripe := K.Geo.new()
	var edges := [PackedVector3Array(), PackedVector3Array()]
	var bead := PackedFloat32Array()
	for i in MISTRAL.size():
		for j in 41:
			var a := PI * j / 20.
			var across := _panel(i,a+.005) - _panel(i,a-.005)
			var along := _panel(i+1,a) - _panel(i-1,a)
			var index := shell.add(_panel(i,a), along.cross(across).normalized())
			if i and j:
				shell.quad(index-42,index-41,index,index-1)
		# Run the ivory stripe to the rear valance, above the two pipes.
		if i > 25:
			continue
		var top := _panel(i,0.)
		var pitch := (_panel(i+1,0.) - _panel(i-1,0.)).normalized()
		var n := pitch.cross(Vector3.RIGHT)
		for d in 2:
			var p := top + n*.006 + Vector3.RIGHT*(d*2.-1.)*minf(.073, MISTRAL[i].y*.55)
			var ix := stripe.add(p,n)
			if i and d:
				stripe.quad(ix-3,ix-2,ix,ix-1)
			edges[d].append(p + Vector3.RIGHT*(d*2.-1.)*.018)
		bead.append(.005)
	batch.add(shell.arrays(),paint)
	batch.add(stripe.arrays(),trim)
	for points in edges:
		batch.add(K.tube(points,bead,6,false),gold)


func _roundel(p: Vector3, rot: Vector3, r: float) -> void:
	var n := Basis.from_euler(rot).z
	batch.add(K.cyl(r,r,.015,40),gold,K.TA(p,n))
	batch.add(K.cyl(r-.009,r-.009,.013,40),enamel,K.TA(p+n*.004,n))
	body.plate.append(K.T(p,rot,Vector3(r*1.6,r,1)))


func _roadster() -> void:
	_coachwork()
	# Chestnut wheel with a brass centre and three dished spokes.
	var handwheel := K.Batch.new()
	handwheel.add(K.tor(.178,.218,56,10),K.L(Color("783826"),.43,.03,0.,.08,0.,K.K_PLASTIC))
	handwheel.add(K.cyl(.049,.049,.051,20),gold)
	for j in 3:
		var spoke := Vector3(cos(j*TAU/3.),0,sin(j*TAU/3.))
		handwheel.add(K.cyl(.014,.014,.174,10),alloy,K.TA(spoke*.11,spoke))
		handwheel.add(K.cyl(.022,.022,.022,14),gold,K.TA(spoke*.197,Vector3.UP.cross(spoke)))
	body.rim = K._finish_mesh(handwheel.g)
	_roundel(Vector3(0,.926,-1.096),Vector3(-1.166,PI,0),.199)
	var strap := K.L(Color("67321e"), .48, 0., 0., .08, 0., K.K_PLASTIC)
	var grille := PackedVector3Array()
	var widths := PackedFloat32Array()
	for j in 49:
		var a := TAU*j/48.
		grille.append(Vector3(.275*signf(cos(a))*pow(absf(cos(a)),.69),
				.447+.137*signf(sin(a))*pow(absf(sin(a)),.8),-1.45))
		widths.append(.019)
	batch.add(K.tube(grille,widths,10,false),K.L(Color("edab52"),.25,.43,0.,0.,.045,K.K_METAL))
	var intake := K.Geo.new()
	intake.add(Vector3(0,.447,-1.448),Vector3.FORWARD)
	for i in grille.size():
		intake.add(grille[i],Vector3.FORWARD)
		if i:
			intake.tri(0,i,i+1)
	batch.add(intake.arrays(),black)
	for i in range(-5,6):
		var x := i * .046
		var h := .249 * pow(1. - pow(absf(x)/.277,3.),.48)
		_rod(Vector3(x,.447-h*.5,-1.464),Vector3(x,.447+h*.5,-1.464),.007,alloy)
	# Rolled leather surround and a polished, curved windscreen rail.
	var edge := PackedVector3Array()
	var screen := K.Geo.new()
	var radii := PackedFloat32Array()
	for i in 29:
		var t := float(i)/28.*PI
		var top := Vector3(.399*cos(t),.914+.242*sin(t),-.134-.205*sin(t))
		var foot := Vector3(.4*cos(t),.79+.195*sin(t),-.174-.206*sin(t))
		edge.append(top)
		var normal := Vector3(.84*cos(t),.24,-sin(t)).normalized()
		var j := screen.add(foot,normal)
		screen.add(top,normal)
		if i:
			screen.quad(j-2,j-1,j+1,j)
		radii.append(.014)
	batch.add(K.tube(edge,radii,8),alloy)
	# Glass is a separate, shared surface. The opaque trim stays batched.
	var pane := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = screen.v
	arr[Mesh.ARRAY_NORMAL] = screen.n
	arr[Mesh.ARRAY_INDEX] = screen.idx
	pane.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var crystal := StandardMaterial3D.new()
	crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crystal.cull_mode = BaseMaterial3D.CULL_DISABLED
	crystal.albedo_color = Color(.54,.83,.94,.32)
	crystal.roughness = .13
	pane.surface_set_material(0,crystal)
	body.screen = pane
	_rod(Vector3(0,.99,-.38),edge[14],.009,alloy)
	# A hand-rolled saddle around the rear cockpit and a gold-edged
	# racing disc, tilted to follow the fall of the boot lid.
	var lining := K.Geo.new()
	var roll := PackedVector3Array()
	var radius := PackedFloat32Array()
	for j in 33:
		var angle := PI*j/32.
		var point := Vector3(.49*cos(angle),.686+.41*sin(angle),.26+.49*sin(angle))
		# Upholster both sides down to the sill, including the gap above
		# the sloped tail where the bolster meets the driver's shoulders.
		var radial := Vector3(cos(angle),0.,sin(angle))
		for d: float in [-1.,1.]:
			var normal := radial*d
			var seam := point + normal*.018
			lining.add(seam,normal)
			var ix := lining.add(Vector3(seam.x,.49,seam.z),normal)
			if j:
				lining.quad(ix-5,ix-4,ix,ix-1)
		roll.append(point)
		radius.append(.045)
		if j%2 == 0 and j > 0 and j < 32:
			var axis := Vector3(-.49*sin(angle),.41*cos(angle),.49*cos(angle))
			batch.add(K.tor(.042,.047,12,4),strap,K.TA(point,axis))
	batch.add(lining.arrays(),strap)
	for side in [-1.,1.]:
		_rod(Vector3(.49*side,.507,.26),Vector3(.49*side,.687,.26),.033,strap)
	batch.add(K.tube(roll,radius,10),K.plastic(Color("603327")))
	var disc := Vector3(0,.798,1.294)
	var tilt := Vector3(-.534,0.,0.)
	var out := Basis.from_euler(tilt).z
	batch.add(K.cyl(.169,.173,.024,56),gold,K.TA(disc,out,Vector3(1.37,1.,1.)))
	batch.add(K.cyl(.162,.168,.016,56),enamel,K.TA(disc+out*.012,out,Vector3(1.37,1.,1.)))
	body.plate.append(K.T(disc+out*.008,tilt,Vector3(.425,.242,1.)))
	for d: int in [-1,1]:
		_roundel(Vector3(d*.533,.465,.044),Vector3(0,d*PI*.5,0),.159)
		_rod(Vector3(.393*d,.783,-.18),Vector3(.393*d,.914,-.16),.018,gold)
		_rod(Vector3(.445*d,.249,-.51),Vector3(.521*d,.239,.58),.033,alloy)
		_rod(Vector3(.453*d,.326,-.51),Vector3(.529*d,.316,.58),.028,alloy)
		_rod(Vector3(.392*d,.687,-.065),Vector3(.393*d,.683,.565),.033,strap)
		# The bonnet belt runs across the crown and wraps down both flanks.
		# Follow the body normals so the buckle and punched brass studs stay flush.
		var belt := K.Geo.new()
		var center := PackedVector3Array()
		var normals := PackedVector3Array()
		for j in 29:
			var a := d*j*.0625
			var along := (_panel(6,a)-_panel(4,a)).normalized()
			var normal := along.cross(_panel(5,a+.005)-_panel(5,a-.005)).normalized()
			var p := _panel(5,a)+normal*.019
			center.append(p)
			normals.append(normal)
			var ix := belt.add(p-along*.046,normal)
			belt.add(p+along*.046,normal)
			if j:
				belt.quad(ix-2,ix-1,ix+1,ix)
		batch.add(belt.arrays(),strap)
		var top := center[8]+normals[8]*.012
		var foot := center[13]+normals[13]*.012
		for sign_z: int in [-1,1]:
			var offset := Vector3.BACK*sign_z*.055
			_rod(top+offset,foot+offset,.009,gold)
		for point in [top,foot]:
			_rod(point-Vector3.BACK*.055,point+Vector3.BACK*.055,.009,gold)
		_rod(top,center[11]+normals[11]*.017,.006,gold)
		for index in [15,18,21,24]:
			_rod(center[index],center[index]+normals[index]*.009,.011,gold)
		var mirror := Vector3(.511*d,.942,-.123)
		_rod(Vector3(.394*d,.797,-.143),mirror,.013,gold)
		_oval(mirror.x,mirror.y,mirror.z,.15,.092,.074,paint)
		_oval(mirror.x,mirror.y,mirror.z+.026,.136,.077,.025,alloy)
		for j in [0,2]:
			var wheel: Array = body.wheels[j]
			var p: Vector3 = wheel[0]
			p.x = d*absf(p.x)
			_cycle_guard(p,wheel[1],wheel[2])
			for offset in [-.126,.126]:
				_rod(Vector3(.33*d,.324,p.z+offset),p,.021,alloy)
			var offset_z := -.29 if j==0 else .29
			var lo := Vector3(.69*d,.284,p.z+offset_z)
			var hi := Vector3(.61*d,.685,p.z+offset_z)
			_rod(lo,hi,.033,alloy)
			_rod(lo,lo.lerp(hi,.24),.051,dark)
			for v in [.125,.84]:
				_rod(lo.lerp(hi,v),lo.lerp(hi,v+.05),.069,alloy)
			_rod(hi,Vector3(.405*d,.627,hi.z),.039,alloy)
			var coil := PackedVector3Array()
			var gauge := PackedFloat32Array()
			for i in 49:
				var t := i/48.
				coil.append(lo.lerp(hi,.14+.74*t)+Vector3(.053*cos(TAU*t*5.),0,.053*sin(TAU*t*5.)))
				gauge.append(.017)
			batch.add(K.tube(coil,gauge,6),gold)
		_pipe(.096*d,.303,1.387,.069)
		_rod(Vector3(.096*d,.303,1.342),Vector3(.096*d,.303,1.386),.078,gold)
		_rod(Vector3(.096*d,.303,1.385),Vector3(.096*d,.303,1.397),.059,black)

	# The tail follows a boat-deck profile. Two saddle leather straps wrap
	# around the rear luggage cover, with rolled seams and brass catches.
	var hide := K.L(Color("613925"), .49, 0., 0., .075, 0., K.K_PLASTIC)
	var welt := K.plastic(Color("b68154"))
	var thread := K.Geo.new()
	for d: int in [-1,1]:
		var belt := K.Geo.new()
		var seam := PackedVector3Array()
		var sizes := PackedFloat32Array()
		for i in range(17,26):
			# Keep a constant lateral station as the tail narrows.
			var angle := d*asin(pow(.30/MISTRAL[i].y,1./.86))
			var pos := _panel(i, angle)
			var line := (_panel(i+1,angle) - _panel(i-1,angle)).normalized()
			var tangent := (_panel(i,angle+.004)-_panel(i,angle-.004)).normalized()
			var normal := line.cross(tangent).normalized()
			pos += normal*.011
			var width := .004 if i == 25 else .04
			var vi := belt.add(pos-tangent*width, normal)
			belt.add(pos+tangent*width, normal)
			if i > 17:
				belt.quad(vi-2,vi-1,vi+1,vi)
			# Two lines of inset saddle stitches. Each stitch is a small
			# surface patch following the belt, batched with the body.
			if i > 17 and i < 25:
				var prev := seam[seam.size()-1]
				var steps := maxi(1,roundi(pos.distance_to(prev-tangent*width*d)/.032))
				for stitch_side: int in [-1,1]:
					var start := prev-tangent*width*d+tangent*(stitch_side*.029)
					var finish := pos+tangent*(stitch_side*.029)
					for j in steps:
						var a := start.lerp(finish,(j+.15)/steps)+normal*.0025
						var b := start.lerp(finish,(j+.76)/steps)+normal*.0025
						var stitch := thread.add(a-tangent*.0025,normal)
						thread.add(a+tangent*.0025,normal)
						thread.add(b+tangent*.0025,normal)
						thread.add(b-tangent*.0025,normal)
						thread.quad(stitch,stitch+1,stitch+2,stitch+3)
			seam.append(pos+tangent*width*d)
			sizes.append(.005)
			if i == 21:
				for end: int in [-1,1]:
					var pin := pos + line*.045*end + normal*.014
					_rod(pin-tangent*.052,pin+tangent*.052,.013,gold)
					pin = pos + tangent*.052*end + normal*.014
					_rod(pin-line*.045,pin+line*.045,.013,gold)
				_rod(pos+normal*.02,pos+normal*.02+line*.047,.009,gold)
			elif i in [19,22,23,24]:
				_rod(pos,pos+normal*.008,.008,dark)
		batch.add(belt.arrays(),hide)
		batch.add(K.tube(seam,sizes,5),welt)
		var terminal := Vector3(.096*d,.303,1.404)
		batch.add(K.tor(.058,.078,24,6),alloy,K.TA(terminal,Vector3.BACK))
		# Crossmember, swing arm and hub pins beneath both spring seats.
		for axle in [0,2]:
			var z: float = body.wheels[axle][0].z + (-.29 if axle == 0 else .29)
			var bearing := Vector3(.69*d,.284,z)
			var outboard := Vector3(.82*d,.346,z)
			_rod(Vector3(.259*d,.289,z),bearing,.029,alloy)
			_rod(bearing,outboard,.028,alloy)
			var forward := Vector3.FORWARD if axle == 0 else Vector3.BACK
			for bolt in [bearing,Vector3(.61*d,.685,z)]:
				_rod(bolt-forward*.046,bolt+forward*.046,.044,dark)
				batch.add(K.cyl(.027,.03,.023,6),gold,K.TA(bolt+forward*.053,forward))

	batch.add(thread.arrays(),K.plastic(Color("efc18b")))


# A crowned, rolled wing that wraps round both tyre shoulders. Brightwork
# follows the undercut, staying clear of the steering and brake assemblies.
func _cycle_guard(center: Vector3, radius: float, width: float) -> void:
	var profile := PackedVector2Array()
	var half := width*.56
	for j in 24:
		var a := TAU*j/24.
		var x := sin(a)
		var r := radius+.08-.071*x*x+.02*cos(a)
		profile.append(Vector2(r,half*x))
	var xf := K.T(center,Vector3(0,0,PI*.5))
	batch.add(K.lathe(profile,20,-.91,.95,true),paint,xf)
	# Rolled lips close the open ends of each curved mudguard. Match the
	# section of the shell so the highlight continues around its edge.
	for a in [-.91,.95]:
		var lip := PackedVector3Array()
		var radius_at := PackedFloat32Array()
		for j in 13:
			var t := PI*(j/12.-.5)
			var r := radius+.08-.071*sin(t)*sin(t)
			lip.append(center+Vector3(half*sin(t),cos(a)*r,sin(a)*r))
			radius_at.append(maxf(.012,.026*cos(t)))
		batch.add(K.tube(lip,radius_at,8),gold)
	for d: int in [-1,1]:
		var line := PackedVector3Array()
		var gauge := PackedFloat32Array()
		for j in 21:
			var a := lerpf(-.91,.95,j*.05)
			line.append(center+Vector3(half*d,cos(a)*(radius+.014),sin(a)*(radius+.014)))
			gauge.append(.011)
		batch.add(K.tube(line,gauge,6),gold)


func _arch(center: Vector3,r: float,w: float,mat: K.Look, arc := 1.22) -> void:
	var prof := PackedVector2Array()
	for j in 20:
		var a := TAU*j/20.
		prof.append(Vector2(r+.036*cos(a),w*.5*sin(a)))
	batch.add(K.lathe(prof,28,-arc,arc,true),mat,K.T(center,Vector3(0,0,PI*.5)))

func _speed(id: String) -> void:
	var formula := id == "comet"
	var jet := id == "jet"
	_layout(.446 if jet else .49,.62 if jet else .722,1.068 if formula else .934,.862,.282,.345,.302,"rib")
	_box(0,.236,.015,.86,.11,2.5,dark,.046,0,Vector2(.54,1))
	if formula:
		_box(0,.41,-.76,.77,.32,1.56,paint,.136,-.12,Vector2(.34,.43))
		_box(0,.504,-.835,.172,.04,1.39,trim,.016,-.156,Vector2(.53,1))
		_box(0,.194,-1.455,1.75,.091,.29,trim,.044,.17)
		for d in [-1,1]:
			_box(d*.84,.235,-1.458,.068,.213,.342,paint)
			_box(d*.546,.273,-1.398,.57,.057,.139,paint,.025,.27)
			_box(d*.53,.414,.055,.35,.317,.89,paint,.082)
			_box(d*.53,.435,-.391,.249,.19,.03,black,.014)
			_box(d*.53,.554,.09,.28,.05,.75,trim)
			_rod(Vector3(d*.35,.25,-.6),Vector3(d*.68,.31,-1.04),.023,alloy)
		_wing(.897,1.12,1.53)
	elif jet:
		_oval(0,.404,-.5,.895,.493,1.91,paint,-.064)
		_oval(0,.602,-.655,.58,.246,.83,glass,-.11)
		for d in [-1,1]:
			_oval(d*.558,.441,-.338,.43,.24,2.252,trim,-.049)
			_oval(d*.558,.51,-.29,.396,.178,2.17,paint,-.049)
			_oval(d*.468,.596,.836,.209,.38,1.044,paint,-.39)
			_oval(d*.47,.717,.989,.15,.204,.79,trim,-.41)
			_oval(d*.558,.47,-1.315,.213,.088,.32,beam)
			_rod(Vector3(d*.36,.485,.66),Vector3(d*.36,.485,1.26),.19,alloy)
			_oval(d*.36,.485,1.26,.32,.32,.08,tail)
	else:
		_box(0,.357,-.744,1.69,.286,1.361,paint,.109,-.11,Vector2(.91,.64))
		_box(0,.244,-.836,1.753,.075,1.32,black)
		_box(0,.449,.633,1.734,.37,1.18,paint,.153)
		_oval(0,.544,-.596,1.194,.281,1.419,paint,-.16)
		_oval(0,.61,-.457,.982,.413,.72,glass,-.19)
		_box(0,.36,-1.417,.881,.147,.102,black)
		for d in [-1,1]:
			_box(d*.626,.431,-1.388,.327,.065,.103,beam)
			_box(d*.665,.423,.1,.29,.357,.885,shade,.075)
			_box(d*.796,.465,.113,.061,.145,.48,black,.03,-.18)
			_box(d*.732,.274,.08,.222,.068,.967,trim)
			_box(d*.174,.563,-.977,.093,.042,.84,trim,.018,-.222)
		_wing(.787,1.14,1.621)
	_box(0,.451,.827,.95,.367,.85,paint,.116)
	_box(0,.467,1.247,.864,.18,.074,dark)
	_box(0,.5,1.289,.749,.047,.04,tail)
	for d in [-1,1]:
		_pipe(d*.242,.324,1.332,.085)

func _rally(dune: bool) -> void:
	_layout(.61 if dune else .51,.743,.9,.834,.374 if dune else .31,.402 if dune else .32,.342,"knobby" if dune else "block")
	if dune:
		_box(0,.434,0,.89,.238,2.3,dark,.097)
		_box(0,.565,-.699,1.055,.311,1.14,paint,.122,-.15,Vector2(.67,.61))
		_box(0,.604,-1.08,.355,.047,.319,trim,.022,-.201)
		_box(0,.53,.79,1.03,.385,.735,paint,.11)
		for d in [-1,1]:
			_rod(Vector3(d*.413,.474,-.614),Vector3(d*.446,1.194,.69),.046,trim)
			_rod(Vector3(d*.446,1.194,.69),Vector3(d*.39,.539,1.13),.046,trim)
			_rod(Vector3(d*.434,.51,.381),Vector3(d*.434,1.163,.69),.04,alloy)
			_rod(Vector3(d*.474,.49,.49),Vector3(d*.466,.493,-.621),.07,trim)
			_lamp(d*.305,.669,-1.141,.094,beam)
			for z in [-.876,.774]:
				_rod(Vector3(d*.65,.388,z),Vector3(d*.351,.752,z),.054,alloy)
				_rod(Vector3(d*.614,.421,z),Vector3(d*.428,.654,z),.066,amber)
		_rod(Vector3(-.465,1.194,.69),Vector3(.465,1.194,.69),.05,trim)
		for i in 4:
			_lamp((i-1.5)*.22,1.292,.627,.094,beam)
		_box(0,.431,-1.26,1.18,.139,.102,alloy)
	else:
		_box(0,.4,0,1.399,.396,2.474,paint,.155)
		_box(0,.543,-.761,1.446,.259,1.052,paint,.098,-.095)
		_box(0,.619,.793,1.483,.216,.87,paint,.102)
		_box(0,.575,-1.272,1.328,.195,.085,black)
		_box(0,.337,-1.274,.889,.105,.081,dark)
		_box(0,.694,-.809,.356,.095,.386,shade,.029,-.091)
		_box(0,.71,-1.003,.303,.048,.032,black)
		for d in [-1,1]:
			for x in [.268,.528]:
				_lamp(d*x,.562,-1.335,.096,beam if x > .3 else amber)
			_box(d*.683,.541,0,.123,.132,.946,trim)
			_box(d*.72,.278,0,.158,.09,.94,dark)
			for z in [-.91,.83]:
				_arch(Vector3(d*.746,.31,z),.38,.39,shade)
		_wing(.957,1.034,1.398)
	for d in [-1,1]:
		_pipe(d*.29,.317,1.329,.094)
		_box(d*.366,.559,1.201,.276,.116,.095,tail)

func _truck(rig: bool) -> void:
	_layout(.786 if rig else .754,.821 if rig else .91,1.027,.958,.405 if rig else .521,.463 if rig else .561,.415 if rig else .513,"block" if rig else "knobby")
	_box(0,.442,.018,1.15,.258,2.64,dark,.064)
	_box(0,.696,.007,1.24,.439,2.563,paint,.109)
	_box(0,.848,-.894,1.29,.401,.998,paint,.119)
	_box(0,.829,-1.405,1.18,.416,.124,alloy if rig else dark,.062)
	_box(0,.831,-1.477,.702,.345,.047,black)
	_box(0,.514,-1.423,1.491,.167,.249,alloy)
	_box(0,.79,.915,1.302,.34,.732,paint,.077)
	_box(0,.754,1.297,1.258,.109,.063,trim)
	for d in [-1,1]:
		_box(d*.451,.84,-1.475,.183,.12,.076,beam)
		_box(d*.487,.718,-1.476,.127,.049,.078,amber)
		_box(d*.614,.737,.066,.115,.114,1.08,trim)
		_box(d*.693,.448,.029,.254,.081,.894,alloy)
		_box(d*.526,.886,1.304,.186,.136,.074,tail)
		_pipe(d*.415,.488,1.432,.114)
		if rig:
			_rod(Vector3(d*.623,.546,.682),Vector3(d*.623,1.57,.682),.094,alloy)
			_rod(Vector3(d*.623,1.57,.682),Vector3(d*.623,1.591,.682),.071,black)
			_rod(Vector3(d*.623,.67,.682),Vector3(d*.623,1.164,.682),.119,dark)
			_box(d*.662,.978,-.417,.096,.096,.832,trim)
			_rod(Vector3(d*.696,.569,-.374),Vector3(d*.696,.569,.448),.112,alloy)
		else:
			_box(d*.314,1.03,-.921,.158,.054,.776,trim)
			for z in [-1.01,.967]:
				_rod(Vector3(d*.446,.97,z),Vector3(d*.82,.465,z),.077,trim)
			_rod(Vector3(d*.51,.928,.984),Vector3(d*.51,1.284,.681),.056,dark)
	if rig:
		for j in range(-5,6):
			_box(j*.058,.831,-1.508,.027,.324,.026,alloy)
		for j in range(-2,3):
			_box(j*.188,1.056,-.603,.097,.053,.084,amber)
	else:
		for j in range(-2,3):
			_box(0,.831+j*.061,-1.507,.679,.026,.028,alloy)
		_box(0,1.274,.681,1.21,.128,.142,dark)
		_box(0,1.289,.603,1.114,.074,.071,beam)
		_box(0,1.054,-.801,.449,.174,.494,shade,.063)
		_box(0,1.095,-1.027,.365,.078,.07,black)

func _motorcycle(id: String) -> void:
	var cruiser := id == "cruise"
	var cross := id == "cross"
	var front := 1.36 if cruiser else 1.034
	var rf := .416 if cross or cruiser else .353
	var rr := .424 if cruiser else .374
	var seat := .722 if cross else .595
	_layout(seat,0,front,.911,rf,rr,.204 if cross else .261,"knobby" if cross else "rib")
	# Fork tubes, swing arm, separate rear shocks and foot rests.
	for d in [-1,1]:
		var x: float = .157*d
		var axle := Vector3(x,rf,-front)
		var top := Vector3(x,seat+.38,-.463)
		_rod(axle,top,.037,alloy)
		_rod(axle.lerp(top,.16),axle.lerp(top,.59),.053,gold)
		_rod(Vector3(x,rr,.911),Vector3(x,.346,.195),.06,dark)
		_rod(Vector3(x,rr,.911),Vector3(x,seat+.18,.548),.038,alloy)
		_rod(Vector3(x,.34,.26),Vector3(x,seat+.26,-.352),.055,trim)
		_box(d*.231,.289,-.228,.159,.057,.527,dark)
		_pipe(d*.226,.547,1.232,.078)
		_rod(Vector3(d*.226,.547,.89),Vector3(d*.23,.276,.163),.068,alloy)
		_rod(top,Vector3(0,seat+.42,-.24),.032,dark)
	# Handlebars turn with the front fork. Keep the grips at the rig's hand anchors.
	var shell := batch
	batch = K.Batch.new()
	_rod(Vector3(-.251,0,0),Vector3(.251,0,0),.022,alloy)
	_box(0,0,-.018,.118,.087,.102,dark,.022)
	_box(0,.041,-.014,.089,.018,.058,glass,.008)
	for d in [-1,1]:
		_rod(Vector3(d*.091,0,0),Vector3(d*.237,0,0),.034,black)
		_rod(Vector3(d*.226,0,0),Vector3(d*.245,0,0),.036,trim)
		_rod(Vector3(d*.076,0,0),Vector3(d*.113,0,-.078),.012,alloy)
		_rod(Vector3(d*.113,0,-.078),Vector3(d*.236,0,-.06),.011,alloy)
	body.bars = K._finish_mesh(batch.g)
	batch = shell
	_box(0,.39,.026,.424,.351,.585,dark,.082)
	_rod(Vector3(-.248,.383,.065),Vector3(.248,.383,.065),.152,alloy)
	_oval(0,seat+.06,-.327,.497,.392,.683,paint)
	_box(0,seat-.107,.349,.418,.17,.944,shade,.071)
	_arch(Vector3(0,rf,-front),rf+.041,.302,paint)
	_arch(Vector3(0,rr,.911),rr+.038,.362,shade)
	if cruiser:
		_lamp(0,1.073,-.764,.188,beam)
		_oval(0,.632,-.317,.571,.414,.744,paint)
		for j in 5:
			_box(0,.39+j*.047,-.128,.52,.022,.272,alloy,.01)
		for d in [-1,1]:
			_lamp(d*.248,1.012,-.654,.071,amber)
			_box(d*.292,.635,.855,.219,.351,.55,paint,.082)
			_box(d*.292,.708,.855,.239,.054,.581,alloy,.025)
			_box(d*.292,.592,1.134,.146,.075,.067,tail)
			_rod(Vector3(d*.174,.655,.656),Vector3(d*.174,1.04,.694),.022,alloy)
		_box(0,.968,.695,.378,.171,.107,leather,.045)
	elif cross:
		_box(0,.912,-.932,.31,.081,.949,trim,.04,.042)
		_box(0,1.029,-.648,.43,.339,.157,paint,.069,.284)
		_box(0,1.024,-.738,.317,.126,.068,beam,.031,.284)
		_box(0,.866,.89,.302,.093,.723,trim,.046,-.194)
		_box(0,.863,1.193,.21,.063,.073,tail)
		for d in [-1,1]:
			_box(d*.209,.676,-.237,.126,.343,.596,paint,.061,-.344)
			_box(d*.245,1.143,-.313,.217,.119,.168,trim,.059)
	else:
		_oval(0,.835,-.667,.616,.546,.786,paint,-.28)
		_oval(0,1.013,-.627,.425,.392,.442,glass,-.4)
		_box(0,.748,.882,.459,.199,.756,paint,.088,-.259,Vector2(1.19,1))
		_box(0,.828,1.232,.361,.074,.054,tail)
		for d in [-1,1]:
			_box(d*.231,.466,-.326,.152,.519,.588,paint,.072,.247)
			_box(d*.304,.454,-.352,.038,.118,.534,trim,.019,.269)
			_oval(d*.136,.866,-.976,.204,.076,.116,beam)
			_box(d*.306,.768,-.737,.226,.045,.264,trim)


# The chrome surround belongs to the shared shell. The driver number is
# added by KartModel at the marker so changing drivers keeps the correct plate.
func _plate(y: float, z: float, w := .31) -> void:
	var h := w * .52
	_box(0,y,z,w+.041,h+.039,.064,black,.025)
	_box(0,y,z+.029,w,h,.024,enamel,.011)
	body.plate.append(K.T(Vector3(0,y,z+.037),Vector3.ZERO,Vector3(w,h,1)))


func _rear_lens(x: float, y: float, z: float, r: float, lens: K.Look) -> void:
	_rod(Vector3(x,y,z-.055),Vector3(x,y,z),r,black)
	_rod(Vector3(x,y,z),Vector3(x,y,z+.012),r*.85,alloy)
	_oval(x,y,z+.014,r*1.43,r*1.43,r*.62,lens)
	var bezel := Vector3(x,y,z+.025)
	batch.add(K.tor(r*.66,r*.823,24,6),alloy,K.TA(bezel,Vector3.BACK))
	# Recessed inner reflector and small catchlight on the fluted lens.
	batch.add(K.tor(r*.372,r*.54,20,5),K.LE(Color("ff6334"),.97),
			K.TA(bezel+Vector3.BACK*r*.14,Vector3.BACK))
	_oval(x-r*.17,y+r*.33,z+.014+r*.26,r*.38,r*.18,r*.106,K.LE(Color("ffdac6"),1.2))


func _tail_detail(id: String) -> void:
	match id:
		"pip":
			_plate(.448,.992,.247)
			_box(0,.323,.974,.892,.068,.092,alloy)
			for d in [-1,1]:
				_rear_lens(d*.318,.484,1.0,.093,tail)
				_box(d*.307,.659,.883,.082,.026,.149,trim,.49)
		"mistral":
			_box(0,.267,1.232,.94,.048,.104,dark)
			for d in [-1,1]:
				_rear_lens(d*.462,.569,1.338,.101,tail)
				batch.add(K.tor(.093,.104,24,6),gold,K.TA(Vector3(d*.462,.572,1.343),Vector3.BACK))
		"comet", "arrow", "jet":
			_plate(.426,1.323,.268)
			_box(0,.215,1.241,.968,.06,.254,dark,.023)
			for j in [-2,-1,0,1,2]:
				_box(.212*j,.226,1.267,.029,.112,.249,black,.012,-.143)
			for d in [-1,1]:
				if id == "arrow":
					_box(d*.59,.476,1.222,.421,.148,.071,black)
					for i in 3:
						_box(d*(.474+i*.106),.466,1.264,.049,.106,.034,tail,.016)
				elif id == "comet":
					_rod(Vector3(d*.36,.35,1.07),Vector3(d*.699,.334,.838),.033,alloy)
					_box(d*.727,.921,1.291,.057,.112,.04,tail,.018)
				else:
					_oval(d*.36,.485,1.302,.198,.198,.038,shade)
		"rally", "dune":
			_plate(.508,1.264)
			_box(0,.336,1.207,1.152,.079,.098,alloy)
			for d in [-1,1]:
				if id == "dune":
					_rod(Vector3(d*.502,.383,1.211),Vector3(d*.42,.822,1.038),.043,dark)
					_rear_lens(d*.358,.556,1.254,.108,tail)
				else:
					_box(d*.435,.538,1.258,.451,.145,.071,black)
					_box(d*.401,.553,1.301,.322,.078,.038,tail,.016)
					_box(d*.604,.555,1.302,.074,.078,.038,amber,.014)
					_box(d*.733,.252,1.187,.27,.279,.047,dark,.02,-.156)
		"titan":
			# Exposed braces, marker lamps on the roll bar and a skid plate.
			_box(0,.637,1.329,1.193,.196,.097,black)
			_plate(.633,1.398,.353)
			for d in [-1,1]:
				_rod(Vector3(d*.298,.38,1.336),Vector3(d*.588,.81,1.337),.045,alloy)
				_rod(Vector3(d*.619,.795,1.289),Vector3(d*.501,1.28,.721),.041,trim)
				_rear_lens(d*.509,.871,1.366,.104,tail)
				_box(d*.427,1.287,.76,.214,.059,.049,amber,.017)
			for j in range(-2,3):
				_box(j*.133,.974,1.078,.078,.044,.419,dark,.021)
		"rig":
			# Ribbed chrome tool chest, mud flaps and double trailer lamps.
			_box(0,1.045,.928,1.038,.205,.424,alloy,.048)
			_box(0,1.057,1.141,.855,.132,.047,dark,.02)
			for j in [-1,0,1]:
				_box(0,1.055+j*.04,1.171,.79,.019,.034,alloy,.009)
			_box(0,.766,1.327,1.361,.279,.11,alloy)
			_plate(.767,1.39,.34)
			for d in [-1,1]:
				_box(d*.83,.372,1.422,.436,.535,.045,dark,.022,-.088)
				_box(d*.83,.173,1.469,.386,.055,.028,trim,.012)
				_rear_lens(d*.36,.766,1.401,.096,tail)
				_rear_lens(d*.567,.766,1.401,.096,amber)
		"sport", "cross", "cruise":
			var y := .831 if id == "cruise" else (.766 if id == "sport" else .799)
			_box(0,y,1.209,.144,.094,.269,black)
			_plate(y,1.338,.244)
			for d in [-1,1]:
				_rod(Vector3(d*.074,y,1.258),Vector3(d*.227,y+.052,1.252),.018,alloy)
				_rear_lens(d*.229,y+.052,1.272,.052,amber)
			if id == "cruise":
				_rear_lens(0,.963,1.18,.086,tail)
			elif id == "sport":
				_box(0,.891,1.256,.342,.055,.043,tail,.021)
			else:
				_box(0,.919,1.157,.202,.074,.124,tail)
