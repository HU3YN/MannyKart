extends "res://scripts/tracks/horizons/wayfarer_props.gd"

const OAK := "653a34"
const HAZEL := "af5b30"
const GLAZE := "ec5736"
const BEESWAX := "ffc453"
const TEAL := "137978"
const PANE := "294259"
const FOAM := "fff7da"
const LEAF := "3f9d50"
const FACE := Vector3.BACK

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed+49
	_mill()
	_balloon_fleet()
	for i in [646,1090,1564,2081]:
		_place(i)
		_arch(21,18,1.,OAK,BEESWAX)
		for j in range(-2,3):
			var p := Vector3(j*5.93,19.8-j*j*.91,0)
			_halo(p,3.54,6,.49,BEESWAX,false)
			if j%2==0: _daisy(p,2.53,FOAM)
	# The cut into the river stays open so the surface and boost are visible.
	for i in range(74,td.n-35,33):
		if i>145 and i<588: continue
		for d in [-1,1]:
			if not _site(i,d*rng.randf_range(30,46),10.): continue
			if i>640 and (i+d)%5==0:
				_skep()
			else:
				_blossom(rng.randf_range(7.,15.),["fffddf","eb725b","e89bcc","ffd132"][rng.randi_range(0,3)])
	_verges()
	_flush()

func _blossom(h: float,c: String) -> void:
	var tilt := Basis(Vector3.BACK,rng.randf_range(-.38,.38))
	var tip := tilt*Vector3.UP*h
	_beam(Vector3.DOWN*3,tip,h*.044,LEAF)
	_daisy(tip,h*.36,c)
	for d in [-1,1]:
		var rot := tilt*Basis(FACE,d*.93)
		_put(2,tip*.33+rot*Vector3.UP*h*.16,Vector3(.102,.25,.076)*h,"82bf40",rot)

func _skep() -> void:
	_put(1,Vector3(0,-4,0),Vector3(5.9,12,5.9),OAK)
	for j in 7:
		var w := 8.7-.153*j*j
		_put(2,Vector3.UP*(2.4+j*2.55),Vector3(w,3.15,w),BEESWAX if j%2 else "ea8f29")
	_disc(Vector3(0,6.1,8.53),2.6,.77,OAK)
	_halo(Vector3(0,6.1,8.97),2.72,16,.42,FOAM,false)
	_put(0,Vector3(0,3.3,9.33),Vector3(7,.62,3.68),HAZEL)
	_daisy(Vector3(0,17.,2.),3.,FOAM)

func _verges() -> void:
	for i in range(65,td.n-42,9):
		if b.spans.in_gap(i,13) or b.spans.depths[i]>0.: continue
		for d in [-1,1]:
			_place(i,d*(td.hw[i]+rng.randf_range(6.5,9.)))
			var p := frame.origin
			if b.track_dist_at(p.x,p.z)<15.: continue
			frame.origin.y = b.height_at(p.x,p.z)
			_put(2,Vector3.DOWN*.54,Vector3(2.83,rng.randf_range(1.7,2.95),5.4),"489e4c")
			for j in 4:
				var loc := Vector3(rng.randf_range(-1.6,1.6),rng.randf_range(1.3,2.2),j*2.-3.)
				var c: String = [FOAM,"f7835f","ffe46a"][rng.randi_range(0,2)]
				_put(2,loc,Vector3(.56,.49,.6),c)
			if rng.randf()<.21:
				_place(i,d*28.)
				p = frame.origin
				if b.track_dist_at(p.x,p.z)<22. or b._occupied(Vector2(p.x,p.z)): continue
				frame.origin.y = b.height_at(p.x,p.z)
				var h := rng.randf_range(5.,10.)
				_put(1,Vector3.UP*(h*.4),Vector3(.66,h*1.25,.66),OAK)
				for j in 4:
					var rot := Basis(Vector3.UP,j*TAU/3.)
					var q := Vector3.UP*(h+3.) if j==3 else Vector3.UP*h+rot.x*2.8
					_put(2,q,Vector3(4.3,4.8,4.3),"79b737" if j==3 else "489449")

func _mill() -> void:
	# The mill sits beyond the hairpin on the north bank. All dimensions in metres.
	frame = Transform3D(Basis(Vector3.UP,.11),Vector3(-13,10,-213))
	b.building_sites.append(Rect2(-96,-263,161,106))
	var base := frame
	_put(0,Vector3(2,-19,0),Vector3(117,41,49),OAK)
	_put(0,Vector3(2,1,0),Vector3(118,3,50),LEAF)
	_put(0,Vector3(-10,22,0),Vector3(64,41,32),FOAM)
	for y in [4,19,37,43]:
		_put(0,Vector3(-10,y,0),Vector3(65,1.9,34),OAK)
		_put(0,Vector3(-10,y+1.,0),Vector3(65.3,.38,34.2),BEESWAX)
	for x in range(-40,21,10):
		_put(0,Vector3(x,23,16.6),Vector3(1.5,40,1.3),HAZEL)
		if x==20: continue
		for y in [12,28]:
			var p := Vector3(x+5,y,17)
			_put(0,p,Vector3(6,9,.73),TEAL)
			_put(0,p+FACE*.44,Vector3(4.65,7.48,.49),PANE)
			_put(0,p+FACE*.71,Vector3(.36,7.43,.25),FOAM)
			_put(0,p+FACE*.72,Vector3(4.6,.36,.26),FOAM)
			_put(0,p+Vector3(0,-4.4,1.),Vector3(7.,1.,2.),HAZEL)
			_put(2,p+Vector3(0,-3.51,1.5),Vector3(3.32,.78,1.),LEAF)
	# Clay roof with overlapping eaves and curved ridge tiles.
	for d in [-1,1]:
		for j in 8:
			_put(0,Vector3(-10,42.+j*1.92,d*(19.-j*2.55)),Vector3(72,1.85,3.95),GLAZE if j%2 else "da422a",Basis(Vector3.RIGHT,d*.64))
		_beam(Vector3(-46,41,d*20),Vector3(26,41,d*20),1.14,OAK)
	_beam(Vector3(-46,57,0),Vector3(26,57,0),1.48,BEESWAX)
	# Roof skep and its flower medallion.
	frame.origin = base*Vector3(-14,53,-4)
	frame.basis = base.basis.scaled_local(Vector3.ONE*1.92)
	_skep()
	frame = base
	for d in [-1,1]:
		var p := Vector3(6+d*4,56.,-6.)
		_put(1,p,Vector3(2.7,21+d*5,2.7),TEAL)
		_put(1,p+Vector3.UP*(10.5+d*2.5),Vector3(3.6,1.86,3.6),BEESWAX)
	for j in 3:
		var p := Vector3(-10+j*7.,42.-absf(j-1)*3.,20.8)
		_disc(p,4.,1.88,TEAL)
		_halo(p+FACE*1.1,4.25,6,.62,BEESWAX,false)
		_daisy(p+FACE*1.32,3.24,FOAM)
	# Spillway and wheel house.
	_put(0,Vector3(32,23,0),Vector3(26,47,26),TEAL)
	_put(0,Vector3(32,46,2),Vector3(29,3,35),BEESWAX)
	_put(0,Vector3(32,49,1),Vector3(30,3,35),GLAZE)
	for x in [23,41]:
		_put(1,Vector3(x,50,0),Vector3(1,11,1),OAK)
		_put(2,Vector3(x,56,0),Vector3.ONE*1.66,BEESWAX)
	var wheel := Node3D.new()
	wheel.name = "MillWheel"
	b.root.add_child(wheel)
	wheel.transform = base*Transform3D(Basis.IDENTITY,Vector3(34,23,18))
	var keep := chunks
	chunks={}
	frame=Transform3D.IDENTITY
	for d in [-1,1]:
		var hub := Vector3(0,0,3.3*d)
		_halo(hub,21.,56,1.04,OAK,false)
		_halo(hub,19.,56,.55,BEESWAX,false)
		for j in 12:
			var rot := Basis(FACE,TAU*j/12.)
			_beam(hub,hub+rot*Vector3.UP*21.,.78,HAZEL)
			_put(2,hub+rot*Vector3.UP*20.8,Vector3.ONE*1.2,BEESWAX)
	for j in 24:
		var rot := Basis(FACE,TAU*j/24.)
		_put(0,rot*Vector3.UP*21.,Vector3(.85,4.3,8.),"bc5d2e",rot)
	_disc(Vector3.ZERO,4.9,10,OAK)
	_disc(Vector3.BACK*5.1,3.8,1.,BEESWAX)
	_daisy(FACE*6.,3.3,FOAM)
	_flush(wheel)
	wheel.create_tween().set_loops().tween_property(wheel,"rotation:z",-TAU,21.).as_relative()
	frame=base
	chunks=keep
	var water := ShaderMaterial.new()
	water.shader = preload("res://assets/tracks/platinum/honeybell/spillway.gdshader")
	var sheet := QuadMesh.new()
	sheet.size = Vector2(10,45)
	var falls := U.mesh_node(sheet,water)
	falls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(falls)
	falls.transform=base*Transform3D(Basis.IDENTITY,Vector3(41,24,13.7))
	for j in 10:
		_put(2,Vector3(32+j*2.1,2.3,20.+sin(j)*3),Vector3(3.7,rng.randf_range(1.,3.1),3.7),"bcf7ed")

# One reusable sculpted, striped balloon envelope. Duplicate the boundary
# rings to keep the cocoa and yellow fabric panels crisp at every distance.
func _envelope() -> ArrayMesh:
	var mb := MB.new()
	for row in 32:
		var dye := "502f34" if row in [6,7,8,9,13,14,15,16] else "ffb72e"
		for j in 65:
			var a := j*TAU/64.
			var outward := Vector3(sin(a),0,cos(a))
			var fluting := 1.+.011*cos(a*16.)
			for k in 2:
				var t := (row+k)*PI/32.-PI*.5
				var n := outward*cos(t)+Vector3.UP*sin(t)
				var p := outward*cos(t)*fluting*(1.+.145*sin(t))*9.+Vector3.UP*10.*sin(t)
				var idx := mb.add(p,n,Vector2.ZERO,Color(dye).srgb_to_linear())
				if k==1 and j>0: mb.quad(idx-3,idx-2,idx,idx-1)
	return mb.commit()

func _balloon_fleet() -> void:
	var balloon := _envelope()
	var saved := chunks
	for site in [[Vector3(40,50,-160),-.41,.98],[Vector3(-68,67,-193),.41,.86],
			[Vector3(139,46,101),2.94,.85],[Vector3(-97,67,240),1.74,1.22],
			[Vector3(-139,59,118),.98,1.1],[Vector3(-275,60,-141),.3,1.36]]:
		var craft := Node3D.new()
		craft.name = "BumbleBalloon"
		b.root.add_child(craft,true)
		craft.transform=Transform3D(Basis(Vector3.UP,site[1]).scaled_local(Vector3.ONE*site[2]),site[0])
		craft.add_child(U.mesh_node(balloon,U.vcol_mat(.47)))
		frame=Transform3D.IDENTITY
		chunks={}
		for d in [-1,1]:
			# Plush ears, heart-shaped wings, cheeks and reflective eyes.
			_put(2,Vector3(10.3*d,2.4,0),Vector3(2.76,5.4,1.2),"fffdf0",Basis(FACE,-d*.77))
			_put(2,Vector3(10.4*d,-.78,0),Vector3(1.79,3.1,1.17),"abdfea",Basis(FACE,-d*1.52))
			_put(2,Vector3(2.48*d,3.05,8.68),Vector3(.68,.98,.41),"392139")
			_put(2,Vector3(2.48*d-.13,3.41,9.06),Vector3.ONE*.19,FOAM,Basis.IDENTITY,true)
			_put(2,Vector3(4.29*d,1.56,8.03),Vector3(.91,.48,.41),"fa7352",Basis(Vector3.UP,d*.49))
			_beam(Vector3(d*2.4,8,0),Vector3(d*4.1,12.,0),.23,OAK)
			_put(2,Vector3(d*4.1,12.,0),Vector3.ONE*.93,OAK)
			for s in [-1,1]:
				_beam(Vector3(4.*d,-5.4,3.*s),Vector3(1.85*d,-14,1.7*s),.115,OAK)
		for j in range(-4,4):
			var x := j*.29
			_beam(Vector3(x,1.42+.45*x*x,9.22),Vector3(x+.29,1.42+.45*(x+.29)*(x+.29),9.22),.146,OAK)
		_put(1,Vector3.DOWN*14.9,Vector3(2.63,2.87,2.63),HAZEL)
		_put(1,Vector3.DOWN*13.59,Vector3(2.88,.51,2.88),FOAM)
		_put(1,Vector3.DOWN*16.17,Vector3(2.68,.4,2.68),OAK)
		_flush(craft)
		var drift := craft.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		var period := rng.randf_range(4.4,6.8)
		drift.tween_property(craft,"position",craft.position+Vector3(2.,3.4,.9),period)
		drift.tween_property(craft,"position",craft.position,period)
	chunks=saved
