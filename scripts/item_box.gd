class_name ItemBox
extends Node3D
## Collision stays at the lane centre. Only the prize moves with the animation.

const COOLDOWN := 2.2
var active := true
var respawn := 0.0
var gem: MeshInstance3D
var marker: MeshInstance3D
var t := 0.0
static var _enamel: ShaderMaterial
static var _halo: PlaneMesh
static var _shard_mesh: ArrayMesh
static var _shard_mat: ShaderMaterial
static var _shard_pm: ParticleProcessMaterial


func _ready() -> void:
	t = randf() * TAU
	if not _enamel:
		_enamel = ShaderMaterial.new()
		_enamel.shader = preload("res://shaders/item_box.gdshader")
		_halo = PlaneMesh.new()
		_halo.size = Vector2.ONE * 2.15
	gem = U.mesh_node(Items.prize_mesh(), _enamel, Vector3.ZERO)
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gem)
	# One independent progress dial per lane, aligned with the banked road.
	var dial := ShaderMaterial.new()
	dial.shader = preload("res://shaders/prize_dial.gdshader")
	marker = U.mesh_node(_halo, dial, Vector3.DOWN * 1.24)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	_process(0.0)


func _process(dt: float) -> void:
	t += dt
	gem.position.y = sin(t * 2.) * .12
	gem.rotation = Vector3(.12 * cos(t), t * 1.16, .13 * sin(t))


# Use the same clock as the kart simulation, including hit-stop and replays.
func recharge(dt: float) -> void:
	if not active:
		respawn = maxf(0., respawn - dt)
		(marker.material_override as ShaderMaterial).set_shader_parameter("ready_fraction", 1. - respawn / COOLDOWN)
		if respawn > 0.:
			return
		active = true
		gem.visible = true
		gem.scale = Vector3.ONE * .38
		create_tween().tween_property(gem, "scale", Vector3.ONE, .34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func take() -> void:
	if not active:
		return
	active = false
	gem.visible = false
	respawn = COOLDOWN
	(marker.material_override as ShaderMaterial).set_shader_parameter("ready_fraction", 0.)
	_shatter()


## Gem shards flying apart. Only spawned when the camera is close enough to see them.
func _shatter() -> void:
	var parent := get_parent()
	if parent == null or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(global_position) > 70.0 * 70.0:
		return
	_ensure_shards()
	var p := GPUParticles3D.new()
	p.amount = 14
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.process_material = _shard_pm
	p.draw_pass_1 = _shard_mesh
	p.material_override = _shard_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 12, 16))
	parent.add_child(p)
	p.global_position = gem.global_position
	p.emitting = true
	get_tree().create_timer(1.1).timeout.connect(p.queue_free)


static func _ensure_shards() -> void:
	if _shard_mesh != null:
		return
	# one small faceted wedge: a squashed tetrahedron, flat shaded
	var v := [Vector3(0, 0.16, 0), Vector3(-0.13, -0.08, 0.09), Vector3(0.14, -0.07, 0.07), Vector3(0.0, -0.06, -0.15)]
	var faces := [[0, 1, 2], [0, 2, 3], [0, 3, 1], [1, 3, 2]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var a: Vector3 = v[f[0]]
		var b: Vector3 = v[f[1]]
		var c: Vector3 = v[f[2]]
		var n := (b - a).cross(c - a).normalized()
		if n.dot((a + b + c) / 3.0) < 0.0:
			n = -n
			var tmp := b
			b = c
			c = tmp
		for q in [a, c, b]:
			st.set_normal(n)
			st.add_vertex(q)
	_shard_mesh = st.commit()
	_shard_mat = ShaderMaterial.new()
	_shard_mat.shader = load("res://shaders/shard.gdshader")
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 3.5
	pm.initial_velocity_max = 7.5
	pm.gravity = Vector3(0, -18, 0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.particle_flag_rotate_y = true
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -720.0
	pm.angular_velocity_max = 720.0
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(0.65, 0.9))
	sc.add_point(Vector2(1, 0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	# candy colours to match the gem's facets, kept rich so the pieces read as
	# crisp coloured chips rather than pastel flecks
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.2, 0.45), Color(1.0, 0.58, 0.08), Color(1.0, 0.88, 0.15), Color(0.15, 0.82, 0.42), Color(0.15, 0.55, 1.0), Color(0.62, 0.3, 1.0)])
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	_shard_pm = pm
