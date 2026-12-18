extends "res://scripts/tracks/horizons/wayfarer_props.gd"

const SNOW := "e1f4ff"
const SLATE := "243867"
const ROOF := "244777"
const STONE := "7fa6d0"
const GILT := "f1aa50"
const LAMP := "ffcb76"
const GLAZE := "85ebff"
const FRONT := Vector3.BACK

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	b.building_sites.append(Rect2(-81,-258,160,105))
	_court()
	_tramway(523)
	_tramway(1770)
	for i in [724,1010,1444,1966,2202]:
		_gatehouse(i)
	for i in range(135,td.n-60,92):
		var sign_x := 1 if rng.randf()<.5 else -1
		if not _site(i,sign_x*rng.randf_range(39,63),12.): continue
		var anchor := frame
		_turret(Vector3.ZERO, rng.randf_range(19,36), 6.6, i%3==0)
		frame = anchor
	for i in range(68,td.n-50,24):
		if b.spans.in_gap(i,14): continue
		for d in [-1,1]:
			_place(i,d*(td.hw[i]+6.5))
			if b.track_dist_at(frame.origin.x,frame.origin.z)<14.: continue
			_lamp()
	_groves()
	_flush()

func _court() -> void:
	# The turning point of the first S bend looks toward a single clock citadel.
	frame = Transform3D(Basis.IDENTITY,Vector3(1,52,-212))
	var origin := frame
	_entrance()
	_put(0,Vector3(0,-28,0),Vector3(124,59,43),SLATE)
	_put(0,Vector3(0,1,0),Vector3(126,2,44),SNOW)
	_put(0,Vector3(0,16,0),Vector3(105,31,28),STONE)
	_put(0,Vector3(0,32,0),Vector3(107,2,29),SNOW)
	for y in [4,17,30]:
		_put(0,Vector3(0,y,14.6),Vector3(102,.9,1.7),SLATE)
		_put(0,Vector3(0,y+.56,15.6),Vector3(102,.29,.8),GILT,Basis.IDENTITY,true)
	for x in range(-48,49,6):
		if absi(x)<12: continue
		for y in [11,24]:
			_window(Vector3(x,y,14.3),2.65,6.5,LAMP)
		_put(0,Vector3(x,35,13.5),Vector3(3,4,2),STONE)
		_put(0,Vector3(x,37,13.5),Vector3(3.6,.75,2.5),SNOW)
	for d in [-1,1]:
		_turret(Vector3(55*d,0,6),38.,9.,true)
		_turret(Vector3(33*d,0,-9),59.,10.6,false)
		_turret(Vector3(19*d,0,15),47.,6.4,true)
		_turret(Vector3(67*d,-20,-17),47.,6.,false)
	_turret(Vector3(0,0,-3),76.,14.,true)
	frame = origin
	# Projecting clock with an enamel surround and illuminated indices.
	var p := Vector3(0,55,13.5)
	_put(0,p-Vector3(0,12,6),Vector3(22,49,10),SLATE)
	_disc(p,12.,4.,GILT)
	_disc(p+FRONT*2.,10.91,.8,SLATE)
	_halo(p+FRONT*2.7,9.9,48,.23,LAMP)
	for j in 12:
		var rot := Basis(FRONT,j*TAU/12.)
		_put(0,p+FRONT*2.6+rot*Vector3.UP*8.3,Vector3(.52,2.1,.35),PEARL,rot,true)
	_beam(p+FRONT*3.,p+Vector3(5.9,4.7,3),.48,LAMP,true)
	_beam(p+FRONT*3.,p+Vector3(-4.9,2.2,3),.61,PEARL,true)
	_disc(p+FRONT*3.5,1.12,.58,GLAZE,true)
	for x in [-6,0,6]:
		_window(Vector3(x,28,13.5),3.35,18.,GLAZE)
	# Lower tiers follow the slope toward the road.
	for j in 3:
		for d in [-1,1]:
			_turret(Vector3(d*(33+12*j),-19,29+4*j),33.-j*5.,6.,false)

func _window(p: Vector3,w: float,h: float,colour: String) -> void:
	_put(0,p,Vector3(w+.97,h+1,.64),SLATE)
	_put(0,p+FRONT*.39,Vector3(w,h,.26),colour,Basis.IDENTITY,true)
	_put(0,p+Vector3(0,h*.5,.42),Vector3(w*.7,w*.7,.26),colour,Basis(FRONT,PI/4),true)
	_put(0,p+FRONT*.62,Vector3(.21,h,.18),ROOF)
	_put(0,p+Vector3(0,h*.14,.65),Vector3(w,.23,.2),ROOF)
	_put(0,p+Vector3(0,-h*.5,.57),Vector3(w+1.2,.55,.9),SNOW)

func _turret(p: Vector3,h: float,r: float,pennant: bool) -> void:
	var anchor := frame
	frame.origin += frame.basis*p
	_put(1,Vector3.UP*(h*.5-10),Vector3(r,h+20,r),STONE)
	for y in [h*.47,h-.8]:
		_put(1,Vector3.UP*y,Vector3(r+.61,1.93,r+.61),SLATE)
		_put(1,Vector3.UP*(y+.96),Vector3(r+.82,.52,r+.82),SNOW)
		_put(1,Vector3.UP*(y-.55),Vector3(r+.69,.31,r+.69),GILT,Basis.IDENTITY,true)
	for j in 12:
		var rot := Basis(Vector3.UP,TAU*(j+.5)/12.)
		for y in [h*.27,h*.72]:
			var a := rot*Vector3(0,y,r*.97)
			_put(0,a,Vector3(r*.28,h*.23,.72),SLATE,rot)
			_put(0,a+rot.z*.39,Vector3(r*.19,h*.19,.23),LAMP if (j+int(h))%4 else GLAZE,rot,true)
			_put(0,a+rot.z*.55,Vector3(r*.19,.24,.12),SLATE,rot)
	for k in 3:
		var radius := r*(1.24-.34*k)
		var y := h+r*k*.81
		_put(3,Vector3.UP*(y+r*.67),Vector3(radius,1.63*r,radius),ROOF if k!=1 else "316698")
		_put(1,Vector3.UP*y,Vector3(radius+.24,.66,radius+.24),SNOW)
		_put(1,Vector3.UP*(y-.45),Vector3(radius,.34,radius),GILT)
	var top := h+3.1*r
	_put(3,Vector3.UP*top,Vector3(r*.22,r*.94,r*.22),GILT)
	_put(2,Vector3.UP*(top+r*.49),Vector3.ONE*.85,LAMP,Basis.IDENTITY,true)
	if pennant:
		_beam(Vector3.UP*top,Vector3.UP*(top+7),.2,GILT)
		for j in 7:
			var y := top+5.1+.49*sin(j*.85)
			_put(0,Vector3(.55+j*1.03,y,.51*sin(j*.8)),Vector3(1.18,3.8-.42*j,.77),"d5395e")

	frame = anchor

func _gatehouse(i: int) -> void:
	_place(i)
	for d in [-1,1]:
		_turret(Vector3(25*d,-8,0),33.,6.7,true)
	_put(0,Vector3(0,19,0),Vector3(45,7,7),SLATE)
	_put(0,Vector3(0,22.6,0),Vector3(45,1.,8),SNOW)
	for y in [16.,21.6]:
		_put(0,Vector3(0,y,3.66),Vector3(44,.35,.43),GILT,Basis.IDENTITY,true)
	for k in range(-4,5):
		_put(0,Vector3(k*4.2,18.9,3.6),Vector3(1.8,3.6,.6),LAMP,Basis.IDENTITY,true)
		_put(0,Vector3(k*4.2,24.3,2.85),Vector3(2,2.7,1.5),STONE)
		_put(0,Vector3(k*4.2,25.8,2.85),Vector3(2.6,.66,2.),SNOW)
	var hub := Vector3(0,20,4.9)
	_disc(hub,6.2,1.4,SLATE)
	_halo(hub+FRONT,6.,28,.31,GILT)
	hub.z+=1.
	for j in 6:
		var rot := Basis(FRONT,TAU*j/6.)
		_beam(hub,hub+rot*Vector3.UP*5.,.27,GLAZE,true)
		for d in [-1,1]:
			_beam(hub+rot*Vector3.UP*2.4,hub+rot*Vector3(d*1.36,3.8,0),.22,PEARL,true)

func _lamp() -> void:
	_put(1,Vector3.UP*.8,Vector3(.42,9.,.42),SLATE)
	_put(1,Vector3.UP*4.7,Vector3(.83,.56,.83),GILT)
	_put(1,Vector3.UP*6.1,Vector3(.81,2.44,.81),LAMP,Basis.IDENTITY,true)
	_put(3,Vector3.UP*8.,Vector3(1.34,1.55,1.34),SLATE)
	_put(3,Vector3.UP*8.34,Vector3(1.16,1.37,1.16),SNOW)
	for d in [-1,1]:
		_put(0,Vector3(.61*d,6.1,.58),Vector3(.12,2.7,.12),SLATE)

# Two counter-running cabins on sagging cables. The lowest roof support
# stays above the full flight envelope, including the high ring.
class Tram extends Node3D:
	var side := 1.
	var elapsed := 0.
	func _process(dt: float) -> void:
		elapsed = fmod(elapsed+dt,28.)
		var phase := elapsed*TAU/28.+1.14
		var x := cos(phase)*side*35.
		position = Vector3(x,42.+6.*x*x/(40.*40.),side*5.6)
		rotation.z = .026*sin(phase*4.)*side

func _tramway(i: int) -> void:
	_place(i)
	var home := frame
	for side in [-1,1]:
		var top := Vector3(side*40.,48,0)
		for d in [-1,1]:
			_beam(top+Vector3(0,-85,d*4.8),top+Vector3(0,0,d*1.3),1.35,SLATE)
			_beam(top+Vector3(0,-11,0),top+Vector3(0,-.6,d*6),.66,GILT)
		_put(0,top,Vector3(4,1.5,15),SLATE)
		_put(0,top+Vector3.UP,Vector3(4.5,.88,15.5),SNOW)
		_put(2,top+Vector3.UP*2.,Vector3.ONE*.88,LAMP,Basis.IDENTITY,true)
		var old := Vector3(-40,48,side*5.6)
		for j in range(-39,41):
			var p := Vector3(j,42.+6.*j*j/1600.,side*5.6)
			_beam(old,p,.135,SLATE)
			old=p
	var rig := Node3D.new()
	rig.name = "Cableway"+str(i)
	b.root.add_child(rig)
	rig.transform = home
	var scenery := chunks
	for d in [-1,1]:
		chunks={}
		frame=Transform3D.IDENTITY
		var car := Tram.new()
		car.side = d
		rig.add_child(car)
		car._process(0.)
		_beam(Vector3.ZERO,Vector3.DOWN*3.,.29,SLATE)
		_put(0,Vector3.DOWN*2.9,Vector3(10,.69,7),SNOW)
		_put(0,Vector3.DOWN*6.,Vector3(9.3,6.1,6.5),"b3294b" if d==1 else "165681")
		_put(0,Vector3.DOWN*5.45,Vector3(9.42,3.35,6.62),"ffb061",Basis.IDENTITY,true)
		_put(0,Vector3.DOWN*7.6,Vector3(9.52,.42,6.68),GILT,Basis.IDENTITY,true)
		for x in [-4.5,-1.5,1.5,4.5]:
			_put(0,Vector3(x,-5.4,0),Vector3(.38,3.94,6.78),SLATE)
		_put(0,Vector3.DOWN*9.1,Vector3(8.4,.68,6.25),SLATE)
		_flush(car)
	frame=home
	chunks=scenery

func _entrance() -> void:
	# Layered vaults and the central double door break up the retaining wall.
	for x in range(-48,49,12):
		var tall: bool = x==0
		var w := 8. if tall else 3.7
		var crown := Vector3(x,-9 if tall else -13,22.)
		if absi(x)==12: continue
		_put(0,crown+Vector3.DOWN*8.,Vector3(w*2.,16,.86),"522c4b" if tall else "192449")
		_disc(crown,w,.92,"522c4b" if tall else "192449")
		for j in 15:
			var rot := Basis(FRONT,(j-7)*PI/15.)
			_put(0,crown+rot*Vector3.UP*(w+.69),Vector3((w+.8)*.2,1.73,1.9),SNOW if j%2 else STONE,rot)
		for d in [-1,1]:
			_put(0,crown+Vector3(d*(w+.74),-9,0),Vector3(1.6,18.,2.3),STONE)
			_put(0,crown+Vector3(d*(w+.74),0,0),Vector3(2.48,1.15,2.56),SNOW)
		if tall:
			for k in range(-3,4):
				_put(0,crown+Vector3(k*2.,-7,.64),Vector3(.21,14.,.41),GILT)
			for h in [-2,-9]:
				_put(0,crown+Vector3(0,h,.88),Vector3(16,.46,.3),GILT)
			_disc(crown+FRONT*1.4,3.9,.56,ROOF)
			_halo(crown+FRONT*1.8,3.85,20,.18,GILT)
			for k in 8:
				var rot := Basis(FRONT,k*TAU/8.)
				_put(3,crown+FRONT*2.+rot*Vector3.UP*1.72,Vector3(.48,3.,.48),GLAZE,rot,true)
		else:
			_window(crown+Vector3(0,-2,.67),3.2,7.,LAMP)
	for d in [-1,1]:
		_put(0,Vector3(d*15,-9,23),Vector3(5.1,16.,1.1),"8a274d")
		_put(0,Vector3(d*15,-9,23.66),Vector3(2.6,2.6,.33),GILT,Basis(FRONT,PI/4),true)
		_put(0,Vector3(d*15,-1.6,23.75),Vector3(6.7,.37,.32),GILT,Basis.IDENTITY,true)

func _groves() -> void:
	# Avoid neighbouring switchbacks and the approach to every jump.
	for i in range(52,td.n-29,13):
		if b.spans.in_gap(i,20): continue
		for d in [-1,1]:
			if rng.randf()<.29: continue
			var offset := rng.randf_range(21.,33.)
			_place(i,d*offset)
			var a := frame.origin
			if b.track_dist_at(a.x,a.z)<20. or b._occupied(Vector2(a.x,a.z)): continue
			frame.origin.y=b.height_at(a.x,a.z)
			if absf(frame.origin.y-td.pts[i].y)>21.: continue
			var h := rng.randf_range(7.,16.)
			_put(1,Vector3.UP,Vector3(.39,6,.39),"45354e")
			var lit := rng.randf()<.32
			for j in 4:
				var w: float = h*(.29-j*.048)
				var y: float = h*(.27+j*.18)
				_put(3,Vector3.UP*y,Vector3(w,h*.4,w),"11415a")
				_put(3,Vector3.UP*(y+h*.055),Vector3(w*.91,h*.37,w*.91),SNOW)
				if lit and j<3:
					for k in 7:
						var rot := Basis(Vector3.UP,TAU*(k+j*.3)/7.)
						_put(2,rot*Vector3(w*.98,y-h*.16,0),Vector3.ONE*.19,LAMP if k%2 else GLAZE,rot,true)
