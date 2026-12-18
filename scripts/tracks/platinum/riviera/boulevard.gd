extends "res://scripts/tracks/horizons/wayfarer_props.gd"

const PINK := "ff4586"
const ICE := "42dfff"
const AMBER := "ffc161"
const NIGHT := "152146"
const GLASS := "293568"
const BAYS := [99,440,974,1440,1846,2240]

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	_observation_wheel()
	for start in BAYS:
		for j in 5:
			_place(start+9*j)
			_portal(j)
	for i in range(70,td.n-40,47):
		for side in [-1,1]:
			if not _site(i,side*rng.randf_range(41,65),18.): continue
			_hotel(i)
	_flush()

func _portal(j: int) -> void:
	# The two tall end arches frame three lower ribs. Narrow inlays keep
	# the silhouettes readable where several arches overlap on a bend.
	var accent := ICE if j%2 else PINK
	var end := j==0 or j==4
	for d in [-1,1]:
		var prev := Vector3(18*d,-6,0)
		for k in 9:
			var angle := k*PI/16.
			var p := Vector3(18*d*cos(angle),7+(12.-sin(j*PI*.25)*3.)*sin(angle),0)
			var axis := Basis(Quaternion(Vector3.UP,(p-prev).normalized()))
			var mid := (prev+p)*.5
			var length := prev.distance_to(p)
			_put(0,mid,Vector3(1.32,length+.26,1.6),NIGHT,axis)
			for z in [1,-1]:
				_put(0,mid+Vector3.BACK*z*.81,Vector3(.63,length+.13,.1),accent,axis,true)
			_put(0,mid-axis.x*d*.67,Vector3(.09,length+.12,.76),IVORY if end else accent,axis,true)
			if end:
				_put(2,mid+Vector3.BACK*.98,Vector3.ONE*.18,PEARL,Basis.IDENTITY,true)
			prev = p
		if end:
			for k in 3:
				_put(0,Vector3((18+k*.9)*d,6,0),Vector3(.86,18-k*2,2.3),GLASS)
				_put(0,Vector3((18+k*.9)*d,7,1.17),Vector3(.22,15-k*2,.18),AMBER,Basis.IDENTITY,true)
	if end:
		_star(Vector3(0,19,1.12),2.5)
	if j%2==0 and Game.graphics>0:
		var light := OmniLight3D.new()
		light.position = frame*Vector3(6 if j==2 else -6,8,0)
		light.light_color = Color(ICE if j==2 else PINK)
		light.light_energy = 5.5
		light.light_specular = .84
		light.omni_range = 21
		light.distance_fade_enabled = true
		light.distance_fade_begin = 48
		light.distance_fade_length = 22
		b.root.add_child(light)

func _star(at: Vector3, size: float) -> void:
	for k in 4:
		var rot := Basis(Vector3.BACK,k*PI/2.)
		_put(3,at+rot*Vector3.UP*size*.47,Vector3(.29,.99,.09)*size,AMBER,rot,true)
	_put(0,at+Vector3.BACK*.1,Vector3(.49,.49,.25)*size,PEARL,Basis(Vector3.BACK,PI/4),true)

func _hotel(i: int) -> void:
	var accent := ICE if i%2 else PINK
	var h := rng.randi_range(6,14)
	var peak := h*6.
	_put(0,Vector3(0,peak*.5-6,0),Vector3(21,peak+13,18),NIGHT)
	for d in [-1,1]:
		_put(0,Vector3(d*10.3,peak*.5-6,0),Vector3(1.2,peak+14,19),GLASS)
		_put(0,Vector3(d*10.3,peak*.5,0),Vector3(.22,peak,19.1),accent,Basis.IDENTITY,true)
	for j in h:
		var y := j*6.
		_put(0,Vector3(0,y,0),Vector3(22.3,.65,19.8),GLASS)
		if j%3==0:
			_put(0,Vector3(0,y+.39,0),Vector3(22.4,.25,19.9),accent,Basis.IDENTITY,true)
		for k in range(-4,5):
			var c: String = ["393c81","464089","212959","bc7559","ffce86"][rng.randi_range(0,4)]
			_put(0,Vector3(k*2.16,y+3,0),Vector3(1.45,3.8,18.12),c,Basis.IDENTITY,true)
	for j in 3:
		var w := 23.-j*5.
		_put(0,Vector3(0,peak+j*3,0),Vector3(w,3,w*.87),GLASS)
		_put(0,Vector3(0,peak+j*3+1.47,0),Vector3(w+.2,.36,w*.87+.2),accent if j!=1 else AMBER,Basis.IDENTITY,true)
	_put(3,Vector3(0,peak+13,0),Vector3(1.6,12,1.6),NIGHT)
	_put(2,Vector3(0,peak+19,0),Vector3.ONE*.61,AMBER,Basis.IDENTITY,true)

func _observation_wheel() -> void:
	var base := Node3D.new()
	base.name = "StarlightWheel"
	base.transform = Transform3D(Basis(Vector3.UP,.23),Vector3(-36,69,-204))
	b.root.add_child(base)
	frame = base.transform
	for d in [-1,1]:
		for x in [-1,1]:
			var foot := Vector3(x*19,-62,d*9)
			_beam(foot,Vector3(0,0,d*4),1.4,NIGHT)
			_beam(foot+Vector3.BACK*d*1.4,Vector3(0,0,d*5.4),.25,AMBER,true)
	_put(0,Vector3(0,-63,0),Vector3(50,10,23),GLASS)
	_put(0,Vector3(0,-58,0),Vector3(51,1,24),ICE,Basis.IDENTITY,true)
	_disc(Vector3.ZERO,8.,12.,NIGHT)
	_halo(Vector3.BACK*6.1,7.7,40,.37,PINK)
	_star(Vector3.BACK*6.2,7.1)
	_flush()
	chunks = {}
	frame = Transform3D.IDENTITY
	var rotor := Node3D.new()
	base.add_child(rotor)
	for d in [-1,1]:
		var at: Vector3 = Vector3.BACK*d*2.8
		_halo(at,41.,100,.56,AMBER)
		_halo(at,37.,100,.27,PINK)
		_halo(at,15.,60,.37,ICE)
		for j in 20:
			var rot := Basis(Vector3.BACK,j*TAU/20.)
			var tip := rot*Vector3.UP*41.
			_beam(at,at+tip,.28,GLASS)
			_beam(at+Vector3.BACK*d*.25,at+tip+Vector3.BACK*d*.25,.15,ICE,true)
			_beam(at+tip,at+rot*Vector3(5.8,36.54,0),.22,AMBER,true)
			_beam(at+tip,at+rot*Vector3(-5.8,36.54,0),.22,AMBER,true)
			if d==1:
				_beam(tip-at,tip+at,.42,AMBER)
				_cabin(rotor,tip,j)
	_flush(rotor)
	chunks = {}
	rotor.create_tween().set_loops().tween_property(rotor,"rotation:z",TAU,58.).as_relative()

func _cabin(rotor: Node3D, at: Vector3, i: int) -> void:
	var cabin := Node3D.new()
	rotor.add_child(cabin)
	cabin.position = at
	var rim := chunks
	chunks = {}
	var accent := ICE if i%2 else PINK
	_put(1,Vector3.DOWN*3,Vector3(2.85,3.4,2.65),NIGHT)
	for h in [-1.35,-4.6]:
		_put(2,Vector3.UP*h,Vector3(3.17,.99,2.92),accent,Basis.IDENTITY,true)
	_put(1,Vector3.DOWN*2.73,Vector3(2.91,1.67,2.72),"ffc687",Basis.IDENTITY,true)
	_beam(Vector3.ZERO,Vector3.DOWN,.48,NIGHT)
	_flush(cabin)
	chunks = rim
	cabin.create_tween().set_loops().tween_property(cabin,"rotation:z",-TAU,58.).as_relative()
