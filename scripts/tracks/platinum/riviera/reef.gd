extends "res://scripts/tracks/horizons/landmarks.gd"

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed + 1083
	for i in range(623,852,8):
		_place(i)
		for d in [-1,1]:
			var at := Vector3(d*rng.randf_range(14.4,17.),-.6,rng.randf_range(-1.,1.))
			var tint: String = ["fa7467","d15b99","9580ff","31c7ae"][rng.randi_range(0,3)]
			var rock := rng.randf_range(1.6,4.)
			_put(2,at-Vector3.UP,Vector3(3.5,rock,4.9),"194663")
			_put(2,at+Vector3(1,0,3),Vector3(3.1,rock*.63,3.),"255981")
			at.y += rock*.47
			var height := rng.randf_range(2.9,6.7)
			var fan := Basis(Vector3.UP,d*rng.randf_range(.48,1.2))
			for k in range(-2,3):
				var rot := fan*Basis(Vector3.BACK,k*.39)
				var tip: Vector3 = at+rot*Vector3.UP*height*(1.-absi(k)*.12)
				_beam(at,tip,.23,tint)
				_put(2,tip,Vector3.ONE*.31,tint,Basis.IDENTITY,true)
				for side in [-1,1]:
					var branch := at.lerp(tip,.64)
					var bud := branch+rot*Vector3(side*.62,.84,0)
					_beam(branch,bud,.16,tint)
					_put(2,bud,Vector3.ONE*.21,PEARL,Basis.IDENTITY,true)
	_flush()
	_bubbles()
	_mantas()

func _bubbles() -> void:
	var mm := MultiMesh.new()
	mm.mesh = QuadMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = 670
	for j in mm.instance_count:
		var i := rng.randi_range(632,834)
		var offset := rng.randf_range(7.,12.9)*(1. if j%2 else -1.)
		mm.set_instance_transform(j,Transform3D(Basis.IDENTITY,td.point_at(i,offset)))
		mm.set_instance_custom_data(j,Color(rng.randf(),rng.randf(),rng.randf(),1.))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.extra_cull_margin = 14.
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/platinum/riviera/bubbles.gdshader")
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(node)

# One shared, tapered wing mesh. The vertex shader moves the fins and tail
# independently, leaving the centre of the body stable.
func _mantas() -> void:
	var mb := MB.new()
	for i in 49:
		var u := (i-24.)/24.
		var wing := absf(u)
		var lead := -2.3 + 3.3*pow(wing,1.5)
		var chord := .06+3.85*pow(1.-wing,1.38)
		for j in 13:
			var v := j/12.
			var y := -.16*(1.-wing)*sin(v*PI)
			var a := mb.add(Vector3(5.6*u,y,lead+chord*v),Vector3.DOWN,Vector2(u,v))
			if i*j>0: mb.quad(a-14,a-1,a,a-13)
	for i in 17:
		var f := i/16.
		for d in [-1,1]:
			var a := mb.add(Vector3(d*(.18-.16*f),0.,1.28+f*4.9),Vector3.DOWN,Vector2(0,1.1+f))
			if d==1 and i>0: mb.quad(a-3,a-2,a,a-1)
	var mesh := mb.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/platinum/riviera/manta.gdshader")
	for i in [654,723,796]:
		_place(i)
		var bank := Node3D.new()
		b.root.add_child(bank)
		bank.transform = frame
		var d := 1. if i==723 else -1.
		var goal := bank.position+frame.basis*Vector3(-9*d,.45,-4)
		bank.position += frame.basis*Vector3(6*d,0,3)
		var travel := bank.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		travel.tween_property(bank,"position",goal,9.5)
		travel.tween_property(bank,"position",bank.position,9.5)
		for j in 3:
			var ray := MeshInstance3D.new()
			bank.add_child(ray)
			ray.mesh = mesh
			ray.material_override = mat
			ray.position = Vector3(d*(j*7.-5.),7.8+j*.79,j*4.)
			ray.rotation = Vector3(.12,d*.62,-.13*d)
			ray.scale = Vector3.ONE*(1. if j==0 else .54)
			ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ray.extra_cull_margin = 2.
