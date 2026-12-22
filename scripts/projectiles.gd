class_name Projectile
extends Node3D
## Rockets (homing along the track) and goo puddles.

const ROCKET_SPEED := 52.
const ALERT_DISTANCE := 48.

var kind := "rocket"
var owner_kart: Kart
var target: Kart
var race
var track: TrackData
var track_idx := 0
var lat := 0.0
var life := 0.0
var vel := Vector3.ZERO
var heading := Vector3.FORWARD
var trail: GPUParticles3D
var dead := false
var _body: Node3D
var _age := 0.0
var _gs := 0.2      # goo spread spring
var _gsv := 0.0


func init_rocket(from: Kart, tgt: Kart, r) -> void:
	kind = "rocket"
	owner_kart = from
	target = tgt
	race = r
	track = from.track
	track_idx = from.track_idx
	heading = from.heading
	position = from.position + from.heading * 2.2 + from.ground_up * 0.7
	_body = Items.rocket_model()
	add_child(_body)
	_make_trail()
	life = 7.0


func init_goo(from: Kart, r) -> void:
	kind = "goo"
	owner_kart = from
	race = r
	track = from.track
	var p := from.position - from.heading * 2.4
	var q := track.query(p, from.track_idx)
	track_idx = q["i"]
	lat = q["lat"]
	position = q["c"] + (q["right"] as Vector3) * lat
	transform.basis = Basis.looking_at(q["fwd"], q["up"])
	_body = Items.goo_model()
	add_child(_body)
	life = 45.0
	scale = Vector3(0.2, 1.6, 0.2)
	_goo_drops()


func _make_trail() -> void:
	# three layers: crisp white-cyan tongues, a small exhaust flame at the nozzle,
	# and sparse soft puffs of smoke that linger and swell behind the rocket
	Kart._ensure_textures()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 8.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.5
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(1, 0.1))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	# crisp tongues stretched along their drift (alpha shrinks them in fx_sprite)
	pm.particle_flag_align_y = true
	pm.color_ramp = Kart._ramp([Color(0.75, 1.0, 1.0, 1.0), Color(0.15, 0.85, 1.0, 1.0), Color(0.55, 0.35, 1.0, 0.0)])
	trail = GPUParticles3D.new()
	trail.amount = 36
	trail.lifetime = 0.3
	trail.process_material = pm
	trail.local_coords = false
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.62)
	q.material = Kart.fx_mat("tongue", Color.WHITE, Color(0.95, 1.0, 1.0), 1.0, 0.0, true)
	trail.draw_pass_1 = q
	trail.position = Vector3(0, 0, 0.7)
	trail.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 20, 40))
	add_child(trail)
	# smoke puffs
	var sm := ParticleProcessMaterial.new()
	sm.direction = Vector3(0, 0.3, 1)
	sm.spread = 25.0
	sm.initial_velocity_min = 0.4
	sm.initial_velocity_max = 1.2
	sm.gravity = Vector3(0, 0.8, 0)
	sm.damping_min = 1.0
	sm.damping_max = 2.0
	sm.scale_min = 0.7
	sm.scale_max = 1.1
	sm.angle_min = -180.0
	sm.angle_max = 180.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.4))
	var gt := CurveTexture.new()
	gt.curve = grow
	sm.scale_curve = gt
	sm.color_ramp = Kart._ramp([Color(0.9, 1.0, 1.0, 0.42), Color(0.92, 0.95, 1.0, 0.22), Color(0.95, 0.95, 1.0, 0.0)])
	var smoke := GPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 0.8
	smoke.process_material = sm
	smoke.local_coords = false
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sq := QuadMesh.new()
	sq.size = Vector2(0.7, 0.7)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.vertex_color_use_as_albedo = true
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_texture = Kart._smoke_tex
	smat.disable_receive_shadows = true
	sq.material = smat
	smoke.draw_pass_1 = sq
	smoke.position = Vector3(0, 0, 0.85)
	smoke.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 20, 40))
	add_child(smoke)
	# nozzle flame (same flame look as the karts' boost, cooler colours)
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/flame.gdshader")
	fm.set_shader_parameter("violet", Color(0.55, 0.85, 1.0))
	fm.set_shader_parameter("pink", Color(0.3, 0.75, 1.0))
	fm.set_shader_parameter("orange", Color(1.0, 0.55, 0.15))
	var cone := MeshInstance3D.new()
	cone.mesh = U.cyl(0.17, 0.08, 1.0, 12)
	(cone.mesh as CylinderMesh).cap_top = false
	(cone.mesh as CylinderMesh).cap_bottom = false
	cone.material_override = fm
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.basis = Basis.from_euler(Vector3(PI / 2, 0, 0)) * Basis.from_scale(Vector3(1.0, 0.8, 1.0))
	cone.position = Vector3(0, 0, 0.62 + 0.4)
	add_child(cone)


# Ignore expired shots, rockets already past the player and shots on
# another level of a crossing.
func closing_on(k: Kart) -> bool:
	if kind != "rocket" or dead or target != k or owner_kart == k:
		return false
	var gap := k.position - position
	return gap.length_squared() <= ALERT_DISTANCE * ALERT_DISTANCE and gap.dot(k.heading) > 0. \
			and absf(gap.dot(k.ground_up)) < 4. and gap.dot(heading) > 0. \
			and gap.dot(heading * ROCKET_SPEED - k.vel) > 0.


## Goo flicked out as the puddle lands.
func _goo_drops() -> void:
	Kart._ensure_textures()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -16, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(0.8, 0.8))
	sc.add_point(Vector2(1, 0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	pm.color_ramp = Kart._ramp([Color(0.85, 0.45, 1.0), Color(0.62, 0.22, 0.9)])
	var g := GPUParticles3D.new()
	g.amount = 10
	g.lifetime = 0.6
	g.one_shot = true
	g.explosiveness = 1.0
	g.local_coords = false
	g.process_material = pm
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.albedo_texture = Kart._blob_tex
	q.material = m
	g.draw_pass_1 = q
	g.position = Vector3(0, 0.3, 0)
	add_child(g)
	g.emitting = true
	get_tree().create_timer(1.0).timeout.connect(g.queue_free)


static var _burst_shader: Shader


## Impact effect in Manny Kart style: a round flash body with a bright,
## scalloped rim that opens up, plus a few flat five-point stars.
## Lasts about half a second and frees itself. `parent` is any node in the race.
static func burst_fx(parent: Node, pos: Vector3, color: Color, size := 1.6) -> Node3D:
	Kart._ensure_textures()
	if _burst_shader == null:
		_burst_shader = load("res://shaders/burst.gdshader")
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	# flash body
	var flash := MeshInstance3D.new()
	var qm := QuadMesh.new()
	# a little larger than the flash itself: the shock ring runs out past it
	qm.size = Vector2(size, size) * 1.3
	flash.mesh = qm
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a saturated body of the burst's own hue with a pale, hue-tinted rim. The
	# body is kept below full brightness (more so for light hues like cyan and
	# yellow): the filmic tonemapper bleaches bright saturated colours to pastel.
	var h := color.h
	if h > 0.1 and h < 0.2:
		h = lerpf(0.1, h, 0.3)   # yellows lean golden, which holds its colour better
	var full := Color.from_hsv(h, 0.95, 1.0)
	var lum := full.r * 0.3 + full.g * 0.59 + full.b * 0.11
	var body := Color.from_hsv(h, 0.95, clampf(1.25 - lum * 0.55, 0.72, 0.95))
	var rim := Color.from_hsv(color.h, 0.3, 1.0)
	var fm := ShaderMaterial.new()
	fm.shader = _burst_shader
	fm.set_shader_parameter("body_col", body)
	fm.set_shader_parameter("rim_col", rim)
	fm.set_shader_parameter("seed", randf() * TAU)
	flash.material_override = fm
	root.add_child(flash)
	var tw := root.create_tween()
	tw.tween_method(func(v: float): fm.set_shader_parameter("age", v), 0.0, 1.0, 0.42)
	# flat five-point stars in the body colour, pale centre and thin deep outline
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 75.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0, -12, 0)
	pm.scale_min = 0.65
	pm.scale_max = 1.0
	pm.angle_min = -40.0
	pm.angle_max = 40.0
	pm.angular_velocity_min = -360.0
	pm.angular_velocity_max = 360.0
	pm.damping_min = 1.5
	pm.damping_max = 3.0
	pm.color = body
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(0.7, 0.85))
	sc.add_point(Vector2(1, 0))
	var ct := CurveTexture.new()
	ct.curve = sc
	pm.scale_curve = ct
	var g := GPUParticles3D.new()
	g.amount = 10
	g.lifetime = 0.6
	g.one_shot = true
	g.explosiveness = 1.0
	g.process_material = pm
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(0.38, 0.38)
	q.material = Kart.fx_mat("star", Color.WHITE, Color(1.0, 1.0, 0.9), 1.0, 1.0, false, Color(0.62, 0.42, 0.34))
	g.draw_pass_1 = q
	root.add_child(g)
	g.emitting = true
	parent.get_tree().create_timer(1.0).timeout.connect(root.queue_free)
	return root


func step(dt: float) -> void:
	life -= dt
	if life <= 0.0:
		dead = true
		return
	_age += dt
	if kind == "goo":
		# lands tall and narrow, splats out wide, then jiggles to rest
		if _age < 2.0:
			var steps := clampi(int(ceil(dt * 120.0)), 1, 10)
			for i in steps:
				_gsv += ((1.0 - _gs) * 170.0 - _gsv * 7.0) * (dt / steps)
				_gs += _gsv * (dt / steps)
			var w := clampf(_gs, 0.15, 1.5)
			scale = Vector3(w, clampf(1.0 / (w * w), 0.55, 1.6), w)
		elif scale != Vector3.ONE:
			scale = Vector3.ONE
		return
	if _body:
		_body.rotation.z = sin(_age * 5.) * .42
		_body.position = Vector3(sin(_age * 23.0) * 0.03, cos(_age * 19.0) * 0.03, 0.0)
	var q := track.query(position, track_idx)
	track_idx = q["i"]
	var aim: Vector3
	if target != null and is_instance_valid(target) and not target.finished:
		var gap: float = target.race_dist - _race_dist_estimate(q)
		# home in only while the target is still ahead (or just beside) the rocket;
		# once it has overshot, keep flying forward instead of U-turning back at the camera
		if gap < -3.0:
			aim = track.point_at(track_idx + 14, clampf(target.lat, -6.0, 6.0)) + (q["up"] as Vector3) * 0.7
		elif position.distance_to(target.position) < 22.0 or gap < 18.0:
			aim = target.position + target.ground_up * 0.6
		else:
			aim = track.point_at(track_idx + 14, clampf(target.lat, -6.0, 6.0)) + (q["up"] as Vector3) * 0.7
	else:
		aim = track.point_at(track_idx + 14, 0.0) + (q["up"] as Vector3) * 0.7
	var dir := (aim - position).normalized()
	heading = heading.slerp(dir, 1.0 - exp(-7.0 * dt)).normalized()
	position += heading * ROCKET_SPEED * dt
	# hug the road surface
	var q2 := track.query(position, track_idx)
	var c: Vector3 = q2["c"]
	var up: Vector3 = q2["up"]
	var h := (position - c).dot(up)
	position += up * (0.7 - h) * minf(1.0, 10.0 * dt)
	var wall := float(q2["hw"]) + TrackData.SHOULDER - 0.6
	var l2: float = q2["lat"]
	if absf(l2) > wall:
		position -= (q2["right"] as Vector3) * (l2 - signf(l2) * wall)
	transform.basis = Basis.looking_at(heading, up)


func _race_dist_estimate(q: Dictionary) -> float:
	if owner_kart == null:
		return 0.0
	# approximate: same lap as the owner, adjusted by track position
	var p: float = q["progress"]
	var L := track.length
	var base := owner_kart.race_dist - owner_kart.progress
	var d := base + p
	if d < owner_kart.race_dist - L * 0.5:
		d += L
	return d
