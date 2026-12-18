extends "res://scripts/tracks/horizons/wayfarer_props.gd"
## The props use the Horizons grid for culling. Moving pieces have local batches
## and a tween tied to their parent, so leaving the race stops every animation.
const VERMILION := "ed4734"
const TILE := "155255"
const SKY := "2ce8fb"
const PINK := "ff397c"
const PLUM := "422678"

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed + 26
	if b.def.finale == 0:
		_gardens()
	else:
		_arcade()
	_flush()

func _gardens() -> void:
	for i in [135,686,1090,1610,2010]:
		_place(i)
		for d in [-1,1]:
			for x in [16.,21.]:
				var post := Vector3(d*x,3.,0)
				_put(1,post,Vector3(.88,28,.88),VERMILION)
				_put(1,post-Vector3.UP*3.,Vector3(1.36,6.,1.36),TILE)
				for y in [6,9,12]:
					_put(1,post+Vector3.UP*y,Vector3(1.,.58,1.),HONEY)
			for j in 3:
				var lantern := Vector3(d*(8.+3*j),10.+j*.5,0)
				_beam(lantern,lantern+Vector3.UP*4.3,.07,TILE)
				_put(2,lantern,Vector3(1.17,1.48,1.17),"ffab48" if j==1 else "ff5f42",Basis.IDENTITY,true)
				for h in [-1,1]:
					_put(1,lantern+Vector3.UP*h*1.31,Vector3(.65,.39,.65),TILE)
		_put(0,Vector3.UP*14,Vector3(47,1.14,1.6),VERMILION)
		_put(0,Vector3.UP*16,Vector3(46,2.1,4),TILE)
		_put(0,Vector3.UP*15.1,Vector3(46.6,.46,4.3),HONEY)
		for d in [-1,1]:
			_put(0,Vector3(d*22,16.8,0),Vector3(10,1.62,4),TILE,Basis(Vector3.BACK,d*.19))
		_disc(Vector3(0,15,2.4),2.5,.55,VERMILION)
		_daisy(Vector3(0,15,2.84),1.6,IVORY)
	for i in [94,185,382,488,734,1160,1710,2046,2270]:
		_place(i)
		var submerged: bool = i in [382,488]
		_koi(Vector3(1,8.1 if submerged else 22.,0),.38 if submerged else 1.,i%3==0)
	for i in range(42,td.n,43):
		for side in [-1,1]:
			if not _site(i,side*rng.randf_range(27.,36.),9.): continue
			_put(1,Vector3.UP*1.7,Vector3(.5,14,.63),"6d3940")
			for j in 4:
				var branch := Basis(Vector3.UP,j*1.9)
				var tip := branch.z*3.4 + Vector3.UP*(7.7+j*1.25)
				_beam(Vector3.UP*5.,tip,.35,"733f47")
				_put(2,tip,Vector3(4.1,2.64,4.1),["ec6691","fa8ca8","ffb7be","ffe1cd"][j])
	for i in range(68,td.n,218):
		for side in [-1,1]:
			if not _site(i,side*68.,23.): continue
			_pagoda(3 if side == 1 else 5)

func _pagoda(tiers: int) -> void:
	_put(1,Vector3.DOWN*4.,Vector3(14,13,14),TILE)
	for floor_id in tiers:
		var r := 15.-floor_id*1.6
		var at := Vector3.UP*(6.+floor_id*9.)
		_put(1,at,Vector3(r*.7,10.,r*.7),VERMILION)
		for j in 12:
			var turn := Basis(Vector3.UP,TAU*j/12.)
			_put(0,at+turn.z*r*.70,Vector3(.26*r,4.3,.4),"ffca6c",turn,true)
		_put(1,at+Vector3.UP*3.,Vector3(r,1.,r),HONEY)
		_put(3,at+Vector3.UP*6.2,Vector3(r,6.,r),TILE)
	var top := Vector3.UP*(9.*tiers+9.)
	_put(1,top,Vector3(.54,12,.54),HONEY)
	_put(2,top+Vector3.UP*6.,Vector3.ONE*1.6,GOLD)

func _koi(p: Vector3, size: float, blue: bool) -> void:
	var moving := Node3D.new()
	b.root.add_child(moving)
	moving.transform = frame*Transform3D(Basis(Vector3.UP,PI if blue else 0.).scaled(Vector3.ONE*size),p)
	var beat := moving.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	beat.tween_property(moving,"position:y",moving.position.y+3.*size,2.7)
	beat.tween_property(moving,"position:y",moving.position.y,2.7)
	var old := frame
	var fixed := chunks
	frame = Transform3D.IDENTITY
	chunks = {}
	var hue := "1578b1" if blue else VERMILION
	_put(2,Vector3.ZERO,Vector3(10.4,4.3,3.45),IVORY)
	_put(2,Vector3(6.1,.75,0),Vector3(4.36,3.25,3.05),hue)
	_put(2,Vector3(-2.,1.,0),Vector3(3.35,3.58,3.55),hue)
	_put(2,Vector3(-8,.25,0),Vector3(4.,2.8,2.43),hue)
	for d in [-1,1]:
		_put(2,Vector3(7.2,.9,d*2.97),Vector3(1.03,1.03,.44),IVORY)
		_put(2,Vector3(7.32,.98,d*3.29),Vector3(.72,.72,.28),INK)
		_put(2,Vector3(7.56,1.23,d*3.5),Vector3.ONE*.22,IVORY,Basis.IDENTITY,true)
		_put(2,Vector3(-12.7,d*1.72,0),Vector3(4.1,1.7,.54),HONEY,Basis(Vector3.BACK,-d*.57))
		_put(2,Vector3(1.7,-1.15,d*3.65),Vector3(3.,1.1,.64),HONEY,Basis(Vector3.BACK,.49))
	_flush(moving)
	chunks = fixed
	frame = old

func _arcade() -> void:
	# A lit half-pipe of alternating colours leading into the launch barrel.
	for start in [92,590,1140,1597,2180]:
		for j in 5:
			_place(start+j*15)
			var color := SKY if j%2 else PINK
			_arch(20.,18.,.92,PLUM,color)
			for d in [-1,1]:
				_put(1,Vector3(d*20,-4,0),Vector3(1.15,12,1.15),color,Basis.IDENTITY,true)
				_disc(Vector3(d*17.,8.,1.),1.6,.62,GOLD,true)
	for i in [150,535,946,1210,1640,2030,2300]:
		_place(i)
		var p := Vector3(-27 if i%3 else 27,54,0)
		_orrery(p,19.+i%6,SKY if i%3 else PINK)
	for i in range(55,td.n,67):
		for side in [-1,1]:
			if not _site(i,side*36.,11.): continue
			var c := SKY if (i/67+side)%2 else PINK
			var h := rng.randf_range(17.,44.)
			_put(1,Vector3.UP*(h*.5-5),Vector3(6,h+10,6),PLUM)
			for height in [h-8.,h-4.,h]:
				_put(1,Vector3.UP*height,Vector3(7,1.,7),c,Basis.IDENTITY,true)
			_put(2,Vector3.UP*(h+3.),Vector3(6.7,4.6,6.7),GOLD)
	for i in range(110,td.n,108):
		_place(i)
		for side in [-1,1]:
			var p := Vector3(side*rng.randf_range(44.,90.),rng.randf_range(36.,78.),0.)
			for j in 4:
				var turn := Basis(Vector3.BACK,PI*.5*j)
				_put(3,p+turn.y*3.6,Vector3(2.,8.,2.),"ffda63",turn,true)

func _orrery(p: Vector3, r: float, hue: String) -> void:
	_put(2,p,Vector3.ONE*r,hue)
	var rotor := Node3D.new()
	b.root.add_child(rotor)
	rotor.transform = frame*Transform3D(Basis(Vector3.BACK,.33)*Basis(Vector3.RIGHT,-.34),p)
	var fixed := chunks
	var old := frame
	frame = Transform3D.IDENTITY
	chunks = {}
	for orbit in [1.28,1.39,1.64]:
		var ring := U.torus(orbit*r-.64,orbit*r+.64)
		rotor.add_child(U.mesh_node(ring,U.emissive(Color(GOLD if orbit<1.6 else IVORY),1.25)))
	for j in 5:
		var turn := Basis(Vector3.UP,j*TAU/5.)
		_put(2,turn.x*r*1.64,Vector3.ONE*(1.3 if j else 3.),IVORY)
	_flush(rotor)
	var spin := rotor.create_tween().set_loops()
	spin.tween_method(func(a: float): rotor.basis = old.basis*Basis(Vector3.BACK,.33)*Basis(Vector3.RIGHT,-.34)*Basis(Vector3.UP,a),0.,TAU,15.)
	frame = old
	chunks = fixed
