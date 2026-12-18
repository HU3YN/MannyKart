extends "res://scripts/tracks/horizons/landmarks.gd"

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed + 288
	for i in range(189,555,9):
		for d in [-1,1]:
			_place(i)
			var h: float = b.spans.depths[i]
			var side: float = d*rng.randf_range(12.7,17.)
			var at := Vector3(side,-1.6,rng.randf_range(-2.,2.))
			_put(2,at,Vector3(2.9,rng.randf_range(2.5,4.),5.3),"327e77")
			for j in 6:
				var rot := Basis(Vector3.UP,TAU*j/6.) * Basis(Vector3.BACK,.39)
				var stem := rng.randf_range(2.4,6.2)
				var p := at+Vector3.UP*.9
				_put(2,p+rot.y*stem*.62,Vector3(.65,stem*.69,.29),"66bc58" if j%2 else "3bae86",rot)
				if j in [2,4]:
					_put(2,p+rot.y*stem*1.29,Vector3(.43,1.1,.43),"ffb551",rot)
			if h<8. or rng.randf()<.24: continue
			var pad := Vector3(side*.75,h+.03,at.z)
			var bend := Vector3(side*.95,h*.46,at.z+1.5)
			_beam(at,bend,.18,"439759")
			_beam(bend,pad,.18,"6daf58")
			_put(2,pad,Vector3(4.8,.31,4.2),"5aab50")
			for j in 9:
				var rot := Basis(Vector3.UP,TAU*j/9.)*Basis(Vector3.BACK,.99)
				_put(2,pad+rot.y*1.64,Vector3(.83,2.1,.69),"fa839c" if j%2 else "ffe4df",rot)
			_put(2,pad+Vector3.UP,Vector3.ONE*1.37,HONEY)
	_flush()
	_shoals()
	_bubble_trails()

func _bubble_trails() -> void:
	var mm := MultiMesh.new()
	mm.mesh=QuadMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.instance_count=650
	for j in mm.instance_count:
		var i := rng.randi_range(207,519)
		var offset := rng.randf_range(6.1,12.8)*(1. if j%2 else -1.)
		mm.set_instance_transform(j,Transform3D(Basis.IDENTITY,td.point_at(i,offset)))
		mm.set_instance_custom_data(j,Color(rng.randf(),rng.randf(),rng.randf(),1.))
	var node := MultiMeshInstance3D.new()
	node.multimesh=mm
	node.extra_cull_margin=14.
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://assets/tracks/platinum/riviera/bubbles.gdshader")
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(node)

# Closed volumes for body, forked tail, fins and inset eyes. Local +X is
# the swimming direction. The shader bends the tail around its attachment.
func _oval(m: MB,origin: Vector3,span: Vector3,c: Color,basis := Basis.IDENTITY) -> void:
	for k in 11:
		var a := PI*(k/10.-.5)
		for j in 17:
			var phi := TAU*j/16.
			var n := Vector3(cos(a)*cos(phi),sin(a),cos(a)*sin(phi))
			var p := origin+basis*(n*span)
			var id := m.add(p,basis*(n/span).normalized(),Vector2.ZERO,c)
			if j*k>0: m.quad(id-18,id-17,id,id-1)

func _shoals() -> void:
	var m := MB.new()
	var apricot := Color("ff8b28").srgb_to_linear()
	_oval(m,Vector3.ZERO,Vector3(1.65,.73,.65),Color.WHITE)
	_oval(m,Vector3(-.18,.63,0),Vector3(.79,.35,.07),apricot,Basis(Vector3.BACK,-.12))
	for d in [-1,1]:
		_oval(m,Vector3(-1.86,.36*d,0),Vector3(.8,.33,.115),apricot,Basis(Vector3.BACK,-.63*d))
		_oval(m,Vector3(0,-.3,.68*d),Vector3(.58,.12,.38),apricot,Basis(Vector3.UP,.67*d))
		_oval(m,Vector3(.99,.15,.5*d),Vector3(.16,.16,.1),Color(.021,.014,.022))
		_oval(m,Vector3(1.04,.2,.59*d),Vector3.ONE*.045,Color(.9,.93,.96))
	var mm := MultiMesh.new()
	mm.mesh = m.commit()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = 35
	for i in mm.instance_count:
		var school := i/5
		var at := 221+school*46
		_place(at)
		frame.origin.y+=7.3+(i%5)*.71
		var s := 1.16 if i%5==0 else rng.randf_range(.56,.87)
		frame.basis=frame.basis.scaled_local(Vector3.ONE*s)
		mm.set_instance_transform(i,frame)
		mm.set_instance_custom_data(i,Color(school*.14+(i%5)*.061,s,.23*(i%5),rng.randf()))
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://assets/tracks/platinum/honeybell/koi.gdshader")
	var school_node := MultiMeshInstance3D.new()
	school_node.name="LilyPondKoi"
	school_node.multimesh=mm
	school_node.extra_cull_margin=17.
	school_node.material_override=mat
	school_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(school_node)
