extends "res://scripts/tracks/horizons/landmarks.gd"
## Landmarks for the airfield, dig site, flooded city and high passes.
func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	match b.def.district:
		0: _port()
		1: _fossils()
		2: _ruins()
		3: _peaks()
	_flush()

func _port() -> void:
	for i in [122,403,901,1389,1642,2228]:
		_place(i)
		for d in [-1,1]:
			var p := Vector3(d*26,0,0)
			_put(1,p,Vector3(5,54,5),"ddeaf4")
			for y in [12,17,22]:
				_put(1,p+Vector3.UP*y,Vector3(5.12,2,5.12),RED)
			_put(1,p+Vector3.UP*27,Vector3(8.5,2,8.5),INK)
			_put(1,p+Vector3.UP*31,Vector3(7.6,6,7.6),LAGOON)
			for j in 12:
				var rot := Basis(Vector3.UP,TAU*j/12.)
				_put(0,p+rot*Vector3(0,31,7.33),Vector3(.37,6.,.46),IVORY,rot)
			_put(1,p+Vector3.UP*34,Vector3(8.4,1.3,8.4),IVORY)
			_put(1,p+Vector3.UP*38,Vector3(.34,9,.34),INK)
			_put(2,p+Vector3.UP*43,Vector3.ONE*1.18,RED,Basis.IDENTITY,true)
	# Airliners cross the flight path high overhead.
	for i in [167,705,1218,1855,2346]:
		_place(i)
		var aircraft := Node3D.new()
		b.root.add_child(aircraft)
		var side := 1 if i%2 else -1
		aircraft.transform = frame*Transform3D(Basis(Vector3.UP,side*.26),Vector3(side*62,54,0))
		var moving := aircraft.create_tween().set_loops()
		moving.tween_property(aircraft,"position",aircraft.position+frame.basis*Vector3(-side*230,16,0),17.)
		var cache := chunks
		chunks = {}
		frame = Transform3D(Basis(Vector3.UP,PI if side<0 else 0.),Vector3.ZERO)
		_put(2,Vector3.ZERO,Vector3(20,4.6,4.65),IVORY)
		_put(2,Vector3(-13,1.45,0),Vector3(5.4,2.22,3.5),INK)
		_put(2,Vector3(0,-1.3,0),Vector3(18,3.74,4.61),RED)
		for j in range(-4,5):
			_put(2,Vector3(j*2.28,1.1,0),Vector3(.73,.93,4.69-j*j*.03),LAGOON)
		_put(0,Vector3(15,5,0),Vector3(6,12,1.2),RED,Basis(Vector3.BACK,-.46))
		for d in [-1,1]:
			_put(0,Vector3(2,.3,10*d),Vector3(6,1,17),IVORY,Basis(Vector3.UP,d*.35))
			_put(0,Vector3(14,2,5*d),Vector3(4,1,10),RED)
			_put(1,Vector3(0,-2,11*d),Vector3(2,6,2),LAGOON,Basis(Vector3.BACK,PI/2))
		_flush(aircraft)
		chunks = cache

func _fossils() -> void:
	var bone := "ffdea3"
	for start in [96,605,1260,1897,2364]:
		for j in 7:
			_place(start+j*11)
			var h := 14.+sin(j*PI/6.)*5.
			_put(2,Vector3.UP*h,Vector3(3.3,2.2,6.3),bone)
			_put(3,Vector3.UP*(h+4.),Vector3(1.36,8,2.3),IVORY,Basis(Vector3.RIGHT,.45))
			for d in [-1,1]:
				var prev := Vector3(0,h,0)
				for k in range(1,10):
					var a := k*.194
					var pos := Vector3(d*19.6*sin(a),h*cos(a),sin(a)*3.)
					_beam(prev,pos,1.36-.061*k,bone)
					_put(2,pos,Vector3.ONE*(1.4-.061*k),bone)
					prev = pos
	for i in range(120,td.n-70,127):
		if not _reserve(i,48 if i%2 else -48,14.): continue
		var h := rng.randf_range(20,48)
		_put(1,Vector3(0,h*.5-9,0),Vector3(11,h+18,11),"ad4d38")
		for j in 4:
			_put(1,Vector3(0,h-2-j*5,0),Vector3(11.3,1.54,11.3),"e28442")
		_put(1,Vector3.UP*h,Vector3(14.,4,14.),"ffb454")
		var hub := Vector3(0,h,10)
		var old := hub
		for j in range(1,29):
			var a := j*.41
			var new_pos := hub+Vector3(cos(a),sin(a),.42)*(.92*j)
			_beam(old,new_pos,1.28,bone)
			old = new_pos

# Keep the upper colonnade past the narrow bend shared with the lower basin.
const COLONNADES := [117,297,590,759,991,1424,1715,1894,2220]

func _ruins() -> void:
	for start in COLONNADES:
		for d in [-1,1]:
			for j in 4:
				_place(start+j*12)
				var p := Vector3(d*20,0,0)
				_put(1,p,Vector3(2.6,33.,2.6),"396298")
				for h in [1.,13.,15.]:
					_put(1,p+Vector3.UP*h,Vector3(3.32,1.,3.32),HONEY)
					_put(1,p+Vector3.UP*(h+.63),Vector3(3.17,.26,3.17),MINT,Basis.IDENTITY,true)
				_put(0,p+Vector3.UP*17,Vector3(7,3,12.6),"23497c")
		_place(start)
		_arch(20.,17.,1.4,"253b78",MINT)
		for j in range(-2,3):
			_put(0,Vector3(j*4,19-abs(j),0),Vector3(2.54,2.54,2.54),HONEY,Basis(Vector3.BACK,PI/4),true)
	for i in [158,277,470,645,819,1383,1511,1689,1881,1978]:
		_school(i,-1 if i%2 else 1)
		_place(i)
		for d in [-1,1]:
			var hub := Vector3(11*d,11.+rng.randf_range(-1.,2.),rng.randf_range(-5,6))
			var c := "f595ed" if d<0 else "60f9ff"
			_put(2,hub,Vector3(3.,2.1,2.88),c)
			_put(1,hub+Vector3.DOWN*.83,Vector3(3.1,.65,3.1),c,Basis.IDENTITY,true)
			for j in range(-2,3):
				var tip := hub+Vector3(j*.86,-1,0)
				for k in 5:
					var q := tip+Vector3(.42*sin(float(k*2+j)),-.78,.1)
					_beam(tip,q,.134,c,true)
					tip = q

func _peaks() -> void:
	for i in range(122,td.n-32,77):
		for side in [-1,1]:
			_place(i)
			var hub := Vector3(side*rng.randf_range(24.,49.),rng.randf_range(15.,37.),0)
			var rot := Basis(Vector3.BACK,side*.37)
			var color: String = ["fe5867","faa831","05bac8","d84099"][(i+side)%4]
			var size := rng.randf_range(.6,1.4)
			for d in [-1,1]:
				var p := hub+rot*Vector3(2.08*d,1.3,.12)*size
				_put(0,p,Vector3(5.8,5.8,.42)*size,IVORY if d==1 else color,rot*Basis(Vector3.BACK,PI/4))
			_put(0,hub+rot*Vector3(0,-.8,0)*size,Vector3(8.78,8.78,.65)*size,color,rot*Basis(Vector3.BACK,PI/4))
			_put(0,hub+Vector3.BACK*.53*size,Vector3(3.5,3.5,.51)*size,GOLD,rot*Basis(Vector3.BACK,PI/4),true)
			var prev := hub+rot*Vector3(0,-6.,0)*size
			for j in 12:
				var p := prev+Vector3(1.1*sin(i+j*.62),-1.25,.4)*size
				_beam(prev,p,.125,IVORY)
				if j%3==0:
					_put(0,p,Vector3(2.4,.84,.26)*size,color,Basis(Vector3.BACK,.35))
				prev = p
	for i in [96,249,728,1023,1286,1545,2020,2300]:
		_place(i)
		for d in [-1,1]:
			_put(1,Vector3(d*18,4,0),Vector3(.35,32,.35),RED)
			_put(2,Vector3(d*18,20,0),Vector3.ONE*.82,GOLD)
		for j in range(-10,11):
			var v := Vector3(j*1.8,13+j*j*.059,0)
			_put(3,v,Vector3(.93,2.,.5),IVORY if j%2==0 else RED,Basis(Vector3.RIGHT,PI))
			_beam(v+Vector3(-1,1.-j*.06,0),v+Vector3(1.,1.+j*.06,0),.094,INK)
