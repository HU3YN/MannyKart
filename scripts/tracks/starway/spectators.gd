extends "res://scripts/tracks/horizons/festival.gd"
## Three local fan clubs. Bake each body and waving limb once, then share
## the meshes across the route. All motion is local to the scenery nodes.
const Plan = preload("res://scripts/tracks/starway/route.gd")
const COATS := ["fff5df", "243b68", "f78836"]
const SCARVES := ["e54453", "22bed1", "ed3c80"]
const CREAM := "fff9e9"
const PAWS := ["523547", "ffa426", "ffedc9"]
const SITES := [[81,1],[119,-1],[181,1],[264,-1],[365,1],[436,-1],[552,1],
	[657,-1],[756,1],[842,-1],[911,1],[1088,-1],[1196,1],[1297,-1],
	[1395,1],[1493,-1],[1580,1],[1800,-1],[1880,1],[1960,-1],[2055,1],
	[2147,-1],[2234,1],[2310,-1],[2357,1]]
var parts: Array = []
var mb := MB.new()

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed + 601
	for kind in 3:
		parts.append([_body(kind), _arm(kind)])
	for site in SITES:
		var i: int = site[0]
		var side: int = site[1]
		var kind := 0 if i < 794 or i > 2210 else (1 if i < 1588 else 2)
		# Try the opposite side if there is a building or a Free Drive road.
		for offset in [27.,-27.,34.,-34.]:
			var pos := td.point_at(i, side * offset)
			var p := Vector2(pos.x, pos.z)
			if not b.clear_site(p, 6.5): continue
			pos.y = Plan.ground(p)
			var toward := (td.pts[td.widx(i-19)] - pos).slide(Vector3.UP).normalized()
			frame = Transform3D(Basis.looking_at(-toward), pos)
			_stand(kind, i)
			break
	_flush()

func _stand(kind: int, i: int) -> void:
	var trim: String = SCARVES[kind]
	# Extend below sloping ground and the cutaway edges of launch ramps.
	_put(1, Vector3.DOWN*3., Vector3(5.95,10.,5.95), INK)
	_put(1, Vector3.UP*.94, Vector3(6.,1.72,6.), trim)
	_put(1, Vector3.UP*1.98, Vector3(6.12,.37,6.12), CREAM, Basis.IDENTITY, kind == 2)
	for j in 16:
		var a := Basis(Vector3.UP, TAU*j/16.)
		_put(0, a.z*5.94+Vector3.UP*.97, Vector3(.8,.8,.18), CREAM, a*Basis(Vector3.BACK,PI/4))
	# Small pennants silhouette the stands from the road.
	for side in [-1,1]:
		var pole := Vector3(side*3.94,2.,-3.37)
		_beam(pole,pole+Vector3.UP*8.,.12,INK)
		_put(2,pole+Vector3.UP*8.,Vector3.ONE*.33,GOLD)
		_put(3,pole+Vector3(side*1.59,6.54,0),Vector3(1.22,3.33,.17),trim,Basis(Vector3.BACK,-side*PI/2.))
		_put(0,pole+Vector3(side*.82,6.54,.18),Vector3(.78,.78,.08),CREAM,Basis(Vector3.BACK,PI/4.))
	_fan(kind, i, -2.61, 1.22)
	_fan(kind, i, 2.62, .89)

func _fan(kind: int, i: int, x: float, size: float) -> void:
	var actor := U.mesh_node(parts[kind][0], U.vcol_mat(.66))
	actor.name = ["Lamb", "Penguin", "Tabby"][kind] + str(i) + ("A" if x < 0 else "B")
	actor.transform = frame * Transform3D(Basis(Vector3.UP, -.09*x).scaled(Vector3.ONE*size), Vector3(x,2.16,0))
	actor.visibility_range_end = 265.
	b.root.add_child(actor)
	var beat := rng.randf_range(.31,.46)
	for d in [-1,1]:
		var arm := U.mesh_node(parts[kind][1], U.vcol_mat(.66), Vector3(d*.96,1.82,.32))
		arm.visibility_range_end = 265.
		actor.add_child(arm)
		arm.rotation.z = d*1.1
		var wave := arm.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		wave.tween_property(arm, "rotation:z", d*2.41, beat)
		wave.tween_property(arm, "rotation:z", d*1.1, beat)
	var hop := actor.create_tween().set_loops()
	hop.tween_property(actor,"position:y",actor.position.y+.46*size,beat).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(actor,"position:y",actor.position.y,beat).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	hop.tween_interval(beat*2.)

# Unit ellipsoids with inverse-scale normals. The optional taper makes a
# rounded point for ears, beaks, and flippers.
func _oval(p: Vector3, s: Vector3, hue: String, tilt := 0., taper := 0.) -> void:
	var rot := Basis(Vector3.BACK, tilt)
	var col := Color(hue).srgb_to_linear()
	# Spend the extra loops on silhouettes, keeping tiny facial features light.
	var large := s.x >= 1.2
	var rings := 10 if large else 6
	var segments := 18 if large else 10
	var stride := segments+1
	for j in rings+1:
		var a := PI*(float(j)/rings-.5)
		for k in stride:
			var t := k*TAU/segments
			var n := Vector3(cos(t)*cos(a), sin(a), sin(t)*cos(a))
			var q := n * Vector3(1.-n.y*taper,1.,1.-n.y*taper)
			n.y += taper*(1.-n.y*n.y)
			var v := mb.add(p+rot*(q*s),rot*(n/s).normalized(),Vector2.ZERO,col)
			if j and k:
				if j > 1: mb.tri(v-stride-1,v-stride,v)
				if j < rings: mb.tri(v-stride-1,v,v-1)

func _finish() -> ArrayMesh:
	var mesh := mb.commit()
	mb = MB.new()
	return mesh

func _arm(kind: int) -> ArrayMesh:
	_oval(Vector3(0,-.59,0),Vector3(.38,.91,.41),COATS[kind],0.,.22)
	if kind != 1: _oval(Vector3(0,-1.23,0),Vector3(.39,.43,.4),PAWS[kind])
	return _finish()

func _body(kind: int) -> ArrayMesh:
	var coat: String = COATS[kind]
	var scarf: String = SCARVES[kind]
	_oval(Vector3(0,1.41,0),Vector3(1.32,1.29,1.04),coat,0.,.14)
	_oval(Vector3(0,1.31,.62),Vector3(.98,1.,.52),CREAM)
	_oval(Vector3(0,2.46,0),Vector3(1.31,.36,1.12),scarf)
	_oval(Vector3(.55,1.94,1.05),Vector3(.31,.77,.17),scarf,.27)
	_oval(Vector3(0,3.66,0),Vector3(1.65,1.45,1.34),coat)
	if kind == 0:
		_oval(Vector3(0,3.56,.51),Vector3(1.37,1.23,1.07),"bb7850")
		for j in range(-2,3):
			_oval(Vector3(.52*j,4.98-.13*j*j,.62),Vector3(.64,.61,.68),CREAM)
	elif kind == 1:
		_oval(Vector3(0,4.96,0),Vector3(1.52,.43,1.31),scarf)
		_oval(Vector3(0,5.15,0),Vector3(1.35,.95,1.15),"eb4a65",-.21)
		_oval(Vector3(-.37,6.05,0),Vector3.ONE*.43,CREAM)
		_oval(Vector3(0,3.3,1.45),Vector3(.46,.26,.52),"ffa321")
	else:
		for j in range(-1,2):
			_oval(Vector3(.41*j,4.68,.87),Vector3(.16,.5,.18),"b94a2d",-.14*j,.35)
	for d in [-1,1]:
		_oval(Vector3(.68*d,.32,.57),Vector3(.57,.33,.75),PAWS[kind])
		if kind == 0:
			_oval(Vector3(1.73*d,3.97,0),Vector3(.87,.45,.43),coat,-d*.41)
			_oval(Vector3(1.83*d,3.97,.22),Vector3(.54,.28,.26),"ffab94",-d*.41)
		elif kind == 1:
			_oval(Vector3(.5*d,3.62,.86),Vector3(.85,1.04,.58),CREAM)
		else:
			_oval(Vector3(1.08*d,4.82,0),Vector3(.62,1.14,.64),coat,-d*.31,.53)
			_oval(Vector3(1.08*d,4.87,.37),Vector3(.35,.71,.34),"ff9a88",-d*.31,.5)
		var z: float = [1.47,1.43,1.25][kind]
		_oval(Vector3(d*.59,3.82,z),Vector3(.206,.31,.145),"251938")
		_oval(Vector3(d*.59-.045,3.95,z+.12),Vector3.ONE*.074,CREAM)
		_oval(Vector3(d*.91,3.46,z-.15),Vector3(.254,.13,.125),"ff9686")
		if kind != 1:
			_oval(Vector3(d*.24,3.25,z+.05),Vector3(.47,.4,.33),CREAM)
	if kind != 1:
		_oval(Vector3(0,3.43,1.88 if kind==0 else 1.67),Vector3(.24,.165,.17),INK,0.,-.3)
	return _finish()
