extends "res://scripts/tracks/horizons/festival.gd"
## Scenic layers for Starway and a self-contained reference race on Sunset
## Lagoon. No physics bodies, race hooks, global RNG, or changes to TrackData.
const SHOW := preload("res://assets/tracks/festival/bloom.gdshader")
const NAVY := "152649"
const CHERRY := "e33543"
const GLASS := "214560"

func build(builder: TrackBuilder) -> void:
	b = builder
	rng.seed = b.def.seed + 970
	if b.def.name == "Starway Rally":
		_squadron(Vector3(109,45,188),106.,-.2)
		_squadron(Vector3(284,86,11),90.,2.28)
		# Hanging between the existing mountain towers, above the glide.
		var palace := Vector3(5,112,-424)
		_lift(Vector3(232,103,-245),palace)
		_lift(palace,Vector3(-193,103,-289))
		_airship(Vector3(-232,71,383))
		_fireworks([Vector3(-410,104,36),Vector3(-306,88,124),
			Vector3(-155,110,104),Vector3(-287,99,326),Vector3(-385,113,238)])
	else:
		_squadron(Vector3(-84,51,-254),78.,.35)
		_airship(Vector3(36,78,235))
		_fireworks([Vector3(-255,105,-279),Vector3(-342,94,-184),Vector3(-310,85,-252)])

func _group(parent: Node3D, label: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = label
	n.position = at
	parent.add_child(n,true)
	return n

func _bake(n: Node3D) -> void:
	_flush(n)
	chunks.clear()

func _squadron(center: Vector3, radius: float, start: float) -> void:
	var orbit := _group(b.root,"Flypast",center)
	orbit.rotation.y = start
	orbit.create_tween().set_loops().tween_property(orbit,"rotation:y",TAU,38.).as_relative()
	for j in 3:
		var d: float = [0.,-1.,1.][j]
		var r := radius+d*23.
		var plane := _group(orbit,"Biplane",Vector3(0.,absf(d)*7.,r))
		var lag := -.23*absf(d)
		plane.position = plane.position.rotated(Vector3.UP,lag)
		plane.rotation.y = lag
		plane.rotation.x = -.18
		plane.scale = Vector3.ONE*(1.12 if j==0 else .78)
		_plane(plane,[CHERRY,"1e9da9","ff9725"][j])
		# Place each puff along the plane's actual circular path.
		for k in 24:
			var t := float(k)/24.
			var angle := lag-(9.+k*3.35)/r
			var p := Vector3(0.,absf(d)*7.+1.2*sin(5.*t),r).rotated(Vector3.UP,angle)
			_put(2,p,Vector3(2.75,1.25,1.25)*(1.-.76*t*t),IVORY,Basis(Vector3.UP,angle))
		_bake(orbit)

func _plane(parent: Node3D, paint: String) -> void:
	# Nose points along local X. The little pilot wears a brass flight visor.
	_put(2,Vector3.ZERO,Vector3(8.8,2.28,2.28),paint)
	_put(2,Vector3(5.2,0,0),Vector3(2.32,2.15,2.15),GOLD)
	_put(2,Vector3(-7.3,1.26,0),Vector3(1.98,2.61,.4),paint,Basis(Vector3.BACK,.28))
	_put(2,Vector3(-7.,.3,0),Vector3(1.87,.32,4.1),IVORY)
	_put(2,Vector3(-1.73,2.89,0),Vector3.ONE*1.72,GOLD)
	_put(2,Vector3(-1.95,3.9,0),Vector3(1.72,1.18,1.79),"703830")
	_put(2,Vector3(-.25,2.86,0),Vector3(1.,.45,1.03),"ff7921")
	for sign_z in [-1,1]:
		_put(2,Vector3(-.69,3.47,sign_z*1.),Vector3(.88,.76,.7),IVORY)
		_put(2,Vector3(-.45,3.47,sign_z*1.12),Vector3(.84,.57,.66),GLASS)
		_beam(Vector3(2,-.4,0),Vector3(2,-3.,sign_z*1.88),.22,NAVY)
		_put(2,Vector3(2,-3.,sign_z*1.88),Vector3(1.07,1.07,.45),NAVY)
		_put(2,Vector3(2,-3.,sign_z*2.22),Vector3(.47,.47,.2),IVORY)
		for y in [-1.,4.8]:
			_put(2,Vector3(3.14,y,sign_z*5.8),Vector3(2.56,.46,7.65),paint)
			_put(2,Vector3(3.14,y,sign_z*9.),Vector3(2.36,.5,1.27),IVORY)
		for x in [1.62,4.46]:
			_beam(Vector3(x,-1.,sign_z*8.),Vector3(x,4.8,sign_z*8.),.18,NAVY)
	_bake(parent)
	var prop := _group(parent,"Propeller",Vector3(7.55,0,0))
	_put(2,Vector3.ZERO,Vector3.ONE*.84,NAVY)
	for j in 3:
		var turn := Basis(Vector3.RIGHT,TAU*j/3.)
		_put(2,turn.y*2.2,Vector3(.17,2.24,.49),NAVY,turn)
		_put(2,turn.y*4.,Vector3(.19,.44,.34),IVORY,turn)
	_bake(prop)
	prop.create_tween().set_loops().tween_property(prop,"rotation:x",TAU,.55).as_relative()

func _lift(a: Vector3, z: Vector3) -> void:
	var line := _group(b.root,"SkyTram",a)
	var span := a.distance_to(z)
	# Each direction uses its own wire. The cars turn inside the towers.
	for at in [0.,-span]:
		_put(0,Vector3(0,-5,at),Vector3(26,16,18),NAVY)
		for y in [-13.,2.]:
			_put(0,Vector3(0,y,at),Vector3(28,1.35,20),IVORY)
			_put(0,Vector3(0,y+1.,at),Vector3(27,.55,19),GOLD,Basis.IDENTITY,true)
		_put(0,Vector3(0,4,at),Vector3(23,2.5,16),"5069ad")
	line.basis = Basis.looking_at(z-a)
	for side in [-1,1]:
		var x: float = side*6.
		_beam(Vector3(x,0,0),Vector3(x,0,-span),.31,NAVY)
		_bake(line)
		for i in 4:
			var cabin := _group(line,"Car",Vector3(6,0,0))
			var tint: String = [CHERRY,"2787e4",GOLD,"1cbdb2"][i]
			_beam(Vector3.ZERO,Vector3.DOWN*4.,.46,NAVY)
			_put(0,Vector3.DOWN*4.,Vector3(9.,1.,12.),IVORY)
			_put(0,Vector3.DOWN*7.,Vector3(8.2,5.,11.),GLASS)
			_put(0,Vector3.DOWN*10.,Vector3(8.8,3.5,11.8),tint)
			for front in [-1,1]:
				for w in [-1,1]:
					_put(0,Vector3(w*1.91,-6.55,front*5.54),Vector3(3.52,3.48,.22),"ffe19a",Basis.IDENTITY,true)
					_put(2,Vector3(w*3.1,-9.92,front*5.93),Vector3(.48,.48,.2),IVORY,Basis.IDENTITY,true)
			_put(0,Vector3.DOWN*8.6,Vector3(8.95,.57,12.),IVORY)
			for d in [-1,1]:
				for col in [-1,0,1]:
					_put(0,Vector3(d*4.12,-6.64,col*3.54),Vector3(.23,3.51,2.99),"ffce67",Basis.IDENTITY,true)
				_put(2,Vector3(d*4.42,-10.,0),Vector3(.17,1.07,1.07),IVORY)
			_bake(cabin)
			var travel := cabin.create_tween().set_loops()
			travel.tween_property(cabin,"position:z",-span,34.)
			travel.tween_property(cabin,"position:x",-6.,1.5)
			travel.tween_property(cabin,"position:z",0.,34.)
			travel.tween_property(cabin,"position:x",6.,1.5)
			travel.custom_step(35.5*(i+.5)/4.+(35.5 if side<0 else 0.))

func _fireworks(centers: Array) -> void:
	var sparks := MultiMesh.new()
	sparks.transform_format = MultiMesh.TRANSFORM_3D
	sparks.use_custom_data = true
	# Subdivision traces each curved spark trail instead of a straight chord.
	var strip := QuadMesh.new()
	strip.subdivide_depth = 5
	sparks.mesh = strip
	sparks.instance_count = 112
	sparks.custom_aabb = AABB(Vector3(-48,-68,-48),Vector3(96,116,96))
	for j in sparks.instance_count:
		sparks.set_instance_transform(j,Transform3D.IDENTITY)
		sparks.set_instance_custom_data(j,Color(fposmod(j*.618034,1.),(j+.5)/sparks.instance_count,
			rng.randf_range(.65,1.),rng.randf()))
	for i in centers.size():
		var burst := MultiMeshInstance3D.new()
		burst.name = "Chrysanthemum"
		burst.position = centers[i]
		burst.multimesh = sparks
		burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = SHOW
		mat.set_shader_parameter("tint",Color(["ff548e","ffb83b","4eebff","ff6484","9a86ff"][i]))
		mat.set_shader_parameter("phase",i*1.74)
		mat.set_shader_parameter("period",3.6+i*.19)
		burst.material_override = mat
		b.root.add_child(burst)

# A whale-shaped airship cruises over the last turn. The gondola rides
# with the hull, while the little tail pivots at the end of the envelope.
func _airship(at: Vector3) -> void:
	var hull := _group(b.root,"Cloudwhale",at)
	var blue := "498cf4"
	var light := "83ecff"
	_put(2,Vector3(0,-4.,0),Vector3(39,14.5,17.2),IVORY)
	_put(2,Vector3.ZERO,Vector3(40,17.8,18.6),blue)
	_put(2,Vector3(-32,3.,0),Vector3(20.,9.,9.),blue,Basis(Vector3.BACK,-.29))
	_put(2,Vector3(-13,15,0),Vector3(7.,7.6,3.),blue,Basis(Vector3.BACK,.57))
	for d in [-1,1]:
		var eye := Vector3(24.,1.,d*14.2)
		_put(2,eye,Vector3(2.3,3.,1.78),NAVY)
		_put(2,eye+Vector3(.58,1.,d*1.42),Vector3.ONE*.82,IVORY,Basis.IDENTITY,true)
		_put(2,Vector3(20.,-3.,d*15.8),Vector3(3.4,1.34,.93),"ffa4ac",Basis.IDENTITY,true)
		_put(2,Vector3(-5.,-7.,d*18.),Vector3(11.,2.,6.),"3269cc",Basis(Vector3.BACK,.46))
		for x in [-8,8]:
			_beam(Vector3(x,-16.,d*6.),Vector3(x,-23.,d*3.),.45,GOLD)
		for j in 4:
			var mark := Vector3(-17.+7.*j,4.,d*(16.6+j*.39))
			_put(0,mark,Vector3(2.2,2.2,.89),light,Basis(Vector3.BACK,PI/4.),true)
	_put(0,Vector3.DOWN*24.,Vector3(19.,5.,8.),NAVY)
	_put(0,Vector3.DOWN*26.6,Vector3(19.6,.68,8.7),GOLD,Basis.IDENTITY,true)
	for j in range(-2,3):
		_put(0,Vector3(j*3.4,-24.,0),Vector3(2.4,2.9,8.3),"ffdf81",Basis.IDENTITY,true)
	_bake(hull)
	var tail := _group(hull,"Flukes",Vector3(-48.,8.,0))
	for d in [-1,1]:
		_put(2,Vector3(-4.,0.,d*7.),Vector3(7.,2.8,12.),blue,Basis(Vector3.UP,-.5*d))
	_bake(tail)
	tail.rotation.x = .86
	var flap := tail.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	flap.tween_property(tail,"rotation:z",.46,1.7)
	flap.tween_property(tail,"rotation:z",-.42,1.7)
	var bob := hull.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(hull,"position",at+Vector3(34.,10.,4.),9.)
	bob.tween_property(hull,"position",at,9.)
