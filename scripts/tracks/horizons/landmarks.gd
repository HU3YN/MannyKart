extends "res://scripts/tracks/horizons/festival.gd"
## Four final courses share the same instancing, culling and road-space helpers.
const LAGOON := "08617b"
const PEARL := "fff6cb"
const CORAL := "fc6652"
const JADE := "176567"
const HONEY := "ffba36"
const ONYX := "1b1636"
const MINT := "74fce5"

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	match b.def.name:
		"Coral Canopy": _reef()
		"Sunstone Steps": _temple()
		"Lantern Hollow": _grove()
		"Encore Avenue": _encore()
	_flush()


func _disc(p: Vector3, rad: float, thick: float, col: String, light := false) -> void:
	_put(1,p,Vector3(rad,thick,rad),col,Basis(Vector3.RIGHT,PI/2),light)


func _arch(width: float, height: float, radius: float, col: String, edge: String) -> void:
	for j in 24:
		var a := j*PI/24
		var z := a+PI/24
		var p := Vector3(width*cos(a),height*sin(a),0)
		var q := Vector3(width*cos(z),height*sin(z),0)
		_beam(p,q,radius,col)
		_beam(p+Vector3.BACK*radius,q+Vector3.BACK*radius,.21,edge,true)
		if j%3 == 0:
			_put(2,p,Vector3.ONE*radius*1.25,edge)

# Flying reef fish are parented to a single moving school, above the entire road.
func _school(at: int, side: int) -> void:
	_place(at)
	var bank := Node3D.new()
	b.root.add_child(bank)
	bank.transform = frame*Transform3D(Basis(Vector3.UP,.27*side),Vector3(side*7,23,0))
	var t := bank.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	t.tween_property(bank,"position",bank.position+frame.basis*Vector3(-side*19,5,2),6.5)
	t.tween_property(bank,"position",bank.position,6.5)
	for j in 4:
		var center := Vector3((j%2)*6,3*j-3.5,-j*4)
		var size := 1.25 if j==1 else .78
		var tint := CORAL if j%2==0 else "ffc136"
		var pivot := Node3D.new()
		bank.add_child(pivot)
		pivot.position = center
		pivot.scale = Vector3(-side,1,1)*size
		for v in [[Vector3.ZERO,Vector3(3.5,2.22,1.4),tint],[Vector3(-.8,0,0),Vector3(.74,2.32,1.44),PEARL],
				[Vector3(-3.66,0,0),Vector3(1.32,1.82,.43),tint],[Vector3(1.96,.46,1.09),Vector3(.45,.5,.39),INK],
				[Vector3(2.08,.61,1.39),Vector3.ONE*.14,PEARL],[Vector3(.17,-.33,1.24),Vector3(1.12,.61,.36),tint]]:
			var mesh := U.mesh_node(U.sphere(1,16,9),U.mat(Color(v[2])),v[0])
			mesh.scale = v[1]
			pivot.add_child(mesh)


func _reef() -> void:
	for i in [137,600,1160,1670,2068]:
		_school(i,1 if i%3 else -1)
	for start in [101,541,1108,1645,2010]:
		for j in 4:
			_place(start+j*16)
			_arch(20.,16.,.83,LAGOON if j%2 else SEA,"71fbe2")
			if j==0:
				for k in range(-3,4):
					var angle := k*.38
					var rot := Basis(Vector3.BACK,angle)
					_put(2,Vector3.UP*16+rot*Vector3.UP*2.35,Vector3(1.12,3.35,.89),CORAL if k%2 else "ffb781",rot)
				_put(2,Vector3(0,16,1.41),Vector3.ONE*1.95,PEARL)
	for i in range(64,td.n-45,36):
		for d in [-1,1]:
			if not _reserve(i,d*rng.randf_range(26,37),6.5):
				continue
			var h := rng.randf_range(5.,13.)
			var c: String = [CORAL,"f089ba","ff942f","27b8ad"][(i/36)%4]
			_put(2,Vector3(0,-6,0),Vector3(6.5,8,6),"337e81")
			var tilt := rng.randf_range(-.34,.34)
			var fan := Basis(Vector3.UP,rng.randf_range(-1.,1.))
			for j in [-2,-1,0,1,2]:
				var rot := fan * Basis(Vector3.BACK,j*.41+tilt)
				var spread := h*(1.-.16*absf(j))
				var joint := rot*Vector3.UP*(spread*.51)
				var tip := rot*Vector3.UP*spread
				_beam(Vector3.DOWN,joint,.86,c)
				_beam(joint,tip,.58,c)
				_put(2,tip,Vector3.ONE*.63,c)
				var branch := joint.lerp(tip,.5)+rot*Vector3(1.15,0,0)
				_beam(joint,branch,.38,c)
				_put(2,branch,Vector3.ONE*.41,c)
			_put(2,Vector3.UP*(h+2),Vector3.ONE*.6,"b7fff0",Basis.IDENTITY,true)


func _temple() -> void:
	for i in [114,456,892,1351,1827,2240]:
		_place(i)
		for d in [-1,1]:
			for h in [0,8,16]:
				_put(0,Vector3(22*d,h-6,0),Vector3(9,24,11),"9a4636")
				_put(0,Vector3(22*d,h+5,0),Vector3(10.3,1.57,12),JADE)
				_put(0,Vector3(22*d,h+4,0),Vector3(10.5,.52,12.1),HONEY)
				_put(0,Vector3(22*d,h+1.5,5.65),Vector3(2.7,2.7,.55),GOLD,Basis(Vector3.BACK,PI/4))
			_put(3,Vector3(22*d,26,0),Vector3(6,10,6),HONEY)
		_put(0,Vector3.UP*17,Vector3(48,5.8,8),JADE)
		for h in [14,19.8]:
			_put(0,Vector3.UP*h,Vector3(50,.8,9),GOLD)
		for j in range(-5,6):
			_put(0,Vector3(3*j,17,4.2),Vector3(1.82,1.82,.47),HONEY,Basis(Vector3.BACK,PI/4))
		var hub := Vector3(0,19.4,5.25)
		for j in 24:
			var rot := Basis(Vector3.BACK,TAU*j/24.)
			_put(3,hub+rot*Vector3.UP*6.,Vector3(1.03,4.5 if j%2 else 6.,1.1),HONEY,rot)
		_disc(hub,5.2,2.3,"9e432f")
		_disc(hub+Vector3.BACK,4.74,.75,GOLD)
		_disc(hub+Vector3.BACK*1.5,3.68,.56,"ffda70",true)
	for i in range(148,td.n-48,85):
		for d in [-1,1]:
			if not _reserve(i,d*61.,31.):
				continue
			var h := rng.randf_range(3.25,5.45)
			_put(0,Vector3.DOWN*21,Vector3(43,42,43),"924939")
			for j in 7:
				var w := 43.-5*j
				_put(0,Vector3.UP*(j+.5)*h,Vector3(w,h,w),"bd6140")
				_put(0,Vector3.UP*(j+1)*h,Vector3(w+1.1,.7,w+1.1),GOLD if j%2==0 else "f39251")
				for k in 4:
					var rot := Basis(Vector3.UP,k*PI/2)
					for sign_x in [-1,1]:
						var at := rot*Vector3(sign_x*w*.35,(j+.5)*h,w*.5+.09)
						_put(0,at,Vector3(h*.49,h*.49,.24),JADE,rot*Basis(Vector3.BACK,PI/4))
						_put(0,at+rot*Vector3.BACK*.14,Vector3(h*.26,h*.26,.24),GOLD,rot*Basis(Vector3.BACK,PI/4))
					_put(0,rot*Vector3(0,j*h,w/2),Vector3(5,h*1.4,4),JADE,rot*Basis(Vector3.RIGHT,-.55))
			_put(3,Vector3.UP*(7*h+4),Vector3(7,10,7),HONEY)
	for i in range(70,td.n-64,26):
		if b.spans.in_gap(i, 12):
			continue
		for d in [-1,1]:
			_place(i,d*19.5)
			_put(0,Vector3.DOWN*2,Vector3(2,12,2),JADE)
			_put(0,Vector3.UP*4,Vector3(2.51,1,2.51),GOLD)
			_put(3,Vector3.UP*6.9,Vector3(1.2,5,1.2),HONEY)


func _grove() -> void:
	var caps := ["5c48b9","147e94","ca437f","bf5747"]
	for i in range(95,td.n-50,31):
		for side in [-1,1]:
			var rad := rng.randf_range(7.8,15.)
			if not _reserve(i,side*(24.+rad),rad):
				continue
			var h := rng.randf_range(18.,38.)
			var tint: String = caps[rng.randi_range(0,3)]
			_put(3,Vector3.UP*(h*.5-11),Vector3(rad*.48,h+22,rad*.48),"9471ae")
			_put(2,Vector3.UP*(h-1.65),Vector3(rad*.95,2.44,rad*.95),"ffbd86",Basis.IDENTITY,true)
			_put(2,Vector3.UP*h,Vector3(rad,rad*.49,rad),tint)
			for j in 9:
				var rot := Basis(Vector3.UP,TAU*j/9)
				_put(2,Vector3.UP*h+rot*Vector3(0,.24*rad,.843*rad),Vector3(1.45,1.07,1.35),PEARL,rot,true)
			for j in 6:
				var rot := Basis(Vector3.UP,TAU*j/6)
				var p := rot*Vector3(0,h-2,rad*.83)
				var q := p-Vector3.UP*(4+j%3)
				_beam(p,q,.12,GOLD)
				_put(2,q,Vector3(.9,1.84,.9),"ffeb94",rot,true)
	for i in [110,481,813,1170,1510,1763]:
		_place(i)
		_arch(20.,16.,1.24,"344a51",MINT)
		for j in range(-4,5):
			var a := j*.278
			var p := Vector3(20*sin(a),16*cos(a),1.1)
			var rot := Basis(Vector3.BACK,-a)
			for d in [-1,1]:
				_put(2,p+rot*Vector3(.7*d,1.8,0),Vector3(.83,2.56,.53),"30a283",rot*Basis(Vector3.BACK,-.58*d))
			_put(2,p,Vector3.ONE*.92,"ffee8d",rot,true)
	for i in range(70,td.n-40,12):
		if b.spans.in_gap(i, 12):
			continue
		_place(i,21 if i%8 else -21)
		for j in [-1,1]:
			_put(2,Vector3(j,1.4,0),Vector3(1.36,4.3,1.13),"209c86",Basis(Vector3.BACK,-j*.47))
		_put(2,Vector3.UP*5,Vector3(1,1.91,1),"f793d0",Basis.IDENTITY,true)


func _encore() -> void:
	for i in [122,578,930,1362,1740,2193,2442]:
		_place(i)
		for d in [-1,1]:
			_put(0,Vector3(27*d,6,0),Vector3(15,62,10),ONYX)
			for y in [6,20,34]:
				var c := Vector3(27*d,y,5.3)
				for j in 5:
					_disc(c+Vector3.BACK*j*.4,[6.82,6.29,5.88,3.73,2.23][j],.64,
						["e45799",INK,"574672",INK,"ff9f6d"][j],j==0 or j==4)
		_put(0,Vector3.UP*18,Vector3(41,9,6),ONYX)
		for j in range(-10,11):
			_put(0,Vector3(j*1.57,18,3),Vector3(1.44,7,1),PEARL)
			if (j+10)%7 in [0,1,3,4,5]:
				_put(0,Vector3(j*1.57+.79,19.3,3.66),Vector3(.93,4.5,.76),INK)
		for y in [13.6,22.34]:
			_put(0,Vector3(0,y,3),Vector3(41,.55,1),MINT,Basis.IDENTITY,true)
		for d in [-1,1]:
			var p := Vector3(5*d,27+d,0)
			_put(2,p,Vector3(3.1,2,1.3),"ff82ac",Basis(Vector3.BACK,.37),true)
			_beam(p+Vector3.RIGHT*2.5,p+Vector3(2.5,10,0),.56,"ff82ac",true)
		_beam(Vector3(-2.5,36,0),Vector3(7.5,38,0),1.36,"ff82ac",true)
	for i in range(72,td.n-60,6):
		for side in [-1,1]:
			if not _reserve(i,side*47,4.):
				continue
			var h := int(9.+(1.+sin(i*.086))*9.+rng.randf()*14.)
			_put(0,Vector3.UP*(h*.5-10),Vector3(5.2,h+20,3),ONYX)
			for j in range(2,h,3):
				var shade: String = [MINT,"58aaff","bb61ff","fb4591","ffca63"][mini(j/8,4)]
				_put(0,Vector3(0,j,0),Vector3(4.6,1.8,3.2),shade,Basis.IDENTITY,true,float(j)/h)

func _halo(center: Vector3, r: float, n: int, width: float, color: String, lit := true) -> void:
	for i in n:
		var a := TAU*i/n
		var z := a+TAU/n
		_beam(center+Vector3(cos(a),sin(a),0)*r,center+Vector3(cos(z),sin(z),0)*r,width,color,lit)
