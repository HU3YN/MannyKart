extends RefCounted
## Local-space scenery grouped into spatial batches for frustum culling.
const Forms = preload("res://scripts/tracks/festival/forms.gd")
const SNOW_BIT := 256
var showcase := false
const GOLD := "ffb638"
const IVORY := "fff2ce"
const INK := "212043"
const RED := "c4313e"
const SEA := "007f98"
const PAINT := ["ef5347","ffac25","29bbc3","e46791","2c74b5"]
var chunks := {}
var frame := Transform3D.IDENTITY
var b  # Horizons builder. Avoid a cyclic preload with the scenery modules.
var td: TrackData
var rng := RandomNumberGenerator.new()

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	if b.def.name == "Aurora Station":
		_station()
	elif b.def.name == "Prism Overdrive":
		_prism()
		_skyrail()
	elif b.def.name == "Petalwind Downs":
		_meadow()
	elif b.def.name == "Emberkeep":
		_keep()
	elif b.def.name == "Sugarpine Village":
		_sugarpine()
		for i in [157,897,1501,2110]:
			_gondola(i)
	elif b.def.name == "Clockwork Canyon":
		_clockwork()
	elif b.def.name == "Citrus Quay":
		_quay()
	else:
		_summit()
	var strings := {"Petalwind Downs":"ff82ad","Moonbell Summit":"ff705b","Sugarpine Village":"69fff3",
		"Emberkeep":"ff6538","Aurora Station":"9bcdff","Citrus Quay":"66ecf6","Clockwork Canyon":"ffac40"}
	if strings.has(b.def.name):
		for part in [.222,.493,.735,.918]:
			_festoon(int(td.n*part),strings[b.def.name])
	_flush()

func _put(kind: int, p: Vector3, size: Vector3, color: String, basis := Basis.IDENTITY, lit := false, level := 0., snow := false, profile := -1) -> void:
	var xform := frame * Transform3D(basis.scaled_local(size), p)
	var shape := profile if profile >= 0 else Forms.choose(kind,size,showcase,b.def.name == "Encore Avenue")
	var key := Vector3i(floori(xform.origin.x / 100), floori(xform.origin.z / 100), shape*8 + kind + (4 if lit else 0) + (SNOW_BIT if snow else 0))
	if not chunks.has(key):
		chunks[key] = []
	chunks[key].append([xform, Color(color).srgb_to_linear(), level])

func _flush(parent: Node3D = null) -> void:
	Forms.prepare()
	var lit := StandardMaterial3D.new()
	lit.vertex_color_use_as_albedo = true
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(1.06,1.06,1.06)
	for key: Vector3i in chunks:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Forms.meshes[(key.z % SNOW_BIT) >> 3]
		var group: Array = chunks[key]
		var pulse: bool = b.def.name == "Encore Avenue" and key.z % 8 == 4
		mm.use_custom_data = pulse
		mm.instance_count = group.size()
		for i in group.size():
			mm.set_instance_transform(i, group[i][0])
			mm.set_instance_color(i, group[i][1])
			if pulse:
				mm.set_instance_custom_data(i,Color(group[i][2],0,0,1))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = lit if key.z % 8 >= 4 else U.vcol_mat(0.52)
		if key.z >= SNOW_BIT:
			node.material_override = Forms.snow_peak if mm.mesh == Forms.meshes[Forms.PEAK] else Forms.snow_branch
		if pulse:
			var lights := ShaderMaterial.new()
			lights.shader = preload("res://assets/tracks/horizons/pulse.gdshader")
			node.material_override = lights
		node.visibility_range_end = 540
		(b.root if parent == null else parent).add_child(node)

func _beam(a: Vector3, z: Vector3, r: float, c: String, glow := false) -> void:
	var v := z-a
	_put(1,(a+z)*0.5,Vector3(r,v.length()+0.04,r),c,Basis(Quaternion(Vector3.UP,v.normalized())),glow)

func _place(i: int, offset := 0.0) -> void:
	var front := td.fwd[i].slide(Vector3.UP).normalized()
	frame = Transform3D(Basis.looking_at(front),td.point_at(i,offset))

func _wheel() -> void:
	# The wheel faces the first braking zone. The two rims carry suspended cabins.
	frame = Transform3D(Basis(Vector3.UP,0.22),Vector3(-56,47,-144))
	_put(0,Vector3(0,-45,0),Vector3(55,1.2,29),"ac6041")
	for x in range(-26,27,4):
		for z in [-14,14]:
			_put(1,Vector3(x,-49,z),Vector3(.65,13,.65),"633942")
			_put(1,Vector3(x,-42.7,z),Vector3(.71,.58,.71),IVORY)
	_put(0,Vector3(27,-45,0),Vector3(20,1.2,5),"ac6041")
	for side in [-1,1]:
		for foot in [-1,1]:
			_beam(Vector3(foot*17,-54,side*9),Vector3(0,0,side*3.2),1.25,SEA)
		_beam(Vector3(-14,-32,side*7),Vector3(14,-32,side*7),0.85,IVORY)
	# The rim rotates as a unit, but each cabin hangs vertically at its pivot.
	var base := Node3D.new()
	base.transform = frame
	b.root.add_child(base)
	var rotor := Node3D.new()
	base.add_child(rotor)
	var still := chunks
	chunks = {}
	frame = Transform3D.IDENTITY
	for side in [-1,1]:
		for j in 60:
			var angle := TAU*j/60
			var v := Vector3(cos(angle),sin(angle),0)
			var w := Vector3(cos(angle+TAU/60),sin(angle+TAU/60),0)
			var axle := Vector3(0,0,side*2.7)
			_beam(axle+v*34,axle+w*34,0.52,"ed5941")
			_beam(axle+v*30,axle+w*30,0.26,GOLD)
			_beam(axle+v*30,axle+w*34,0.16,IVORY)
			if j%3==0:
				_beam(axle,axle+v*34,0.28,IVORY)
				_beam(axle,axle+v*30+w*2,0.13,GOLD)
				if side==1:
					var p := v*34
					var color: String = PAINT[(j/3)%5]
					_beam(p+axle,p-axle,0.27,SEA)
					var cabin := Node3D.new()
					cabin.position = p
					rotor.add_child(cabin)
					var rim := chunks
					chunks = {}
					frame.origin = -p
					_put(2,p-Vector3.UP*3.2,Vector3(2.65,1.85,2.45),color)
					_put(1,p-Vector3.UP*2.42,Vector3(2.45,2.25,2.3),"214d66")
					_put(2,p-Vector3.UP*1.27,Vector3(2.68,0.85,2.5),color)
					for x in [-1,1]:
						_put(1,p+Vector3(x*1.1,-2.4,2.02),Vector3(.12,2.2,.12),IVORY)
					_flush(cabin)
					chunks = rim
					frame.origin = Vector3.ZERO
					cabin.create_tween().set_loops().tween_property(cabin,"rotation:z",-TAU,54.).as_relative()
	_citrus(Vector3.ZERO,7.5)
	_flush(rotor)
	rotor.create_tween().set_loops().tween_property(rotor,"rotation:z",TAU,54.).as_relative()
	chunks = still
	frame = base.transform

func _citrus(p: Vector3, r: float) -> void:
	var z := Vector3.BACK*r
	_beam(p-z*.68,p+z*.68,r,"ff821a")
	_beam(p-z*.69,p+z*.69,r*.89,IVORY)
	_beam(p-z*.70,p+z*.70,r*.79,"ffab16")
	for j in 4:
		_put(0,p+z*.71,Vector3(1.6,.065,.03)*r,IVORY,Basis(Vector3.BACK,j*PI/4))
	_put(2,p+Vector3(.55,.95,.14)*r,Vector3(.62,.24,.19)*r,"41a344",Basis(Vector3.BACK,.48))

func _quay() -> void:
	_wheel()
	# Striped shade awnings, shutters, roof terraces and tiled roof caps.
	for i in range(88,td.n-80,15):
		if b.spans.in_gap(i, 12):
			continue
		var side := 1 if i < 492 or i > 1450 else -1
		if i in range(570,720) or i in range(1090,1330):
			continue
		_place(i,side*30.0)
		if b.track_dist_at(frame.origin.x,frame.origin.z) < 27:
			continue
		frame.basis = frame.basis.rotated(Vector3.UP, -side*PI/2)
		b.building_sites.append(Rect2(Vector2(frame.origin.x,frame.origin.z)-Vector2(11,11),Vector2(22,22)))
		var floors := rng.randi_range(2,4) if i>150 else 2
		var h := 4.0*floors
		var col: String = PAINT[(i/15)%5]
		var wall := Color(col).lerp(Color(IVORY),0.57).to_html(false)
		_put(0,Vector3(0,h/2-10,0),Vector3(13,h+20,11),wall)
		_put(0,Vector3(0,h,0),Vector3(13.6,.45,11.6),IVORY)
		_put(0,Vector3(0,h+1,0),Vector3(12.8,1.5,10.6),"bc4932")
		_put(0,Vector3(3,h+2,-2),Vector3(1.5,2.5,1.6),wall)
		for floor_i in floors:
			for side_x in [-1,1]:
				for z in [-3,0,3]:
					var p := Vector3(side_x*6.55,2.1+floor_i*4,z)
					_put(0,p,Vector3(.18,2.7,2.1),IVORY)
					_put(0,p+Vector3.RIGHT*side_x*.1,Vector3(.15,2.25,1.75),"31536a")
					_put(0,p+Vector3(0,-1.25,0),Vector3(.75,.25,2.45),col)
			for x in [-4,0,4]:
				var window := Vector3(x,2.1+floor_i*4,5.56)
				_put(0,window,Vector3(2.5,2.8,.15),IVORY)
				_put(0,window+Vector3.BACK*.1,Vector3(2.05,2.4,.15),"205070")
				_put(0,window+Vector3.BACK*.2,Vector3(.1,2.4,.13),IVORY)
				_put(0,window+Vector3(0,-1.35,.22),Vector3(3,.28,.72),col)
		for k in 13:
			var stripe := col if k%2 else IVORY
			_put(0,Vector3(k-6,3.65,6.9),Vector3(1,.22,3.3),stripe,Basis(Vector3.RIGHT,.32))
			_put(0,Vector3(k-6,2.9,8.4),Vector3(1,.6,.18),stripe)
	for i in range(65,158,14):
		_place(i,-18.5)
		var col: String = PAINT[(i/14)%5]
		_put(1,Vector3(0,2,0),Vector3(.14,6,.14),"874841")
		_put(3,Vector3(0,5,0),Vector3(3.4,1.65,3.4),col)
		_put(1,Vector3(0,4.18,0),Vector3(3.44,.33,3.44),IVORY)
		_put(2,Vector3(0,5.97,0),Vector3.ONE*.45,GOLD)
		_put(1,Vector3(0,.6,0),Vector3(1.9,1.9,1.9),col)
		_put(1,Vector3(0,1.6,0),Vector3(2.1,.24,2.1),IVORY)
	for f in [.075,.333,.54,.753,.902]:
		_place(int(f*td.n))
		for j in 24:
			var t := PI*j/24
			var a := Vector3(19*cos(t),14*sin(t),0)
			var z := Vector3(19*cos(t+PI/24),14*sin(t+PI/24),0)
			_beam(a,z,1.08,IVORY if j%2 else SEA)
			_beam(a*1.096,z*1.096,.34,GOLD)
		_citrus(Vector3(0,14,1),3.1)

func _summit() -> void:
	# The first bell and the two towers frame the opening climb.
	for v in [Vector3(57,-154,6),Vector3(-50,-86,4),Vector3(-177,-219,5),
			Vector3(-167,-10,4),Vector3(-305,-55,4),Vector3(-46,-340,5),
			Vector3(174,-184,5),Vector3(56,-45,4),Vector3(292,124,5),Vector3(-61,170,4)]:
		frame = Transform3D(Basis(Vector3.UP,.45),Vector3(v.x,b.height_at(v.x,v.y),v.y))
		b.building_sites.append(Rect2(Vector2(v.x,v.y)-Vector2(17,17),Vector2(34,34)))
		_tower(int(v.z))
	for i in [85,124,163,415,453,725,765,805,1210,1250,1490,1690,1930,1965,2240,2280]:
		_place(i)
		_gate()
	for i in range(60,td.n-60,14):
		var side := 1 if (i/112)%2 == 0 else -1
		_place(i,side*rng.randf_range(22,29))
		var p := frame.origin
		if b.track_dist_at(p.x,p.z)<21 or b.height_at(p.x,p.z)<1:
			continue
		frame.origin.y = b.height_at(p.x,p.z)
		var h := rng.randf_range(6.0,11.0)
		_beam(Vector3.DOWN,Vector3.UP*h,.55,"45233e")
		for j in 5:
			var crown := Vector3(cos(j*2.5)*3.3,h+rng.randf_range(-1.5,1.8),sin(j*2.5)*3.3)
			_beam(Vector3.UP*h*.55,crown,.26,"5d3045")
			_put(2,crown,Vector3(3.4,2.75,3.45),["e46994","f588b2","fbbccd"][j%3])
			_put(2,crown+Vector3(1,1,1.2),Vector3(1.9,1.8,1.9),"ffb9cc")
		_lantern(Vector3(-side*3.4,h*.54,0),.75)
	frame = Transform3D.IDENTITY
	for j in 220:
		var a := rng.randf_range(0,TAU)
		var p := Vector3(cos(a)*260,rng.randf_range(58,124),sin(a)*260)
		_put(1,p,Vector3(1.1,2.8,1.1),"ff651f",Basis.IDENTITY,true)
		_put(1,p-Vector3.UP*1.25,Vector3(.84,.4,.84),"ffe097",Basis.IDENTITY,true)
	_put(2,Vector3(-116,116,-425),Vector3.ONE*43,"ffeac4",Basis.IDENTITY,true)

func _tower(floors: int) -> void:
	_put(0,Vector3(0,-4,0),Vector3(22,22,22),"453655")
	for n in floors:
		var y := 7.0+n*8
		var w := 9.8-n*.92
		_put(0,Vector3(0,y+3,0),Vector3(w*1.75,7,w*1.75),RED)
		for side in 4:
			frame.basis = frame.basis.rotated(Vector3.UP,PI/2)
			for k in range(-3,4):
				var window := Vector3(k*w*.235,y+3.5,w*.88)
				_put(0,window,Vector3(w*.18,3.8,.28),"ff702e",Basis.IDENTITY,true)
				_put(0,window+Vector3.BACK*.16,Vector3(.14,4,.1),INK)
			_put(0,Vector3(0,y+3.25,w*.91),Vector3(w*1.7,.16,.2),INK)
			_put(0,Vector3(0,y+.2,w),Vector3(w*2.34,.65,3.1),RED)
			_put(0,Vector3(0,y+1.1,w+1.4),Vector3(w*2.34,.22,.24),GOLD)
			var r := w+3.3
			for k in range(-5,5):
				var t := (k+.5)/5.0
				var eave := Vector3(t*r,y+5.8+pow(t,4)*1.7,r)
				_put(0,eave,Vector3(r*.205,.6,1.2),INK)
				_put(0,eave+Vector3(0,-.34,.5),Vector3(r*.21,.19,.22),GOLD,Basis.IDENTITY,true)
			_lantern(Vector3(r-1,y+5,r-1),1.1)
		_put(3,Vector3(0,y+7.5,0),Vector3(w+4,3.7,w+4),"303860",Basis(Vector3.UP,PI/8))
		_put(0,Vector3(0,y+6,0),Vector3(w*2+6,.9,w*2+6),INK)
	var top := 7+floors*8
	_put(3,Vector3(0,top+3,0),Vector3(6,8,6),INK)
	_put(1,Vector3(0,top+8,0),Vector3(.46,9,.46),GOLD)
	for j in 4:
		_put(2,Vector3(0,top+6+j*1.4,0),Vector3(2-j*.35,.5,2-j*.35),GOLD,Basis.IDENTITY,true)

func _lantern(p: Vector3, s: float) -> void:
	_put(2,p,Vector3(1,1.25,1)*s,"ff481f",Basis.IDENTITY,true)
	for j in [-1,0,1]:
		_put(1,p+Vector3.UP*j*.42*s,Vector3(1.012-.052*abs(j),.05,1.012-.052*abs(j))*s,"b9382c")
	for sign_y in [-1,1]:
		_put(1,p+Vector3.UP*sign_y*1.1*s,Vector3(.61,.3,.61)*s,INK)
		_put(1,p+Vector3.UP*sign_y*.84*s,Vector3(.78,.09,.78)*s,"ffd572",Basis.IDENTITY,true)
	_put(1,p-Vector3.UP*1.6*s,Vector3(.17,.83,.17)*s,GOLD)

func _gate() -> void:
	for x in [-18,18]:
		_put(1,Vector3(x,5,0),Vector3(.93,22,.93),RED)
		for y in [2,10,14]:
			_put(1,Vector3(x,y,0),Vector3(1.11,.65,1.11),GOLD)
		_lantern(Vector3(x*.8,8.9,0),1.15)
	_put(0,Vector3(0,11,0),Vector3(39,1.1,1.25),RED)
	_put(0,Vector3(0,14,0),Vector3(40,1.4,1.8),RED)
	for j in range(-10,10):
		var t := j/10.0
		var u := (j+1)/10.0
		var a := Vector3(21*t,15+pow(t,4)*2.5,0)
		var z := Vector3(21*u,15+pow(u,4)*2.5,0)
		_beam(a,z,.89,INK)
		_beam(a+Vector3.BACK*.9,z+Vector3.BACK*.9,.12,GOLD,true)
		var p := Vector3(15*t,9+pow(t,2)*2,0)
		_beam(p,Vector3(15*u,9+pow(u,2)*2,0),.07,GOLD)
		if j%2==0 and absi(j)<8 and j!=0:
			_lantern(p-Vector3.UP*.87,.64)
	_put(1,Vector3(0,11,0),Vector3(.15,6,.15),GOLD)
	_put(3,Vector3(0,8.9,0),Vector3(1.35,2.3,1.35),GOLD)
	_put(1,Vector3(0,7.8,0),Vector3(1.48,.32,1.48),"ffe799",Basis.IDENTITY,true)
	_put(2,Vector3(0,7.4,0),Vector3.ONE*.41,RED)

# Copper railway town. Moving gear sets rotate about their own axles.
const BRASS := "e8a846"
const IRON := "293849"
const COPPER := "b95132"
const PATINA := "147779"

func _dial(p: Vector3, r: float) -> void:
	_beam(p-Vector3.BACK*r*.28,p,r,IRON)
	_beam(p,p+Vector3.BACK*.21,r*.96,BRASS)
	_beam(p,p+Vector3.BACK*.27,r*.865,IVORY)
	for j in 12:
		var a := j*PI/6
		_put(0,p+Vector3(sin(a)*r*.709,cos(a)*r*.709,.32),Vector3(.072*r,.193*r,.17),IRON,Basis(Vector3.BACK,-a))
	_beam(p+Vector3.BACK*.48,p+Vector3(-.334*r,.31*r,.48),r*.053,IRON)
	_beam(p+Vector3.BACK*.49,p+Vector3(.35*r,.526*r,.49),r*.039,IRON)
	_put(2,p+Vector3.BACK*.60,Vector3.ONE*r*.118,COPPER)

func _cog(p: Vector3, r: float, spin: float) -> void:
	var axle := Node3D.new()
	b.root.add_child(axle)
	axle.transform = frame * Transform3D(Basis.IDENTITY,p)
	var rim := U.mesh_node(U.torus(.706*r,.925*r),U.mat(Color(BRASS),.36,.35),Vector3.ZERO,Vector3(PI/2,0,0))
	axle.add_child(rim)
	var teeth := MultiMesh.new()
	teeth.mesh = U.box(Vector3.ONE)
	teeth.transform_format = MultiMesh.TRANSFORM_3D
	teeth.instance_count = 20
	for j in 20:
		var rot := Basis(Vector3.BACK,TAU*j/20)
		teeth.set_instance_transform(j,Transform3D(rot.scaled_local(Vector3(.147,.213,.17)*r),rot*Vector3.UP*.94*r))
	var caps := MultiMeshInstance3D.new()
	caps.multimesh = teeth
	caps.material_override = U.mat(Color(BRASS),.41,.26)
	axle.add_child(caps)
	for j in 4:
		axle.add_child(U.mesh_node(U.box(Vector3(.115,1.63,.106)*r),U.mat(Color(COPPER)),Vector3.ZERO,Vector3(0,0,j*PI/4)))
	_beam(p-Vector3.BACK*r*.32,p+Vector3.BACK*r*.14,r*.24,IRON)
	_beam(p,p+Vector3.BACK*r*.18,r*.144,BRASS)
	var tw := axle.create_tween().set_loops()
	tw.tween_property(axle,"rotation:z",TAU*signf(spin),absf(spin)).as_relative()

func _clockwork() -> void:
	for i in [118,544,1015,1570,2015,2395]:
		_place(i)
		for d in [-1,1]:
			var foot := Vector3(18.5*d,0,0)
			_put(0,foot+Vector3.UP*4,Vector3(3,22,4),PATINA)
			for y in [1,8,13]:
				_put(0,foot+Vector3.UP*y,Vector3(3.7,1,4.6),BRASS)
			_beam(foot+Vector3.UP*8,Vector3(8*d,12,0),.68,IRON)
			for j in range(3,16,3):
				_beam(Vector3(j*d,12,0),Vector3((j+1.5)*d,15,0),.18,BRASS)
				_beam(Vector3((j+1.5)*d,15,0),Vector3((j+3)*d,12,0),.18,BRASS)
		for y in [12,15]:
			_put(0,Vector3(0,y,0),Vector3(38,.97,3.7),IRON)
			_put(0,Vector3(0,y,1.85),Vector3(38,.32,.17),BRASS)
		_dial(Vector3(0,14.8,2.55),4.7)
		for side in [-1,1]:
			_cog(Vector3(7.9*side,13.55,2.4),3.1,side*13.0)
	for entry in [[149,1,49],[222,-1,36],[623,1,52],[968,-1,39],[1410,1,45],[1820,-1,48],[2211,1,38]]:
		_place(entry[0],entry[1]*39.0)
		var h: float = entry[2]
		frame.basis = frame.basis.rotated(Vector3.UP,-entry[1]*.45)
		var site := Vector2(frame.origin.x,frame.origin.z)
		b.building_sites.append(Rect2(site-Vector2(16,16),Vector2(32,32)))
		_put(0,Vector3(0,h/2-15,0),Vector3(18,h+30,18),COPPER)
		for y in [h-24,h-12,h-8,h+1]:
			_put(0,Vector3(0,y,0),Vector3(20,1.5,20),IRON)
			_put(0,Vector3(0,y+.82,0),Vector3(20.5,.38,20.5),GOLD)
		for k in 4:
			frame.basis = frame.basis.rotated(Vector3.UP,PI/2)
			_dial(Vector3(0,h-3.6,9.6),4.36)
			for x in [-8,8]:
				_put(1,Vector3(x,h*.5-8,9.3),Vector3(.73,h+16,.73),BRASS)
			for x in [-4,0,4]:
				_put(0,Vector3(x,h-18,9.03),Vector3(2.5,8,.3),IRON)
				for y in [h-16,h-19.8]:
					_put(0,Vector3(x,y,9.26),Vector3(1.75,3.2,.32),"ffb04e",Basis.IDENTITY,true)
		_put(3,Vector3(0,h+8,0),Vector3(14,14,14),PATINA,Basis(Vector3.UP,PI/8))
		_put(2,Vector3(0,h+16,0),Vector3.ONE*2.6,BRASS)
		_cog(Vector3(0,h-26,11),7.5,22)
	for i in [242,725,1247,1820,2265]:
		_place(i,-60 if i%2 else 65)
		frame.origin.y += 66
		var mooring := Node3D.new()
		b.root.add_child(mooring)
		mooring.transform = frame
		var drift := mooring.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		drift.tween_property(mooring,"position",mooring.position+Vector3(23,5,7),9.+i%4)
		drift.tween_property(mooring,"position",mooring.position,9.+i%4)
		var town := chunks
		chunks = {}
		frame = Transform3D.IDENTITY
		frame.basis = frame.basis.rotated(Vector3.UP,.62)
		_put(2,Vector3.ZERO,Vector3(31,10,10),IVORY)
		for x in [-15,0,15]:
			var radius := 10.3 if x==0 else 9.0
			_put(1,Vector3(x,0,0),Vector3(radius,2.2,radius),COPPER,Basis(Vector3.BACK,PI/2))
			_beam(Vector3(x,-8,0),Vector3(x*.46,-14,0),.28,IRON)
		_put(0,Vector3(0,-13,0),Vector3(17,4.4,6),PATINA)
		_put(0,Vector3(-24,3,0),Vector3(8,19,1),COPPER,Basis(Vector3.BACK,.40))
		for x in range(-6,7,3):
			_put(0,Vector3(x,-13,0),Vector3(1.8,1.8,6.2),GOLD)
		_flush(mooring)
		chunks = town

	# Boilers flank the tower bases. Brass steam lines follow the bends between stations.
	for span in [[68,170,-1],[330,488,1],[827,955,-1],[1235,1370,1],[1590,1730,-1],[2100,2360,1]]:
		var side: int = span[2]
		frame = Transform3D.IDENTITY
		for i in range(span[0],span[1],10):
			if b.spans.in_gap(i, 12):
				continue
			var p := td.point_at(i,side*21.0)
			var q := td.point_at(i+10,side*21.0)
			if b.track_dist_at(p.x,p.z)<18 or b.track_dist_at(q.x,q.z)<18:
				continue
			_beam(p-Vector3.UP*15,p+Vector3.UP*5,.51,IRON)
			for y in [2.5,4.9]:
				var a: Vector3 = p+Vector3.UP*y
				var z: Vector3 = q+Vector3.UP*y
				_beam(a,z,.73,COPPER if y>4 else PATINA)
				_beam(a-.36*(z-a).normalized(),a+.36*(z-a).normalized(),.92,BRASS)
				_put(2,a,Vector3.ONE*.819,BRASS)
	for i in [102,302,468,799,991,1314,1554,1762,2028,2332,2478]:
		_place(i,30 if i%3 else -31)
		var p := frame.origin
		if b.track_dist_at(p.x,p.z)<26 or b._occupied(Vector2(p.x,p.z)):
			continue
		b.building_sites.append(Rect2(Vector2(p.x,p.z)-Vector2(8,8),Vector2(16,16)))
		var h: float = 9.0 + i%11
		_put(1,Vector3(0,h*.5-9,0),Vector3(5.4,h+18,5.4),PATINA)
		_put(2,Vector3(0,h,0),Vector3(5.4,3.4,5.4),COPPER)
		for y in [1.0,h*.53,h]:
			_put(1,Vector3(0,y,0),Vector3(5.7,.6,5.7),BRASS)
		_put(1,Vector3(0,h+4,0),Vector3(1.35,5,1.35),IRON)
		_put(1,Vector3(0,h+6,0),Vector3(1.91,.88,1.91),BRASS)
		for j in 12:
			var rot := Basis(Vector3.UP,TAU*j/12)
			_put(0,Vector3.UP*(h*.77)+rot*Vector3.BACK*5.35,Vector3(1.16,2.6,.26),IRON,rot)
			_put(0,Vector3.UP*(h*.77)+rot*Vector3.BACK*5.52,Vector3(.74,2.07,.21),"ffac4e",rot,true)


const FROST := "fff7ec"
const BERRY := "c5284f"
const BISCUIT := "ac5030"
const FIR := "147967"

func _peppermint(p: Vector3, radius: float) -> void:
	_beam(p-Vector3.BACK*.3,p+Vector3.BACK*.2,radius,BERRY)
	_beam(p+Vector3.BACK*.2,p+Vector3.BACK*.3,radius*.86,FROST)
	for j in 6:
		var a := j*TAU/6
		var mid := p+Vector3.BACK*.34
		for i in 4:
			var t := (i+.5)*.25
			var rot := Basis(Vector3.BACK,a+.67*t)
			_put(0,mid+rot*Vector3.UP*radius*t*.833,Vector3(.39*t,.285,.09)*radius,BERRY,rot*Basis(Vector3.BACK,.46*t))
	_put(2,p+Vector3.BACK*.39,Vector3.ONE*.13*radius,BERRY)

func _chalet(i: int, d: int) -> void:
	if b.spans.in_gap(i, 15):
		return
	_place(i, d*30.0)
	var pos := frame.origin
	var site := Vector2(pos.x,pos.z)
	if b.track_dist_at(pos.x,pos.z)<26 or b._occupied(site):
		return
	b.building_sites.append(Rect2(site-Vector2(12,12),Vector2(24,24)))
	frame.basis = frame.basis.rotated(Vector3.UP,-d*PI/2)
	var h := float(rng.randi_range(8,12))
	var icing: String = [BERRY,FIR,"7852a0","e77932"][rng.randi_range(0,3)]
	_put(0,Vector3(0,h/2-10,0),Vector3(14,h+20,12),BISCUIT)
	for k in 7:
		_put(0,Vector3(0,h+k+.38,0),Vector3(14-k*2,1.1,12),BISCUIT)
	for sign_x in [-1,1]:
		var rot := Basis(Vector3.BACK,-sign_x*PI/4)
		_put(0,Vector3(4*sign_x,h+3,0),Vector3(12,.85,15),icing,rot)
		_put(0,Vector3(4*sign_x,h+3.73,0),Vector3(12,.93,15),FROST,rot)
		for j in 8:
			_put(2,Vector3((j+.45)*sign_x,h+7.37-j,7.45),Vector3(.73,.70,.49),FROST)
		_put(1,Vector3(6.57*sign_x,h/2,6.1),Vector3(.34,h,.34),FROST)
		for j in range(1,int(h),2):
			_put(1,Vector3(6.57*sign_x,j,6.1),Vector3(.37,.88,.37),BERRY)
		for y in [2.6,h-2.1]:
			var p := Vector3(4*sign_x,y,6.15)
			_put(0,p,Vector3(3.23,3.4,.5),icing)
			_put(0,p+Vector3.BACK*.32,Vector3(2.65,2.86,.3),"ffbb52",Basis.IDENTITY,true)
			_put(0,p+Vector3.BACK*.5,Vector3(.2,2.86,.21),FROST)
			_put(0,p+Vector3.BACK*.5,Vector3(2.8,.21,.21),FROST)
			_put(0,p+Vector3(0,-1.73,.3),Vector3(3.65,.44,1),FROST)
			_put(0,Vector3(7.1*sign_x,y,0),Vector3(.34,3.5,5.8),icing)
			for z in [-1.4,1.4]:
				_put(0,Vector3(7.3*sign_x,y,z),Vector3(.18,2.87,2.33),"ffbc62",Basis.IDENTITY,true)
	_put(0,Vector3(0,1.84,6.2),Vector3(3,5.1,.52),icing)
	_put(0,Vector3(0,4.65,6.6),Vector3(4.3,.58,2),FROST)
	_put(0,Vector3(4.5,h+5.4,-2),Vector3(2.1,5.6,2.15),BISCUIT)
	_put(0,Vector3(4.5,h+8.26,-2),Vector3(2.5,.58,2.55),FROST)
	_peppermint(Vector3(0,h+2.2,6.31),1.74)

func _pine(i: int, offset: float, size: float) -> void:
	_place(i,offset)
	var site := Vector2(frame.origin.x,frame.origin.z)
	if b.track_dist_at(site.x,site.y) < 33 or b._occupied(site):
		return
	b.building_sites.append(Rect2(site-Vector2(16,16),Vector2(32,32)))
	frame.basis = frame.basis.scaled(Vector3.ONE*size)
	_put(1,Vector3(0,-4,0),Vector3(2.6,33,2.6),BISCUIT)
	for k in 5:
		var y := 10.0+6.1*k
		var r := 14.0-1.98*k
		_put(3,Vector3(0,y,0),Vector3(r,15,r),FIR)
		_put(3,Vector3(0,y+3.12,0),Vector3(r*.89,12,r*.89),FROST)
		for j in 16:
			var a := TAU*(j+k*.5)/16
			var p := Vector3(sin(a)*r*.924,y-5.82,cos(a)*r*.924)
			_put(2,p,Vector3.ONE*.91,[GOLD,BERRY,"40cbea","e6619d"][j%4])
	_put(2,Vector3(0,42,0),Vector3.ONE*2,GOLD)
	for j in 5:
		var rot := Basis(Vector3.BACK,TAU*j/5)
		_put(3,Vector3(0,42,0)+rot*Vector3.UP*2.24,Vector3(1.58,3.85,1.58),GOLD,rot)

func _sugarpine() -> void:
	for site in [[136,-44,1.24],[207,49,.91],[455,-50,1.18],[822,57,1.4],[1128,-46,.98],[1620,50,1.1],[2085,45,1.25]]:
		_pine(site[0],site[1],site[2])
	for x in [[68,376],[675,889],[1260,1485],[1930,2180]]:
		for i in range(x[0],x[1],22):
			_chalet(i,1)
			if i > 145 or i<100:
				_chalet(i,-1)
	for i in [113,338,796,1142,1423,1765,2120]:
		_place(i)
		for j in 32:
			var a := PI*j/32
			var p := Vector3(18.8*cos(a),15*sin(a),0)
			var q := Vector3(18.8*cos(a+PI/32),15*sin(a+PI/32),0)
			_beam(p,q,1.08,BERRY if j%2 else FROST)
			_beam(p*1.105,q*1.105,.34,FIR)
			if j%2 and j>5 and j<27:
				_put(2,p*.898,Vector3.ONE*.49,[GOLD,"fc5e72","79f7e0"][j%3],Basis.IDENTITY,true)
		_peppermint(Vector3(0,15.2,1.3),3.28)
		for side in [-1,1]:
			_put(2,Vector3(side*3.54,15.26,1.27),Vector3(1.89,1.04,.72),FIR,Basis(Vector3.BACK,side*.44))
	for i in range(68,td.n-64,28):
		if b.spans.in_gap(i, 12):
			continue
		_place(i,19 if i%3 else -19)
		_put(1,Vector3(0,1,0),Vector3(.19,8,.19),FROST)
		_peppermint(Vector3(0,5,0),1.43)


func _reserve(i: int, offset: float, radius: float) -> bool:
	_place(i,offset)
	var site := Vector2(frame.origin.x,frame.origin.z)
	if b.track_dist_at(site.x,site.y) < 17.0+radius or b._occupied(site):
		return false
	b.building_sites.append(Rect2(site-Vector2.ONE*radius,Vector2.ONE*2*radius))
	return true


func _daisy(p: Vector3, size: float, col: String) -> void:
	for j in 8:
		var rot := Basis(Vector3.BACK,TAU*j/8)
		_put(2,p+rot*Vector3.UP*size*.68,Vector3(.297,.51,.149)*size,col,rot)
	_put(2,p+Vector3.BACK*.17*size,Vector3(.46,.46,.22)*size,"ffae14")


func _meadow() -> void:
	for i in [139,233,388,582,792,972,1210,1417,1540]:
		var d := 1 if i in [139,388,792,1417] else -1
		if not _reserve(i, d*43.,18):
			continue
		var paint: String = ["ef5247","008895","476aba","ef7b36"][i%4]
		frame.basis = frame.basis.rotated(Vector3.UP,-.28*d)
		_put(1,Vector3(0,-5,0),Vector3(9.8,28,9.8),BISCUIT)
		_put(1,Vector3(0,18,0),Vector3(8.6,23,8.6),IVORY)
		for y in [8,26]:
			_put(1,Vector3(0,y,0),Vector3(9.5,1.46,9.5),paint)
		for j in 10:
			var rot := Basis(Vector3.UP,TAU*j/10)
			for y in [13,21]:
				var p := rot*Vector3(0,y,8.51)
				_put(0,p,Vector3(2.7,4.4,.24),paint,rot)
				_put(0,p+rot*Vector3.BACK*.2,Vector3(2.,3.7,.24),"344868",rot)
				_put(0,p+rot*Vector3.BACK*.37,Vector3(2.,.21,.12),IVORY,rot)
		_put(3,Vector3(0,33,0),Vector3(11,12,11),paint)
		_put(2,Vector3(0,39,0),Vector3.ONE*1.88,GOLD)
		var hub := Node3D.new()
		b.root.add_child(hub)
		hub.transform = frame*Transform3D(Basis.IDENTITY,Vector3(0,25,11))
		for j in 4:
			var sail := Node3D.new()
			hub.add_child(sail)
			sail.rotation.z = PI*.5*j+.58
			sail.add_child(U.mesh_node(U.box(Vector3(.51,19,.58)),U.mat(Color("663f38")),Vector3(0,9,0)))
			sail.add_child(U.mesh_node(U.box(Vector3(3.6,14,.31)),U.mat(Color(paint)),Vector3(1.9,11,0)))
			for k in 5:
				sail.add_child(U.mesh_node(U.box(Vector3(2.91,2.17,.41)),U.mat(Color(IVORY)),Vector3(1.88,5.5+k*2.72,0)))
		hub.create_tween().set_loops().tween_property(hub,"rotation:z",TAU,16.0+i%7).as_relative()
		_beam(Vector3(0,25,7),Vector3(0,25,12),2.3,GOLD)
		_daisy(Vector3(0,25,12),2.45,IVORY)
	for i in [103,499,831,1173,1486]:
		_place(i)
		for j in 24:
			var a := j*PI/24
			var p := Vector3(18*cos(a),14*sin(a),0)
			var q := Vector3(18*cos(a+PI/24),14*sin(a+PI/24),0)
			_beam(p,q,.64,FIR)
			if j%2==0:
				_daisy(p+Vector3.BACK*.48,2.74 if j==12 else 1.42,[IVORY,"fa6086","ffce54"][(j/2)%3])
	# Colour blocks of tulips use one bud mesh per stem.
	for i in range(56,td.n-70,4):
		_place(i,18.6 if i%8==0 else -18.6)
		var col: String = ["ff406f","ffc224","f47831","ae71f2","fff3cd"][(i/46)%5]
		for k in 4:
			var p := Vector3(rng.randf_range(-1.5,1.5),0,k*1.9)
			var loc := frame*p
			p.y = b.height_at(loc.x,loc.z)-frame.origin.y
			_put(0,p+Vector3.UP*.82,Vector3(.16,2.1,.16),FIR)
			_put(2,p+Vector3.UP*1.8,Vector3(.59,.83,.59),col)


func _flame(p: Vector3, size: float) -> void:
	_put(3,p-Vector3.UP*size,Vector3(1.22,1.1,1.22)*size,IRON,Basis(Vector3.BACK,PI))
	for j in [-1,0,1]:
		var rot := Basis(Vector3.BACK,-j*.38)
		_put(3,p+Vector3(.53*j,1-abs(j)*.48,0)*size,Vector3(.58,3.2-abs(j)*.9,.54)*size,"ff4610",rot,true)
	_put(3,p+Vector3(0,.42,.45)*size,Vector3(.53,2.25,.5)*size,"ffbc27",Basis.IDENTITY,true)


func _bastion(p: Vector3, r: float, h: float) -> void:
	_put(1,p+Vector3.UP*(h*.5-16),Vector3(r,h+32,r),"3a3148")
	for y in [4,h*.45,h*.71,h-1]:
		_put(1,p+Vector3.UP*y,Vector3(r*1.09,1.25,r*1.09),"685068")
		_put(1,p+Vector3.UP*(y-.73),Vector3(r*1.04,.24,r*1.04),"ff642a",Basis.IDENTITY,true)
	for j in 10:
		var rot := Basis(Vector3.UP,TAU*j/10)
		_put(0,p+rot*Vector3(0,h+1,r*.91),Vector3(.38*r,3.6,.4*r),"53405a",rot)
		for y in [.58*h,.83*h]:
			_put(0,p+rot*Vector3(0,y,r*.97),Vector3(.165*r,.14*h,.24),"ff8a20",rot,true)
	_put(3,p+Vector3.UP*(h+6),Vector3(r*.9,14,r*.9),"9c2539")
	_put(1,p+Vector3.UP*(h+16),Vector3(.24,8,.24),BRASS)
	_put(0,p+Vector3(3.15,h+18,0),Vector3(6.3,3.5,.15),BERRY)
	_put(0,p+Vector3(2.1,h+18,0),Vector3(1.44,1.44,.24),GOLD,Basis(Vector3.BACK,.785))


func _keep() -> void:
	for i in [132,481,972,1420,1880]:
		_place(i)
		for d in [-1,1]:
			_bastion(Vector3(d*26,0,0),7.6,29.+(i%3)*3)
			_beam(Vector3(d*19,8,0),Vector3(d*10,15,0),1.6,"4e3949")
			_flame(Vector3(d*14,12,4),1.68)
		_put(0,Vector3(0,17,0),Vector3(47,7,6),"513549")
		_put(0,Vector3(0,13.4,0),Vector3(45,.71,6.5),BRASS)
		for k in range(-4,5):
			_put(0,Vector3(4*k,21,0),Vector3(2.8,3,6.1),"755064")
			_put(3,Vector3(4*k,12,0),Vector3(.85,3.2,.82),IRON,Basis(Vector3.BACK,PI))
		for s in [5.8,4.75,3.68]:
			_put(0,Vector3(0,17,3.62+(6-s)*.35),Vector3(s,s,.62),GOLD if s==4.75 else IRON,Basis(Vector3.BACK,.785))
		_flame(Vector3(0,16.6,5.1),1.13)
	for i in range(68,td.n-65,36):
		if b.spans.in_gap(i, 12):
			continue
		for d in [-1,1]:
			_place(i,d*19.)
			_put(1,Vector3(0,-1,0),Vector3(.62,11,.62),IRON)
			_put(1,Vector3(0,3.8,0),Vector3(.8,.6,.8),BRASS)
			_flame(Vector3(0,5.5,0),1.11)
	for i in [250,392,650,822,1111,1220,1637,1770,2090]:
		if _reserve(i,57 if i%2 else -58,16):
			_bastion(Vector3.ZERO,14,51.+i%20)
	for j in 140:
		var i := rng.randi_range(0,td.n-1)
		_place(i, rng.randf_range(-40,40))
		_put(2,Vector3.UP*rng.randf_range(9,38),Vector3(.15,.32,.15),"ff933a",Basis.IDENTITY,true)


func _ribbon_sky() -> void:
	# A slow ripple in a translucent curtain above the mountain ridgeline.
	var m := MB.new()
	for j in 257:
		var t := TAU*j/256
		var radius := 424.+sin(t*5)*52.
		var p := Vector3(cos(t)*radius,121.+sin(t*6)*32.+cos(t*13)*14.,sin(t)*radius)
		m.add(p,Vector3.UP,Vector2(t,0))
		m.add(p+Vector3.UP*(106.+31.*cos(t*9)),Vector3.UP,Vector2(t,1))
		if j>0:
			m.quad(2*j-2,2*j,2*j+1,2*j-1)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/horizons/aurora.gdshader")
	var curtain := U.mesh_node(m.commit(),mat)
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(curtain)


func _planet(p: Vector3, radius: float, tint: String, orbit: String) -> void:
	_put(2,p,Vector3.ONE*radius,tint)
	for scale in [1.32,1.57]:
		var rot := Basis(Vector3.BACK,.37)*Basis(Vector3.RIGHT,.23)
		for j in 48:
			var a := TAU*j/48
			var p0 := rot*Vector3(cos(a),0,sin(a))
			var p1 := rot*Vector3(cos(a+TAU/48),0,sin(a+TAU/48))
			_beam(p+p0*radius*scale,p+p1*radius*scale,radius*(.035 if scale>1.5 else .068),orbit,true)


func _station() -> void:
	_ribbon_sky()
	frame = Transform3D.IDENTITY
	_planet(Vector3(-89,98,-333),36.,"bb82e2","ffecaf")
	_planet(Vector3(289,111,254),24.,"48cdc7","efbbff")
	for i in [164,334,642,830,1145,1366,1664,1915,2118]:
		var side := 1 if i%3 else -1
		if not _reserve(i,side*46.,19):
			continue
		var h: float = 18.+i%13
		_put(1,Vector3(0,h/2-20,0),Vector3(15,h+40,15),"33487b")
		_put(2,Vector3(0,h,0),Vector3(16,15,16),"d6eaff")
		for j in 20:
			var rot := Basis(Vector3.UP,TAU*j/20)
			_put(0,rot*Vector3(0,h-4,14.98),Vector3(3.56,4.1,.42),"63e7f5",rot,true)
			_put(0,rot*Vector3(0,h-12,15),Vector3(2.8,3,.44),"ffd984",rot,true)
		for y in [h-16,h-8,h]:
			_put(1,Vector3(0,y,0),Vector3(16.8,.91,16.8),"98abc7")
			_put(1,Vector3(0,y+.61,0),Vector3(16.42,.45,16.42),"67f6eb",Basis.IDENTITY,true)
		var axis := Vector3(-side*.51,.585,.632).normalized()
		var p := Vector3(0,h+6,0)
		_beam(p,p+axis*31.,4.4,INK)
		for j in [16,21,26,30]:
			_beam(p+axis*j,p+axis*(j+1.3),4.82,"bacce3")
		_beam(p+axis*30.,p+axis*32.,5.38,"7853a9")
		_beam(p+axis*31.,p+axis*32.3,4.28,"65edff",true)
	for i in [108,514,911,1395,1832,2147]:
		_place(i)
		for j in 28:
			var a := PI*j/28
			var z := a+PI/28
			var p := Vector3(cos(a)*19,sin(a)*15,0)
			var q := Vector3(cos(z)*19,sin(z)*15,0)
			_beam(p,q,1.09,"445193")
			_beam(p+Vector3.BACK*1.06,q+Vector3.BACK*1.06,.28,"77f4ff" if j%7 else "f8de89",true)
		_planet(Vector3(0,15,1.4),3.4,"9862bd","ffdfa2")
	for i in range(80,td.n-50,38):
		if b.spans.in_gap(i, 12):
			continue
		_place(i,21 if i%4==0 else -21)
		for j in [-1,0,1]:
			_put(3,Vector3(j*1.13,1.34,0),Vector3(1.1,10.-abs(j)*3.,1.4),"70dce6",Basis(Vector3.BACK,-j*.36))


func _prism() -> void:
	var colors := ["47fcf6","ff3696","9f82ff","ffad4f"]
	# Building blocks alternate window patterns so the skyline reads at speed.
	for i in range(89,td.n-40,34):
		for side in [-1,1]:
			if not _reserve(i,side*rng.randf_range(39,66),17):
				continue
			var h := float(rng.randi_range(32,102))
			var accent: String = colors[rng.randi_range(0,3)]
			var width := rng.randf_range(7,12)
			_put(0,Vector3(0,h*.5-25,0),Vector3(width*2,h+50,width*2),"1e1c42")
			_put(0,Vector3(0,h+2,0),Vector3(width*1.5,4,width*1.5),"36346a")
			_put(0,Vector3(0,h-.48,0),Vector3(width*2.12,1.2,width*2.12),accent,Basis.IDENTITY,true)
			_put(1,Vector3(0,h+7,0),Vector3(.23,12,.23),"cfe8ff")
			_put(2,Vector3(0,h+13,0),Vector3.ONE*.66,accent,Basis.IDENTITY,true)
			for face in 4:
				frame.basis = frame.basis.rotated(Vector3.UP,PI/2)
				_put(0,Vector3(width,h*.5,width),Vector3(.38,h,.38),accent,Basis.IDENTITY,true)
				for j in range(4,int(h)-3,5):
					_put(0,Vector3(0,j,width+.04),Vector3(width*1.76,2.4,.12),"433565")
					if rng.randf()>.2:
						_put(0,Vector3(width*.33,j,width+.19),Vector3(width*.74,.62,.23),accent,Basis.IDENTITY,true)
					if rng.randf()>.45:
						_put(0,Vector3(-width*.48,j,width+.19),Vector3(width*.59,.62,.23),"8d85fb",Basis.IDENTITY,true)
	for start in [90,399,810,1205,1610,2121,2390]:
		if b.spans.in_gap(start,10): continue
		for k in 6:
			_place(start+k*13)
			var col: String = colors[k%4]
			for d in [-1,1]:
				var a := Vector3(d*18,-2,0)
				var p := Vector3(d*18,8,0)
				var q := Vector3(d*7,16,0)
				for pair in [[a,p],[p,q],[q,Vector3.UP*16]]:
					_beam(pair[0],pair[1],.79,INK)
					_beam(pair[0]+Vector3.BACK*.68,pair[1]+Vector3.BACK*.68,.28,col,true)
					_beam(pair[0]*.94,pair[1]*.94,.16,col,true)
				_put(2,p,Vector3.ONE*.92,col,Basis.IDENTITY,true)
	# Floating geometric sculptures mark the exits from each light tunnel.
	for i in [182,497,899,1297,1699,2211,2482]:
		_place(i,33 if i%2 else -33)
		var center := Vector3.UP*21
		for j in 5:
			var a := TAU*j/5
			var v := Vector3(cos(a)*9,0,sin(a)*9)
			var u := Vector3(cos(a+TAU/5)*9,0,sin(a+TAU/5)*9)
			_beam(center+v,center+u,.31,"ffe785",true)
			for s in [-1,1]:
				_beam(center+v,center+Vector3.UP*s*14,.38,colors[(i+j)%4],true)
		_put(2,center,Vector3.ONE*3.5,"fff0df",Basis.IDENTITY,true)


# Animated details sit well above the player camera and are grouped by pivot.
func _gondola(i: int) -> void:
	_place(i)
	for d in [-1,1]:
		_put(1,Vector3(d*51,3,0),Vector3(.79,62,.79),FIR)
		_put(0,Vector3(d*51,34,0),Vector3(4,1.22,4),BERRY)
	_beam(Vector3(-51,34,0),Vector3(51,34,0),.18,INK)
	var car := Node3D.new()
	b.root.add_child(car)
	var home := frame
	car.transform = home*Transform3D(Basis.IDENTITY,Vector3(-37,27.6,0))
	var prev := chunks
	chunks = {}
	frame = Transform3D.IDENTITY
	_put(0,Vector3.ZERO,Vector3(8.6,6,5.6),BERRY)
	_put(0,Vector3.UP*.7,Vector3(8.9,3.1,5.78),"315777")
	_put(0,Vector3.UP*3,Vector3(9.25,.84,6.05),FROST)
	_put(0,Vector3.DOWN*1.45,Vector3(8.94,.4,5.79),GOLD)
	for x in [-4,0,4]:
		_put(0,Vector3(x,.7,0),Vector3(.38,3.3,6.0),BERRY)
	_beam(Vector3.UP*3,Vector3.UP*6.4,.25,IRON)
	_flush(car)
	chunks = prev
	frame = home
	var lift := car.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	lift.tween_property(car,"position",home*Vector3(37,27.6,0),13.)
	lift.tween_property(car,"position",car.position,13.)


func _festoon(i: int, color: String) -> void:
	if b.spans.in_gap(i,18): return
	_place(i)
	for d in [-1,1]:
		_put(1,Vector3(d*19.,5,0),Vector3(.35,23,.35),INK)
		_put(2,Vector3(d*19.,16.5,0),Vector3.ONE*.79,GOLD)
	for j in range(-9,10):
		var p := Vector3(j*2.,11.6+j*j*.05,0)
		if j<9:
			_beam(p,Vector3((j+1)*2.,11.6+(j+1)*(j+1)*.05,0),.08,INK)
		else:
			_beam(p,Vector3(19,16.5,0),.08,INK)
		if j==-9:
			_beam(p,Vector3(-19,16.5,0),.08,INK)
		_put(1,p-Vector3.UP*.34,Vector3(.23,.73,.23),INK)
		_put(2,p-Vector3.UP*.85,Vector3(.39,.51,.39),color if j%2 else "ffde80",Basis.IDENTITY,true)


func _skyrail() -> void:
	# Two sky trains passing between the towers at different heights.
	for i in [198,783,1162,1860,2372]:
		_place(i)
		var home := frame
		for h in [35.,47.]:
			_put(0,Vector3(0,h,0),Vector3(125,1.27,5.5),INK)
			_put(0,Vector3(0,h,2.8),Vector3(125,.38,.3),"fe50bd",Basis.IDENTITY,true)
			var car := Node3D.new()
			b.root.add_child(car)
			var dir := 1 if h>40 else -1
			car.transform = home*Transform3D(Basis.IDENTITY,Vector3(-dir*37,h+3.4,0))
			var prev := chunks
			chunks = {}
			frame = Transform3D.IDENTITY
			for x in [-17,0,17]:
				_put(0,Vector3(x,0,0),Vector3(16.6,5.4,4.86),"53428b")
				_put(0,Vector3(x,2.6,0),Vector3(16.6,.44,5),"fff1cd")
				for j in 5:
					_put(0,Vector3(x+j*3-6,.42,0),Vector3(2.36,2.35,4.96),"66e4ff",Basis.IDENTITY,true)
			_flush(car)
			frame = home
			chunks = prev
			var tw := car.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			tw.tween_property(car,"position",home*Vector3(dir*37,h+3.4,0),5.)
			tw.tween_property(car,"position",car.position,5.)
