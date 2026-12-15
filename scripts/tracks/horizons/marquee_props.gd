extends "res://scripts/tracks/horizons/wayfarer_props.gd"
## A distinct district and a visible gate for each of the four new routes.
func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	match b.def.marquee:
		0: _apiary()
		1: _palace()
		2: _marina()
		3: _sands()
	_flush()

func _halo(center: Vector3, r: float, n: int, width: float, color: String, lit := true) -> void:
	for i in n:
		var a := TAU*i/n
		var z := a+TAU/n
		_beam(center+Vector3(cos(a),sin(a),0)*r,center+Vector3(cos(z),sin(z),0)*r,width,color,lit)

func _apiary() -> void:
	for i in [94,642,1090,1564,2081]:
		_place(i)
		_arch(22,20,1.4,"69323d",HONEY)
		for k in range(-2,3):
			var p := Vector3(k*6.7,22-abs(k)*1.3,0)
			_halo(p,4.3,6,.65,HONEY)
			if k%2==0: _daisy(p,3.35,PEARL)
	for i in range(72,td.n-50,34):
		for d in [-1,1]:
			if not _site(i,d*rng.randf_range(28,44),10.): continue
			if (i+d)%5==0:
				var h := rng.randf_range(1.,1.48)
				_put(1,Vector3.ZERO,Vector3(7,16,7),"78422d")
				for j in 6:
					var r := 8.8-.203*j*j
					_put(2,Vector3.UP*(5+j*3)*h,Vector3(r,4*h,r),HONEY if j%2 else "f68421")
				_disc(Vector3(0,8*h,8.1),3.2,1.4,"61332c")
				_halo(Vector3(0,8*h,8.9),3.4,12,.42,PEARL)
				_daisy(Vector3(0,19*h,4),3.6,"ff7896")
			else:
				var h := rng.randf_range(7,19)
				_beam(Vector3.DOWN*6,Vector3.UP*h,.53,"23854e")
				_daisy(Vector3.UP*h,rng.randf_range(4,7),["fffdd8","fa71a1","d092fe"][(i+1)%3])
				for k in [-1,1]:
					_put(2,Vector3(2*k,h*.43,0),Vector3(3.7,1.1,1.55),"72ca42",Basis(Vector3.BACK,k*.48))

func _palace() -> void:
	for i in [115,724,1010,1444,1966,2202]:
		for j in 3:
			_place(i+j*15)
			_arch(22,23,.95,"4f418a","7eeaff")
			for d in [-1,1]:
				_put(1,Vector3(21*d,0,0),Vector3(1.6,24,1.6),"94bde9")
				_put(3,Vector3(21*d,19,0),Vector3(3,17,3),"7feafd")
		_place(i)
		var hub := Vector3(0,23,1)
		for j in 6:
			var rot := Basis(Vector3.BACK,TAU*j/6)
			_beam(hub,hub+rot*Vector3.UP*7,.28,IVORY,true)
			for d in [-1,1]:
				_beam(hub+rot*Vector3.UP*3,hub+rot*Vector3(2*d,5,0),.28,IVORY,true)
	for i in range(50,td.n-60,61):
		for d in [-1,1]:
			if not _site(i,d*rng.randf_range(36,66),13.): continue
			var h:=rng.randf_range(19,61)
			_put(1,Vector3.UP*(h*.5-6),Vector3(9,h+12,9),"7388cd")
			for y in range(4,int(h),9):
				_put(1,Vector3.UP*y,Vector3(9.5,1.2,9.5),"cab9ff")
				for j in 8:
					var rot := Basis(Vector3.UP,TAU*j/8)
					_put(0,rot*Vector3(0,y-3.3,8.92),Vector3(1.9,4.25,.58),PEARL,rot,true)
			_put(1,Vector3.UP*h,Vector3(10.25,2.2,10.25),"9defff",Basis.IDENTITY,true)
			_put(3,Vector3.UP*(h+12),Vector3(10.6,23,10.6),"543593")
			_put(2,Vector3.UP*(h+24),Vector3.ONE*2.1,PEARL,Basis.IDENTITY,true)

func _marina() -> void:
	const ROSE := "ff448d"
	for i in [99,440,974,1440,1846,2240]:
		for j in 5:
			_place(i+j*9)
			var col := MINT if j%2 else ROSE
			for d in [-1,1]:
				_beam(Vector3(d*25,-7,0),Vector3(d*16,15,0),1.1,col,true)
				_beam(Vector3(d*16,15,0),Vector3(0,20,0),1.1,col,true)
				_put(0,Vector3(d*16,15,0),Vector3(3,3,2),HONEY,Basis(Vector3.BACK,.785),true)
	for i in range(70,td.n-40,47):
		for d in [-1,1]:
			if not _site(i,d*rng.randf_range(41,65),18.): continue
			var accent := ROSE if i%2 else MINT
			var h:=rng.randi_range(4,12)
			_put(0,Vector3(0,h*4-7,0),Vector3(21,h*8+14,18),"251944")
			for j in h:
				_put(0,Vector3(0,j*8+5,0),Vector3(22.2,1,19.2),accent,Basis.IDENTITY,true)
				for k in range(-2,3):
					_put(0,Vector3(k*4,j*8+1,0),Vector3(2.4,4.8,18.2),"ffb14b" if rng.randf()<.33 else "5541aa",Basis.IDENTITY,true)
			_halo(Vector3.UP*(h*8+9),9,4,1.,HONEY)
			_halo(Vector3.UP*(h*8+9),6,4,.57,accent)

func _sands() -> void:
	for i in [102,367,824,1144,1517,2018,2300]:
		_place(i)
		for d in [-1,1]:
			var x: float = 23*d
			_put(0,Vector3(x,5,0),Vector3(11,41,11),"a5522a")
			for h in [1,4,17,24]:
				_put(0,Vector3(x,h,0),Vector3(12,1.6,12),JADE)
				_put(0,Vector3(x,h+1,0),Vector3(12.5,.6,12.5),HONEY)
			_put(3,Vector3(x,31,0),Vector3(7,12,7),GOLD)
			for k in range(1,5):
				_put(0,Vector3(5*k*d,21,0),Vector3(4.9,1.1*k,5),JADE,Basis(Vector3.BACK,d*.18))
		_disc(Vector3.UP*22,6.1,2.5,HONEY,true)
		_halo(Vector3.UP*22,7.8,24,.6,GOLD)
		for j in 12:
			var rot := Basis(Vector3.BACK,TAU*j/12)
			_put(3,Vector3.UP*22+rot*Vector3.UP*9,Vector3(1,4,1),HONEY,rot)
	for i in range(70,td.n-40,78):
		for d in [-1,1]:
			if not _site(i,d*rng.randf_range(65,110),43.): continue
			for j in 10:
				var w := 60.-j*6
				_put(0,Vector3.UP*(j*5-4),Vector3(w,8,w),"ed994d" if j%3 else "c66d37")
			_put(3,Vector3.UP*46,Vector3(5,8,5),HONEY)
