extends "res://scripts/tracks/horizons/landmarks.gd"
## Original roadside architecture in one continuous world. Buildings and
## groves reserve a footprint so the inner network stays clear in both modes.
const Plan = preload("res://scripts/tracks/starway/route.gd")
const NIGHT := "252153"
const AQUA := "48ebef"
const ROSE := "ff548f"
const PINE := "157583"
const SAFFRON := "ffa733"

func build(builder:TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed+412
	for j in [0,1,2]:
		var index := roundi(td.n*j/3.)
		_portal(index if j else 63,j)
	for p in [Vector2(223,339),Vector2(277,186),Vector2(379,50)]:
		if _lot(p,29.,-1.26): _windmill()
	for p in [Vector2(5,-424),Vector2(-193,-289),Vector2(232,-245)]:
		if _lot(p,39.,.16): _citadel()
	if _lot(Vector2(-362,153),33.,.97): _orbit()
	# Windsocks in the valley, light columns in the pass and along the bay.
	for i in range(18,td.n,24):
		if b.spans.in_gap(i,8): continue
		for d in [-1,1]:
			_place(i,18.*d)
			var p := Vector2(frame.origin.x,frame.origin.z)
			if b.def.explore:
				if not b.clear_site(p,1.): continue
			var c: String = SAFFRON if i<794 or i>2200 else (AQUA if i<1588 else ROSE)
			_put(1,Vector3.UP*2.6,Vector3(.22,11,.22),NIGHT)
			_put(1,Vector3.UP*7.,Vector3(.32,2.6,.32),c,Basis.IDENTITY,true)
			if i>760 and i<2190:
				_beam(Vector3.UP*8,Vector3(-3*d,9.,0),.17,NIGHT)
				_put(0,Vector3(-3*d,8.8,0),Vector3(1.8,.27,1.2),c,Basis.IDENTITY,true)
			else:
				_put(0,Vector3(1.75*d,6.9,0),Vector3(3.4,1.65,.12),c)
				_put(0,Vector3(2.7*d,6.9,.07),Vector3(.39,1.65,.14),IVORY)
	for j in 110:
		var a := j*TAU/110.
		var p := Vector2(sin(a),cos(a))*rng.randf_range(578.,733.)
		frame = Transform3D(Basis.IDENTITY,Vector3(p.x,-4,p.y))
		var h := rng.randf_range(105.,242.)
		if p.y < -170.:
			_put(3,Vector3.UP*h*.33,Vector3(113,h,113),"637cad")
			_put(3,Vector3.UP*h*.77,Vector3(51,h*.34,51),"fffaff")
		else:
			_put(2,Vector3.DOWN*18,Vector3(134,h*.67,134),"75669c" if p.x < -226. else "59ad75")
	for j in 55:
		var p := Vector2(rng.randf_range(-449.,-175.),rng.randf_range(-158.,214.))
		if _lot(p,18.,rng.randf_range(-.4,.4)): _hotel()
	for j in 31:
		var a := j*TAU/31.
		var p := Vector2(sin(a),cos(a))*rng.randf_range(155.,456.)
		frame = Transform3D(Basis(Vector3.UP,-a),Vector3(p.x,rng.randf_range(57.,109.),p.y))
		if p.y > -103. and p.x > -110.: _air_lantern(j)
	preload("res://scripts/tracks/starway/spectators.gd").new().build(b)
	for i in range(0,td.n,12):
		for side in [-1,1]:
			var p := td.point_at(i,side*rng.randf_range(24.,47.))
			if _lot(Vector2(p.x,p.z),5.,rng.randf_range(-PI,PI)): _tree()
	for i in 560:
		var p := Vector2(rng.randf_range(-453.,453.),rng.randf_range(-453.,453.))
		if _lot(p,6.,rng.randf_range(-PI,PI)): _tree()
	# Densify the radial roads only after the original tree sites are set.
	for arm in Plan.SPOKES:
		var end := Plan.point(arm)
		var side := end.normalized().orthogonal()
		for j in range(40, int(end.length())-32, 24):
			for d in [-1,1]:
				var p: Vector2 = end.normalized()*(j+rng.randf_range(-6.,6.))+side*d*rng.randf_range(16.,28.)
				if _lot(p,5.,rng.randf_range(-PI,PI)): _tree()
	# A second layer behind the orchards. It only occupies empty sites.
	for i in range(28,1570,57):
		for d in [1,-1]:
			var a := td.point_at(i, d*rng.randf_range(68.,116.))
			var p := Vector2(a.x,a.z)
			if p.x < -148. or p.length()>465.: continue
			var front := (td.pts[i]-a).slide(Vector3.UP)
			if _lot(p,13.,atan2(front.x,front.z)): _cottage(i)
	# Central observatory is an open pavilion. All five roads meet below it.
	frame = Transform3D(Basis.IDENTITY,Vector3.UP*Plan.ground(Vector2.ZERO))
	for k in 3:
		var rot := Basis(Vector3.UP,k*TAU/3.)*Basis(Vector3.RIGHT,.76)
		for j in 42:
			var a := TAU*j/42.
			var z := a+TAU/42.
			var anchor := Vector3.UP*41.
			_beam(anchor+rot*Vector3(cos(a),sin(a),0)*21.,anchor+rot*Vector3(cos(z),sin(z),0)*21.,.68,[ROSE,AQUA,GOLD][k],true)
	_put(2,Vector3.UP*41.,Vector3.ONE*8.,GOLD,Basis.IDENTITY,true)
	_flush()

func _lot(p:Vector2,rad:float,yaw:float) -> bool:
	if not b.clear_site(p,rad): return false
	frame = Transform3D(Basis(Vector3.UP,yaw),Vector3(p.x,Plan.ground(p),p.y))
	return true

func _portal(idx:int,j:int) -> void:
	_place(idx)
	var tint: String = [SAFFRON,AQUA,ROSE][j]
	for d in [-1,1]:
		var post := Vector3(17.6*d,5.,0.)
		_put(0,post,Vector3(2.2,18,2.2),NIGHT)
		_put(0,post+Vector3.BACK*1.22,Vector3(.8,15,.24),tint,Basis.IDENTITY,true)
		for k in 3:
			_put(0,post+Vector3(0,4.+1.6*k,0),Vector3(3.2,.46,3.2),tint)
		if b.def.explore:
			var v := frame*Vector3(17.6*d,0,0)
			b.obstacles.append(Vector3(v.x,v.z,1.7))
	_put(0,Vector3.UP*12,Vector3(35.6,4.1,1.9),NIGHT)
	for h in [10.,14.]: _put(0,Vector3.UP*h,Vector3(36,.31,2.11),tint,Basis.IDENTITY,true)
	for x in [-14,14]:
		_halo_at(Vector3(x,12,1.1),1.24,tint)
	var label := Label3D.new()
	label.font = preload("res://assets/fonts/LilitaOne-Regular.ttf")
	label.font_size = 104
	label.pixel_size = .024
	label.outline_size = 5
	label.text = Plan.NAMES[j].to_upper()
	label.transform = frame*Transform3D(Basis.IDENTITY,Vector3(0,12,1.1))
	label.modulate = Color(IVORY)
	b.root.add_child(label)

func _halo_at(at:Vector3,r:float,tint:String) -> void:
	for j in 32:
		var a := j*TAU/32.
		var z := a+TAU/32.
		_beam(at+Vector3(cos(a),sin(a),0)*r,at+Vector3(cos(z),sin(z),0)*r,maxf(.16,r*.025),tint,true)

func _tree() -> void:
	var h := rng.randf_range(7.,16.)
	# Thick ground cover at the foot of each tree hides the terrain seam.
	# Vary by position so the extra foliage consumes no layout RNG.
	var spin := frame.origin.x*.047+frame.origin.z*.036
	var frost := frame.origin.z < -105.
	var bay := not frost and frame.origin.x < -173.
	for j in 3:
		var turn := Basis(Vector3.UP,spin+j*TAU/3.)
		var at := turn.x*2.54
		var radius := 1.75+.39*sin(spin+j)
		var tint: String = ["258568","53a23c","73b342"][j]
		if frost: tint = ["84a9ec","beddfc","eefaff"][j]
		elif bay: tint = ["198381","1e6179","358d7e"][j]
		_put(2,at,Vector3(radius,radius*.87,2.3),tint,turn)
		if frost: continue
		# Flared tulips use the low-poly frustum, inverted over the leaves.
		for k in 1+(j%2):
			var flower := at+turn.x*.76+turn.z*(k-.5)*1.53+Vector3.UP*radius*.73
			_put(3,flower,Vector3(.5,.81,.5),[ROSE,"ffcb36",IVORY][(j+k)%3],turn*Basis(Vector3.BACK,PI-.26),bay)

	_put(1,Vector3.UP*h*.27,Vector3(.7,h*.95,.7),"83533a")
	if frame.origin.z < -105.:
		for j in 3:
			var w := 5.-j
			_put(3,Vector3.UP*(h*.46+j*3.),Vector3(w,h*.53,w),PINE)
			_put(3,Vector3.UP*(h*.58+j*3.),Vector3(w*.84,h*.39,w*.84),"eefaff")
	elif frame.origin.x < -173.:
		for j in 7:
			var fan := Basis(Vector3.UP,j*TAU/7.)
			var rot := fan*Basis(Vector3.BACK,.36+.14*sin(spin+j))
			var crown := Vector3.UP*h*.69
			var leaf: String = "33b895" if j%2 else "17988a"
			_put(2,crown+rot.x*2.31,Vector3(2.95,.55,1.19),leaf,rot)
			var tip := fan*Basis(Vector3.BACK,-.52)
			_put(2,crown+rot.x*4.45+tip.x*1.37,Vector3(2.12,.4,.92),leaf,tip)
			if j%2: _put(2,crown+fan.x*.92-Vector3.UP*.66,Vector3.ONE*.66,SAFFRON)
		_put(1,Vector3.UP*h*.42,Vector3(.8,.61,.8),AQUA,Basis.IDENTITY,true)
	else:
		var hue: String = ["338742","68b338","e28726","ec6357"][rng.randi_range(0,3)]
		_put(2,Vector3.UP*h*.76,Vector3(4.3,h*.44,4.3),hue)
		for sign_x in [-1,1]:
			_put(2,Vector3(2.5*sign_x,h*.61,1.),Vector3(2.73,h*.24,3.3),hue)
		_put(2,Vector3.UP*.36,Vector3(3.4,1.4,3.4),"55a340")
		for j in 5:
			var a := TAU*j/5.
			_put(2,Vector3(cos(a)*3.72,h*.7+sin(a*3.),sin(a)*3.72),Vector3.ONE*.52,"ffe676")

func _cottage(i:int) -> void:
	var frost := frame.origin.z < -105.
	var paint: String = ["e06348","f5af37","2fa492"][(i/57)%3]
	var roof := "4861a5" if frost else "c94639"
	_put(0, Vector3.UP*2., Vector3(13.,14.,11.), paint)
	_put(0, Vector3.UP*5., Vector3(13.5,.53,11.5), IVORY)
	_put(0, Vector3.UP*10., Vector3(8.,3.7,10.), paint)
	_put(0, Vector3.UP*3., Vector3(3.2,6.4,11.4), NIGHT)
	_put(0, Vector3(4.,10.,-2.), Vector3(2.,9.,2.), "974f3c")
	_put(0, Vector3(4.,14.7,-2.), Vector3(2.4,.68,2.4), IVORY)
	for d in [-1,1]:
		var rot := Basis(Vector3.BACK,-d*.56)
		_put(0,Vector3(d*4.,10.65,0),Vector3(10.,1.4,13.),roof,rot)
		if frost: _put(0,Vector3(d*4.,11.33,0),Vector3(10.2,.85,13.3),"e6f5ff",rot)
		for y in [3.,7.2]:
			var pane := Vector3(4.21*d,y,5.65)
			_put(0,pane,Vector3(2.6,2.85,.44),IVORY)
			_put(0,pane+Vector3.BACK*.26,Vector3(2.,2.25,.25),"ffbd53" if frost else NIGHT,Basis.IDENTITY,frost)
			_put(0,pane+Vector3.BACK*.41,Vector3(.23,2.3,.15),IVORY)
		for j in 3:
			_put(0, Vector3(d*(3.8+j*2.9),.1,8.),Vector3(.54,4.7,.52),IVORY)
		for y in [1.,1.94]:
			_put(0, Vector3(d*6.75,y,8.),Vector3(6.3,.43,.23),IVORY)

func _windmill() -> void:
	_put(3,Vector3.UP*21,Vector3(23,57,23),IVORY)
	for k in 14:
		var a := Basis(Vector3.UP,k*TAU/14.)
		_put(0,a.z*17.4+Vector3.UP*14,Vector3(3.,9.,1.6),NIGHT,a)
		_put(0,a.z*18.3+Vector3.UP*14,Vector3(1.9,7.,.43),"ffc851",a,true)
	for j in 5:
		var w := 21.-j*2.86
		_put(1,Vector3.UP*(4.+9.*j),Vector3(w,1.7,w),"d85c38")
	_put(3,Vector3.UP*53,Vector3(15,16,15),RED)
	_put(2,Vector3.UP*62,Vector3.ONE*3.,SAFFRON)
	var rotor := Node3D.new()
	rotor.transform = frame*Transform3D(Basis.IDENTITY,Vector3(0,39,14))
	b.root.add_child(rotor)
	rotor.create_tween().set_loops().tween_property(rotor,"rotation:z",-TAU,15.).as_relative()
	var fixed := chunks
	chunks = {}
	var old := frame
	frame = Transform3D.IDENTITY
	for j in 6:
		var turn := Basis(Vector3.BACK,TAU*j/6.)
		_beam(Vector3.ZERO,turn.y*29.,.58,"6a3f30")
		_put(0,turn.y*18.,Vector3(6.,20.,1.),SAFFRON,turn)
		for k in 4:
			_put(0,turn.y*(10.+k*5.)+Vector3.BACK*.55,Vector3(5.,3.66,.29),IVORY,turn)
	_put(2,Vector3.ZERO,Vector3.ONE*4.,RED)
	_flush(rotor)
	chunks = fixed
	frame = old

func _citadel() -> void:
	for j in range(-2,3):
		var h := 92.-absf(j)*21.
		var p := Vector3(14*j,0,0)
		_put(1,p+Vector3.UP*(h*.5-5.),Vector3(10,h+10.,10),"7996cd")
		for y in range(6,int(h),10):
			_put(1,p+Vector3.UP*y,Vector3(10.7,1.8,10.7),IVORY)
			for k in 10:
				var rot := Basis(Vector3.UP,k*TAU/10.)
				_put(0,p+rot.z*9.8+Vector3.UP*(y+4.),Vector3(2.2,4.3,.6),"ffc668",rot,true)
		_put(3,p+Vector3.UP*(h+12.),Vector3(14,31,14),"334599")
		_put(2,p+Vector3.UP*(h+28.),Vector3.ONE*2.95,SAFFRON)
		_put(1,p+Vector3.UP*h,Vector3(14.2,2.7,14.2),PEARL)

func _hotel() -> void:
	var h := rng.randf_range(39.,109.)
	var c: String = [ROSE,AQUA,GOLD][rng.randi_range(0,2)]
	_put(0,Vector3.UP*(h*.5-4.),Vector3(21,h+8.,21),NIGHT)
	for j in range(6,int(h),7):
		_put(0,Vector3.UP*j,Vector3(21.6,.43,21.6),c,Basis.IDENTITY,true)
		for k in 4:
			var rot := Basis(Vector3.UP,k*PI/2.)
			for m in range(-2,3):
				if rng.randf()<.62:
					_put(0,Vector3.UP*(j-3)+rot*Vector3(m*3.8,0,10.58),Vector3(2.4,2.5,.2),"ffd29d",rot,true)
	_put(0,Vector3.UP*h,Vector3(22,2.,22),c,Basis.IDENTITY,true)

func _orbit() -> void:
	for d in [-1,1]:
		_beam(Vector3(d*23,-5,0),Vector3.UP*64,2.,NIGHT)
	# Spin the lit rim about its local axle, keeping the pylons fixed.
	var fixed := chunks
	var base := frame
	chunks = {}
	var pivot := Node3D.new()
	pivot.name = "RivieraWheel"
	pivot.transform = frame*Transform3D(Basis.IDENTITY,Vector3(0,64,3))
	b.root.add_child(pivot)
	frame = Transform3D.IDENTITY
	var wheel := Vector3.ZERO
	for r in [44.,49.,12.]: _halo_at(wheel,r,ROSE if r==49. else AQUA)
	for k in 20:
		var tip := wheel+Basis(Vector3.BACK,k*TAU/20.).y*46.
		_beam(wheel,tip,.47,GOLD,true)
		_put(2,tip,Vector3(3.9,4.1,3.9),ROSE if k%2 else AQUA,Basis.IDENTITY,true)

	_flush(pivot)
	chunks = fixed
	frame = base
	pivot.create_tween().set_loops().tween_property(pivot,"rotation:z",TAU,48.).as_relative()

func _air_lantern(j:int) -> void:
	var fixed := chunks
	var base := frame
	chunks = {}
	var balloon := Node3D.new()
	balloon.name = "Lantern"+str(j)
	balloon.transform = frame
	b.root.add_child(balloon)
	frame = Transform3D.IDENTITY
	var hue: String = [SAFFRON,ROSE,AQUA][j%3]
	_put(2,Vector3.ZERO,Vector3(9,11,9),hue)
	_put(1,Vector3.ZERO,Vector3(9.15,3.,9.15),IVORY)
	_put(1,Vector3.DOWN*14,Vector3(2.45,3.5,2.45),"a76439")
	for d in [-1,1]: _beam(Vector3(d*2,-14,0),Vector3(d*4,-8,0),.26,NIGHT)

	_flush(balloon)
	chunks = fixed
	frame = base
	var drift := balloon.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	var span := 7.+float(j%5)
	drift.tween_property(balloon,"position",base.origin+Vector3(13.,7.+j%4,4.),span)
	drift.tween_property(balloon,"position",base.origin,span)
