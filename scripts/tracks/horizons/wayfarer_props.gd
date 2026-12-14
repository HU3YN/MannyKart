extends "res://scripts/tracks/horizons/landmarks.gd"
func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	match b.def.wayfarer:
		0: _station_yard()
		1: _orchard()
		2: _regatta()
		3: _orbital()
	_flush()

# Place the whole object beyond the shoulder, including on adjacent switchbacks.
func _site(i: int, side: float, extent: float) -> bool:
	if b.spans.in_gap(i,12) or not _reserve(i,side,extent):
		return false
	frame.origin.y = b.height_at(frame.origin.x,frame.origin.z)
	return true

func _station_yard() -> void:
	const BRASS := "ffb551"
	const STEEL := "16434b"
	# Cast-iron station roofs and illuminated clocks over the concourse.
	for start in [100,645,1306,1848,2185]:
		for j in 4:
			_place(start+12*j)
			_arch(20.,18.,.79,STEEL,BRASS)
			for side in [-1,1]:
				_put(0,Vector3(side*19,-3,0),Vector3(2,24,2),STEEL)
				_put(0,Vector3(side*19,7.4,0),Vector3(2.5,1.4,2.5),BRASS)
				_put(0,Vector3(side*13,16,-4),Vector3(19,.64,14),STEEL,Basis(Vector3.BACK,-side*.37))
				_put(0,Vector3(side*13,15.6,-4),Vector3(18,.13,13),BRASS,Basis(Vector3.BACK,-side*.37),true)
		_place(start)
		_disc(Vector3.UP*17,5.5,2,STEEL)
		_disc(Vector3(0,17,1.05),4.9,.48,BRASS)
		_disc(Vector3(0,17,1.36),4.35,.26,PEARL,true)
		for j in 12:
			var rot := Basis(Vector3.BACK,TAU*j/12)
			_put(0,Vector3(0,17,1.6)+rot*Vector3.UP*3.65,Vector3(.4,.91,.3),STEEL,rot)
		for hand in [Vector3(-1.4,1.3,0),Vector3(1.6,2.7,0)]:
			_beam(Vector3(0,17,1.84),Vector3(0,17,1.84)+hand,.26,RED)
	# Elevated carriages wind along the rim of each canyon, in alternating liveries.
	for start in [150,420,815,1370,1813]:
		var side := -1 if start%2 else 1
		for j in 10:
			var i: int = start+j*13
			_place(i,side*32.)
			if b.track_dist_at(frame.origin.x,frame.origin.z)<25.: continue
			_put(0,Vector3(0,9,0),Vector3(9,1.6,17),INK)
			# Independent piers also support the end cars where the line
			# breaks for a nearby section of road or a steep drop.
			var floor_y: float = b.height_at(frame.origin.x,frame.origin.z) - frame.origin.y
			var base := minf(floor_y - 6.0, -5.0)
			_put(0,Vector3(0,(base+9.)*.5,0),Vector3(4,9.-base,4),STEEL)
			_put(0,Vector3(0,7.7,0),Vector3(7.6,1.4,8),BRASS)
			for brace in [-1,1]:
				_beam(Vector3(0,2,0),Vector3(0,8,brace*6),.68,STEEL)
			var body := "af3431" if j%3 else STEEL
			_put(0,Vector3(0,13,0),Vector3(6,6,12.3),body)
			_put(0,Vector3(0,16,0),Vector3(6.7,.8,12.8),INK)
			_put(0,Vector3(0,11.8,0),Vector3(6.1,.37,12.45),BRASS)
			for k in 4:
				_put(0,Vector3(0,14,k*3-4.5),Vector3(6.14,2.2,2),PEARL,Basis.IDENTITY,true)
			for k in [-4,4]:
				_put(1,Vector3(0,10,k),Vector3(1.24,6.6,1.24),INK,Basis(Vector3.BACK,PI/2))
	for i in range(110,td.n-60,86):
		if not _site(i,54. if i%4 else -54.,12.): continue
		var h := rng.randf_range(20,48)
		_put(1,Vector3.UP*(h*.5-6),Vector3(8,h+14,8),"ac5533")
		for k in 4:
			_put(1,Vector3.UP*(h-5*k),Vector3(8.5,.65,8.5),BRASS)
		_put(3,Vector3.UP*(h+6),Vector3(10,12,10),STEEL)

func _orchard() -> void:
	# Orchard rows in warm autumn colours. Fruit follows the crown silhouette.
	for i in range(88,td.n-35,16):
		for side in [-1,1]:
			if b.spans.depths[i] > 5.:
				_reeds(i,side)
				continue
			if not _site(i,side*rng.randf_range(27,40),7.): continue
			var h := rng.randf_range(7,13)
			_put(1,Vector3.UP*(h*.5-3),Vector3(1.2,h+6,1.2),"794027")
			var leaf: String = ["db6327","ffad39","a0b749","ca392b"][rng.randi_range(0,3)]
			for j in 3:
				_put(2,Vector3((j-1)*2.4,h+(3. if j==1 else 0.),0),Vector3(4.4,5.4,5),leaf)
			for j in 7:
				var rad := j*TAU/7
				_put(2,Vector3(5.9*cos(rad),h-1,4.7*sin(rad)),Vector3.ONE*.92,"d42a32")
	# Painted cider mills with turning paddle wheels and roof vents.
	for i in [113,372,627,780,1084,1240,1530,1770,1920,2130]:
		for side in [1,-1]:
			if not _site(i,side*46.,20.): continue
			frame.basis = frame.basis.rotated(Vector3.UP,-side*.85)
			_put(0,Vector3(0,6,0),Vector3(27,29,17),"ad4635")
			_put(0,Vector3(0,-15,0),Vector3(27.8,35,17.8),"69515a")
			_put(0,Vector3(0,19,0),Vector3(28,1.5,18),IVORY)
			for floor_y in [6,14]:
				for z in [-4.,4.]:
					_put(0,Vector3(0,floor_y,z),Vector3(27.5,5.7,4.6),IVORY)
					_put(0,Vector3(0,floor_y,z),Vector3(27.7,4.5,3.5),"244457")
					_put(0,Vector3(0,floor_y,z),Vector3(27.9,.35,3.5),HONEY)
				for x in [-8,0,8]:
					_put(0,Vector3(x,floor_y,-8.6),Vector3(4.6,5.6,.5),IVORY)
					_put(0,Vector3(x,floor_y,-8.9),Vector3(3.5,4.6,.5),"26516b")
			for d in [-1,1]:
				_put(0,Vector3(d*7,24,0),Vector3(18,2,22),"205562",Basis(Vector3.BACK,-d*.49))
				_put(0,Vector3(d*12.7,9,8.6),Vector3(1.3,22,1),IVORY)
			_put(0,Vector3(0,28,0),Vector3(6,10,6),IVORY)
			_put(3,Vector3.UP*35,Vector3(6,6,6),RED)
			var rotor := Node3D.new()
			b.root.add_child(rotor)
			rotor.transform = frame.translated_local(Vector3(0,10,11))
			var cache := chunks
			chunks = {}
			frame = Transform3D.IDENTITY
			_disc(Vector3.ZERO,2.4,4.6,HONEY)
			for j in 16:
				var rot := Basis(Vector3.BACK,TAU*j/16)
				_put(0,rot*Vector3.UP*9.9,Vector3(4.1,1.25,4.4),IVORY,rot)
				_put(0,rot*Vector3.UP*5,Vector3(.9,10,1.4),"693730",rot)
			_flush(rotor)
			chunks = cache
			rotor.create_tween().set_loops().tween_property(rotor,"rotation:z",TAU,16.).as_relative()
			break

func _reeds(i: int, side: int) -> void:
	# Shoals stay beside the road below the surface of the millpond.
	_place(i)
	for j in 5:
		var at := Vector3(side*(18.+j*.8),1.,j*1.4)
		var h := rng.randf_range(4.,8.)
		_put(2,at,Vector3(.57,h,.62),"218e89",Basis(Vector3.BACK,sin(j+i)*.36))
	if b.spans.depths[i]<11.: return
	for j in 3:
		var at := Vector3(side*(11.+j*1.8),6.6+sin(i+j)*2.,j*3.)
		var scale_fish := rng.randf_range(.74,1.16)
		_put(2,at,Vector3(1.65,.87,.82)*scale_fish,CORAL if j%2 else HONEY)
		_put(2,at+Vector3(side*1.65,0,0)*scale_fish,Vector3(.47,1.04,.18)*scale_fish,PEARL)
		_put(2,at+Vector3(-side*.77,.15,.72)*scale_fish,Vector3.ONE*.21,INK)
		_put(2,at+Vector3(.2*side,0,0)*scale_fish,Vector3(.29,.9,.86)*scale_fish,IVORY)

func _regatta() -> void:
	# Ballasted sky yachts, each with two curved sails, a gondola and suspension lines.
	for i in range(96,td.n-15,95):
		var side := -1 if i%2 else 1
		_place(i,side*rng.randf_range(35.,66.))
		if b.track_dist_at(frame.origin.x,frame.origin.z)<32.: continue
		var ship := Node3D.new()
		b.root.add_child(ship)
		frame.origin.y += rng.randf_range(16,36)
		frame.basis = frame.basis.rotated(Vector3.UP,side*.58)
		ship.transform = frame
		var cache := chunks
		chunks = {}
		frame = Transform3D.IDENTITY
		var color: String = [CORAL,"2563be",HONEY,"129581"][i%4]
		_put(2,Vector3.ZERO,Vector3(15,4.3,5.7),INK)
		_put(2,Vector3.UP*1.4,Vector3(16,3.3,6),color)
		_put(2,Vector3.UP*2.7,Vector3(15.4,2.3,5.92),IVORY)
		_put(1,Vector3.UP*17.,Vector3(.48,31,.48),HONEY)
		for d in [-1,1]:
			var h := 24. if d==1 else 18.
			for j in 12:
				var t := (j+.5)/12.
				var w := 12.*(1.-t)+.8
				_put(0,Vector3(d*(.65+w*.5),5.+t*h,2.4*sin(PI*t)),Vector3(w,h/12.+.18,.68),
					color if (j/3)%2==0 else IVORY,Basis(Vector3.RIGHT,.36*cos(PI*t)))
			_beam(Vector3(0,31,0),Vector3(d*13,3,0),.13,IVORY)
		_put(0,Vector3(4,31,0),Vector3(8,2.6,.33),RED)
		for j in range(-3,4):
			_disc(Vector3(j*3,0,5.57-.09*j*j),.72,.36,PEARL,true)
		_flush(ship)
		chunks = cache
		var drift := ship.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		drift.tween_property(ship,"position:y",ship.position.y+4.,4.)
		drift.tween_property(ship,"position:y",ship.position.y,4.)
	for i in range(71,td.n-40,46):
		if b.spans.in_gap(i,10): continue
		_place(i)
		for side in [-1,1]:
			var p := Vector3(side*19,0,0)
			_put(1,p,Vector3(.24,25,.24),IVORY)
			_put(2,p+Vector3.UP*12,Vector3.ONE*.82,HONEY)
			for j in 3:
				_put(0,p+Vector3(side*(3.-j*.63),10.8-j,0),Vector3(6.-j*1.26,1.1,.28),CORAL if j!=1 else IVORY)

func _orbital() -> void:
	# The striped planet is above the whole flight envelope, with tilted dusty rings.
	frame = Transform3D(Basis(Vector3.BACK,.35),Vector3(-91,113,-331))
	_put(2,Vector3.ZERO,Vector3.ONE*67,"ea6450")
	for j in range(-4,5):
		var y := j*12.
		var rad := sqrt(67.*67.-y*y)+1.
		_put(1,Vector3.UP*y,Vector3(rad,7,rad),"ffa758" if j%2 else "cc4169")
	for j in 72:
		var rot := Basis(Vector3.UP,TAU*j/72)
		_put(0,rot*Vector3.RIGHT*94,Vector3(22,1.5,8.6),"ffd281",rot,true)
		_put(0,rot*Vector3.RIGHT*110,Vector3(3,1.8,9.6),MINT,rot,true)
	for i in [124,330,768,985,1432,1905,2110,2375]:
		_place(i)
		for j in 3:
			var h := Vector3(0,5,-j*6)
			for k in range(-9,10):
				var rot := Basis(Vector3.BACK,k*PI/14.)
				_put(0,h+rot*Vector3.UP*21,Vector3(4.6,2.8,3.1),INK,rot)
				_put(0,h+rot*Vector3.UP*19.5,Vector3(4.2,.42,2.4),MINT if j==1 else CORAL,rot,true)
				if j==1 and k%2==0:
					_put(0,h+rot*Vector3.UP*25,Vector3(2.5,8,3.6),"7564af",rot)
	for i in range(140,td.n-42,113):
		var d := -1 if i%2 else 1
		if not _site(i,d*52.,23.): continue
		_put(1,Vector3.UP*6,Vector3(3,56,3),"544b8e")
		_put(2,Vector3.UP*32,Vector3.ONE*5,PEARL)
		_put(1,Vector3.UP*31,Vector3(5.7,2,5.7),CORAL,Basis.IDENTITY,true)
		for side in [-1,1]:
			for j in 4:
				var p := Vector3(side*(7+4*j),32,0)
				_put(0,p,Vector3(4,11,.8),MINT,Basis.IDENTITY,true)
				_put(0,p,Vector3(3.7,10.65,.94),"333371")
				for k in [-1,0,1]:
					_put(0,p+Vector3.UP*k*2.8,Vector3(3.8,.14,1),MINT,Basis.IDENTITY,true)
