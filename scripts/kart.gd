class_name Kart
extends Node3D
## Arcade kart: driving, drifting with tiered mini-turbos, boosts, items, laps.
## Physics is custom (not a rigid body) so it stays tight and predictable.

const GRAVITY := 32.0
const RADIUS := 0.95
const StarwayRoute = preload("res://scripts/tracks/starway/route.gd")
const SPARK_COLORS := [Color(0.3, 1.0, 0.45), Color(1.0, 0.35, 0.8), Color(1.0, 0.92, 0.55)]
const TIER_TIMES := [0.85, 1.8, 2.9]
const TIER_BOOST := [0.55, 1.0, 1.6]

signal lap_completed(kart: Kart, lap: int, lap_time: float)
signal finished_race(kart: Kart)

var track: TrackData
var race: Node
var char_index := 0
var char_data: Dictionary
var display_name := ""
var is_player := false
var stats: Dictionary
var top_base := 28.0
var rubber := 1.0
var controller: Object = null  # AIDriver or null for the player

# inputs (set each step by the player or AI)
var in_throttle := 0.0
var in_brake := 0.0
var in_steer := 0.0
var in_drift := false
var in_item := false
var _prev_drift := false
var _prev_item := false

# motion state
var vel := Vector3.ZERO
var heading := Vector3(0, 0, -1)
var ground_up := Vector3.UP
var grounded := true
var fspeed := 0.0
var track_idx := 0
var lat := 0.0
var cur_hw := 8.0
var offroad := false
## Free Drive: the kart rides the Starway hills instead of the road ribbon, the inner
## roads count as road, and buildings and trees (not barriers) stop it.
var roam := false
var frozen := true

# race state
var progress := 0.0
var lap := 0
var lap_high := 0           # highest lap reached: re-crossing the line after reversing is not a new lap
var race_dist := 0.0
var finished := false
var finish_time := 0.0
var lap_start_time := 0.0
var lap_times: Array[float] = []
var place := 1
var wrong_way := 0.0

# drifting & boosting
var drifting := false
var drift_dir := 0.0
var drift_charge := 0.0
var drift_tier := 0
var hop_pending := false
var hop_time := 0.0
var boost_time := 0.0
var boost_kind := 0
var boost_hi_time := 0.0    # time left on an item boost (jelly/mega), which outranks mini-turbos and pads
var spin_time := 0.0
var shield_time := 0.0
var squash := 0.0
var bump_cd := 0.0
var hit_guard := 0.0              # no new spin-out until this runs out
var _wall_touch := false           # touching a barrier last substep
var start_boost_ok := false

# items
var item := ""
var roulette := 0.0
var roulette_result := ""

# visuals
var model: KartModel
# Camera culling is independent of spin-out invulnerability and shield time.
var camera_distance_sq := INF
var sparks: Array[GPUParticles3D] = []
var smoke: Array[GPUParticles3D] = []
var dust: Array[GPUParticles3D] = []
var flames: Array[MeshInstance3D] = []
var flame_mat: ShaderMaterial
var boost_particles: Array[GPUParticles3D] = []
var spark_mats: Array[ParticleProcessMaterial] = []
var shield_mesh: MeshInstance3D
var engine: AudioStreamPlayer3D
var engine_2d: AudioStreamPlayer
var model_yaw := 0.0
var tilt_roll := 0.0
var tilt_pitch := 0.0
var spin_angle := 0.0

# body motion springs (visual only: none of this touches the physics)
var _vis_prev_vel := Vector3.ZERO
var _acc_local := Vector2.ZERO      # smoothed (lateral, longitudinal) acceleration in kart space
var _yaw_v := 0.0
var _roll_v := 0.0
var _pitch_v := 0.0
var _susp_y := 0.0
var _susp_v := 0.0
var _sq := 0.0                      # + squash / - stretch
var _sq_v := 0.0
var _road_dist := 0.0
var _land_kick := 0.0               # landing speed, set by the physics step
var _hop_kick := false              # drift hop take-off, set by the physics step
var _bump_kick := 0.0               # signed side impact from walls
var _spin_total := 0.0
var _spin_dur := 1.0
var _spin_t := 0.0
var _spin_dir := 1.0
var _air_t := 0.0

# extra effects (most are created on first use so idle karts cost nothing)
var _road_smoke_col := Color(0.94, 0.94, 0.96)
var _dirt_col := Color(0.55, 0.75, 0.3)
var _haze_col := Color(0.84, 0.8, 0.62)
var _skid_last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _skid_on: Array[bool] = [false, false]
var _spark_glows: Array[MeshInstance3D] = []
var _glow_mat: ShaderMaterial
var _tier_pop := 0.0
var _flame_pop := 0.0
var _was_boosting := false
var _speed_shell: MeshInstance3D
var _shell_mat: ShaderMaterial
var _shell_a := 0.0
var _land_puff: GPUParticles3D
var _dizzy: Node3D
var _dizzy_t := 0.0
var _spin_base := 0.0
var _flame_dirs: Array[Vector3] = []
var _flame_cores: Array[MeshInstance3D] = []
var _flame_bases: Array[Basis] = []
var _driver_state: DriverState      # latest read-only snapshot (see get_driver_state)

# --- Horizons crossings: jumps, cannons, glides (flown along the guide) and water
const Sections = preload("res://scripts/tracks/horizons/sections.gd")
## Sideways speed the kart can steer in the air, per kind of crossing (m/s).
const AIR_LAT := {"jump": 6.5, "cannon": 7.5, "glide": 12.0}
## Flight speed floor as a share of the kart's own top speed: no kart is stranded by a slow
## approach, and a cannon always fires hard.
const AIR_MIN := {"jump": 0.91, "cannon": 1.86, "glide": 0.91}
## Flight speed ceiling, same share: a kart that reaches the lip on an item boost or a
## mini-turbo flies no faster than 1.15x its top speed (a cannon always fires at exactly
## its floor), so every kart, player or bot, gets the same crossing.
const AIR_MAX := {"jump": 1.15, "cannon": 1.86, "glide": 1.15}
## Touch-down speed ceiling, as a share of top speed. Above top speed the kart only
## sheds 4 m/s each second, so an uncapped landing (a dived glide entered on a boost
## reached 1.86x) rolled on for seconds: the "huge launch". Rings still pay out as a
## boost of RING_BOOST seconds each, the same for everyone.
const LAND_MAX := 1.25
const RING_REACH := 3.9            # metres from a ring's centre that still count
const RING_SPEED := 1.6            # m/s added in the air per ring
const RING_BOOST := 0.24           # seconds of boost on landing per ring
const GLIDE_DIVE := 4.0            # metres a full dive drops below the glide path
const GLIDE_DIVE_SPEED := 0.17     # extra speed at a full dive
var spans: RefCounted = null       # the course's crossing lookup; null on the classic four
var fly: Array = []                # the crossing being flown ([kind, start, length, height]); [] on the road
var fly_d := 0.0                   # metres along the guide
var fly_t := 0.0                   # 0 take-off .. 1 touch-down
var fly_lat := 0.0
var fly_lat_v := 0.0
var fly_speed := 0.0
var fly_dive := 0.0                # glides: 0 holding height .. 1 full dive (brake)
var fly_rings := 0
var _fly_ring_boost := 0.0
var _fly_vy := 0.0
var _land_span := -1               # start of the crossing landed last ...
var _land_guard := 0.0             # ... and how long it is barred from launching again
var immersion := 0.0               # 0 dry .. 1 the kart is under water
var _wet := false
var gear: KartGear


func setup(td: TrackData, cdata: Dictionary, idx: int, player: bool, top: float) -> void:
	track = td
	char_data = cdata
	char_index = idx
	display_name = cdata["name"]
	is_player = player
	stats = Game.kart_stats(cdata)
	top_base = top
	model = KartModel.new()
	add_child(model)
	model.build(cdata)
	_build_effects()
	_build_audio()


func place_at(i: int, lat_off: float) -> void:
	var p := track.point_at(i, lat_off)
	position = p
	heading = track.fwd[track.widx(i)]
	ground_up = track.up[track.widx(i)]
	track_idx = track.widx(i)
	var q := track.query(position, track_idx)
	progress = q["progress"]
	lap = 0
	lap_high = 0
	race_dist = progress - track.length
	_apply_surface()
	_update_transform(0.0)


# ------------------------------------------------------------------ effects

static var _spark_tex: Texture2D
static var _smoke_tex: Texture2D
static var _blob_tex: Texture2D
static var _star_tex: Texture2D
static var _glow_shared: ShaderMaterial
static var _shell_shared: ShaderMaterial
static var _skid_node: MultiMeshInstance3D
static var _skid_mat: ShaderMaterial
static var _skid_next := 0
const SKID_MAX := 900
const DIZZY_N := 4
const SKID_LIFE := 6.0


## Effect sprites are flat, clean silhouettes (bold shapes read against grainy road).
## kind: "spark" four-point twinkle, "star" five-point star, "blob" crisp disc,
## "puff" round smoke body with a slightly darker underside.
static func _shape_tex(kind: String) -> ImageTexture:
	const N := 64
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var star_pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + PI * k / 5.0
		var r := 0.92 if k % 2 == 0 else 0.4
		star_pts.append(Vector2(cos(a), sin(a)) * r)
	for y in N:
		for x in N:
			var cov := 0.0
			var shade := 1.0
			# 3x3 supersampling keeps the edges crisp but not jagged
			for sy in 3:
				for sx in 3:
					var p := Vector2((x + (sx + 0.5) / 3.0) / N * 2.0 - 1.0, (y + (sy + 0.5) / 3.0) / N * 2.0 - 1.0)
					var inside := 0.0
					match kind:
						"spark":
							var q := Vector2(absf(p.x), absf(p.y)) / 0.95
							inside = 1.0 if sqrt(q.x) + sqrt(q.y) <= 1.0 or p.length() < 0.2 else 0.0
						"star":
							inside = 1.0 if Geometry2D.is_point_in_polygon(p, star_pts) else 0.0
						"blob":
							inside = clampf((0.9 - p.length()) / 0.12, 0.0, 1.0)
						_:
							inside = clampf((0.92 - p.length()) / 0.3, 0.0, 1.0)
					cov += inside / 9.0
			var c := Vector2((x + 0.5) / N * 2.0 - 1.0, (y + 0.5) / N * 2.0 - 1.0)
			if kind == "puff":
				shade = 1.0 - 0.22 * clampf((c.y + 0.1) * 1.4, 0.0, 1.0)
			elif kind == "spark" or kind == "star":
				# white-hot centre fading slightly toward the tips so the tint shows
				shade = lerpf(1.0, 0.72, clampf(c.length() / 0.9, 0.0, 1.0))
			img.set_pixel(x, y, Color(shade, shade, shade, cov))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _ensure_textures() -> void:
	if _spark_tex != null:
		return
	_spark_tex = _shape_tex("spark")
	_smoke_tex = _shape_tex("puff")
	_blob_tex = _shape_tex("blob")
	_star_tex = _shape_tex("star")


## Signed distance (positive inside) from p to a closed polygon.
static func _poly_sd(p: Vector2, poly: PackedVector2Array) -> float:
	var d := 1e9
	for k in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % poly.size()])
		d = minf(d, p.distance_to(q))
	return d if Geometry2D.is_point_in_polygon(p, poly) else -d


static func _star_poly(outer: float, inner: float, off := Vector2.ZERO) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + PI * k / 5.0
		pts.append(off + Vector2(cos(a), sin(a)) * (outer if k % 2 == 0 else inner))
	return pts


## Flame tongue: round head at the top (texture y = -1), tapering, slightly
## S-curved tail to a point at the bottom. Approximate distance, fine for erosion.
static func _tongue_sd(p: Vector2, s: float, y0: float) -> float:
	var r := 0.42 * s
	var hy := y0 + r
	var tip := 0.96
	var x := p.x - 0.1 * s * sin((p.y - hy) * 2.6) * clampf((p.y - hy) / 0.4, 0.0, 1.0)
	if p.y <= hy:
		return r - Vector2(x, p.y - hy).length()
	var f := clampf((p.y - hy) / (tip - hy), 0.0, 1.0)
	var w := r * pow(1.0 - f, 1.15)
	return minf(w - absf(x), (tip - p.y) * 0.6)


## Distance-field effect shapes for fx_sprite.gdshader: A = outer silhouette,
## R = inner core. 0.5 is the edge in both channels.
static func _sdf_tex(kind: String) -> ImageTexture:
	const N := 64
	const K := 2.6
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	match kind:
		"star":
			outer = _star_poly(0.9, 0.44, Vector2(0, 0.05))
			inner = _star_poly(0.36, 0.17, Vector2(-0.06, -0.02))
		"kite":
			outer = PackedVector2Array([Vector2(0, -0.96), Vector2(0.3, -0.1), Vector2(0, 0.96), Vector2(-0.3, -0.1)])
			inner = PackedVector2Array([Vector2(0, -0.6), Vector2(0.12, -0.12), Vector2(0, 0.45), Vector2(-0.12, -0.12)])
	for y in N:
		for x in N:
			var p := Vector2((x + 0.5) / N * 2.0 - 1.0, (y + 0.5) / N * 2.0 - 1.0)
			var d_out := 0.0
			var d_in := 0.0
			match kind:
				"star", "kite":
					d_out = _poly_sd(p, outer)
					d_in = _poly_sd(p, inner)
				"tongue":
					d_out = _tongue_sd(p, 1.0, -0.92)
					d_in = minf(d_out - 0.13, (0.15 - p.y) * 0.5)
				_:  # disc with a smaller round core
					d_out = 0.9 - p.length()
					d_in = 0.6 - p.length()
			img.set_pixel(x, y, Color(clampf(0.5 + d_in * K, 0.0, 1.0), 0.0, 0.0, clampf(0.5 + d_out * K, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static var _fx_tex := {}
static var _fx_mats := {}


## Shared flat-sprite material (one per look, cached for the whole game).
static func fx_mat(kind: String, tint := Color.WHITE, core := Color(1, 1, 0.92), core_amt := 1.0, line_amt := 0.0, align := false, line_mul := Color(0.55, 0.32, 0.22), age_erode := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%s|%.2f|%.2f|%s|%s|%.2f" % [kind, tint.to_html(), core.to_html(), core_amt, line_amt, align, line_mul.to_html(), age_erode]
	if _fx_mats.has(key):
		return _fx_mats[key]
	if not _fx_tex.has(kind):
		_fx_tex[kind] = _sdf_tex(kind)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fx_sprite.gdshader")
	m.set_shader_parameter("shape", _fx_tex[kind])
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("core_col", core)
	m.set_shader_parameter("core_amt", core_amt)
	m.set_shader_parameter("line_amt", line_amt)
	m.set_shader_parameter("line_mul", line_mul)
	m.set_shader_parameter("align", align)
	m.set_shader_parameter("age_erode", age_erode)
	# above smoke, dust and the flame cone, so the bold shapes are never muddied
	m.render_priority = 2
	_fx_mats[key] = m
	return m


static func _ramp(cols: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cs := PackedColorArray()
	for k in cols.size():
		offs.append(float(k) / (cols.size() - 1))
		cs.append(cols[k])
	g.offsets = offs
	g.colors = cs
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _particle_draw_mat(tex: Texture2D, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_receive_shadows = true
	return m


func _make_particles(parent: Node3D, amount: int, lifetime: float, pm: ParticleProcessMaterial, size: float, tex: Texture2D, additive: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.process_material = pm
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _particle_draw_mat(tex, additive)
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 20, 40))
	parent.add_child(p)
	return p


## Basis of `n` expressed in `ancestor`'s space (rotation and scale of the chain between).
static func _basis_in(n: Node3D, ancestor: Node) -> Basis:
	var b := Basis.IDENTITY
	var cur: Node = n
	while cur != null and cur != ancestor and cur is Node3D:
		b = (cur as Node3D).transform.basis * b
		cur = cur.get_parent()
	return b


func _build_effects() -> void:
	_ensure_textures()
	for wp in model.rear_wheel_points:
		# drift sparks: small crisp kite-shaped chips, white-hot centre and a
		# tier-coloured body, flung at random angles; they stay low behind the wheel
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0.22, 1)
		pm.spread = 22.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 4.5
		pm.gravity = Vector3(0, -20, 0)
		pm.scale_min = 0.4
		pm.scale_max = 0.75
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		# carry most of the kart's speed so effects stay close behind it instead of
		# streaming back past the camera and filling the view
		pm.inherit_velocity_ratio = 0.9
		pm.color = SPARK_COLORS[0] * 2.5
		var sc := Curve.new()
		sc.add_point(Vector2(0, 1))
		sc.add_point(Vector2(0.6, 0.75))
		sc.add_point(Vector2(1, 0))
		var sct := CurveTexture.new()
		sct.curve = sc
		pm.scale_curve = sct
		var sp := GPUParticles3D.new()
		sp.amount = 28
		sp.lifetime = 0.25
		sp.process_material = pm
		sp.local_coords = false
		sp.emitting = false
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var kq := QuadMesh.new()
		kq.size = Vector2(0.55, 0.62)
		# particle colour is the tier colour x2.5 (set by the drift code); 0.4 brings it back
		kq.material = fx_mat("kite", Color(0.4, 0.4, 0.4), Color(1.0, 1.0, 0.95), 1.0, 0.0, false)
		sp.draw_pass_1 = kq
		sp.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 20, 40))
		wp.add_child(sp)
		sparks.append(sp)
		spark_mats.append(pm)
		# tyre smoke: soft round puffs that hug the road behind the kart
		var sm := ParticleProcessMaterial.new()
		sm.direction = Vector3(0, 0.35, 1)
		sm.spread = 30.0
		sm.initial_velocity_min = 0.6
		sm.initial_velocity_max = 1.8
		sm.gravity = Vector3(0, 0.3, 0)
		sm.damping_min = 1.0
		sm.damping_max = 2.0
		sm.inherit_velocity_ratio = 0.9
		sm.scale_min = 0.7
		sm.scale_max = 1.3
		sm.angle_min = -180.0
		sm.angle_max = 180.0
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.45))
		grow.add_point(Vector2(1, 1.3))
		var gt := CurveTexture.new()
		gt.curve = grow
		sm.scale_curve = gt
		sm.color_ramp = _ramp([Color(0.95, 0.96, 1.0, 0.17), Color(0.92, 0.93, 0.98, 0.08), Color(1, 1, 1, 0.0)])
		smoke.append(_make_particles(wp, 22, 0.55, sm, 0.62, _smoke_tex, false))
		# grass / dirt kick-up: low clods that fall back quickly
		var dm := sm.duplicate() as ParticleProcessMaterial
		dm.color = Color(0.55, 0.75, 0.3)
		dm.direction = Vector3(0, 0.5, 1)
		dm.initial_velocity_max = 3.0
		dm.gravity = Vector3(0, -9, 0)
		dm.color_ramp = _ramp([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
		dust.append(_make_particles(wp, 24, 0.6, dm, 0.6, _smoke_tex, false))
	# boost flames on the exhausts: a white-violet core right at the pipe mouth,
	# a cone that widens through hot pink and orange, and loose yellow-orange
	# tongues trailing behind. Shape and colour both say where the energy starts.
	flame_mat = ShaderMaterial.new()
	flame_mat.shader = load("res://shaders/flame.gdshader")
	var core_mat := fx_mat("disc", Color(0.6, 0.42, 1.0), Color(1.0, 0.97, 1.0), 1.0)
	var tongue_mat := fx_mat("tongue", Color.WHITE, Color(1.0, 0.93, 0.55), 1.0, 0.0, true)
	for ep in model.exhaust_points:
		var cone := MeshInstance3D.new()
		# narrow at the exhaust (bottom, -Y) and wider at the trailing end (+Y)
		cone.mesh = U.cyl(0.17, 0.07, 1.0, 14)
		(cone.mesh as CylinderMesh).cap_top = false
		(cone.mesh as CylinderMesh).cap_bottom = false
		cone.material_override = flame_mat
		# Point the flame straight back along the kart (a little up), whatever way
		# the marker is turned or scaled, so it never climbs into the view ahead.
		# `to_kart` undoes the marker's own rotation/scale relative to the model.
		var to_kart := _basis_in(ep, model).inverse()
		var back := Vector3(0, 0.1, 1).normalized()
		var side := Vector3.RIGHT
		cone.basis = to_kart * Basis(side, back, side.cross(back))
		cone.position = cone.basis.y * 0.5
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.visible = false
		ep.add_child(cone)
		flames.append(cone)
		_flame_dirs.append(cone.basis.y)
		_flame_bases.append(cone.basis)
		# the hot core: a flat white disc ringed in violet, sitting in the pipe mouth
		var core := MeshInstance3D.new()
		var cq := QuadMesh.new()
		cq.size = Vector2(1, 1)
		core.mesh = cq
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.position = cone.basis.y * 0.04
		core.set_meta("k", 1.0 / maxf(_basis_in(ep, model).get_scale().x, 0.01))
		core.visible = false
		cone.add_sibling(core)
		_flame_cores.append(core)
		# trailing tongues: teardrops that stream straight back from the pipe
		# (kart-local so they stay attached and always point the same way)
		var bm := ParticleProcessMaterial.new()
		bm.direction = Vector3(0, 0.04, 1)
		bm.spread = 11.0
		bm.initial_velocity_min = 3.2
		bm.initial_velocity_max = 5.6
		bm.gravity = Vector3.ZERO
		bm.particle_flag_align_y = true
		bm.scale_min = 0.75
		bm.scale_max = 1.15
		var sc2 := Curve.new()
		sc2.add_point(Vector2(0, 0.5))
		sc2.add_point(Vector2(0.3, 1.0))
		sc2.add_point(Vector2(1, 0.7))
		var st2 := CurveTexture.new()
		st2.curve = sc2
		bm.scale_curve = st2
		# alpha drives erosion in fx_sprite: tongues thin out and break up, edges stay hard
		bm.color_ramp = _ramp([Color(1.0, 0.24, 0.6, 1.0), Color(1.0, 0.42, 0.1, 1.0), Color(1.0, 0.62, 0.1, 0.75), Color(1.0, 0.72, 0.16, 0.0)])
		var bp := GPUParticles3D.new()
		bp.amount = 10
		bp.lifetime = 0.24
		bp.process_material = bm
		bp.local_coords = true
		bp.emitting = false
		bp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tq := QuadMesh.new()
		tq.size = Vector2(0.24, 0.5)
		tq.material = tongue_mat
		bp.draw_pass_1 = tq
		bp.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
		# emit straight back in kart space whatever way the pipe points
		bp.basis = to_kart
		ep.add_child(bp)
		boost_particles.append(bp)
	# drift flare at each rear wheel: small, low and behind, tinted by spark tier
	if _glow_shared == null:
		_glow_shared = ShaderMaterial.new()
		_glow_shared.shader = load("res://shaders/spark_glow.gdshader")
	for wp in model.rear_wheel_points:
		var gl := MeshInstance3D.new()
		var gq := QuadMesh.new()
		gq.size = Vector2(1, 1)
		gl.mesh = gq
		gl.material_override = _glow_shared
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gl.position = Vector3(0, 0.12, 0.18)
		gl.visible = false
		wp.add_child(gl)
		_spark_glows.append(gl)
	# bubble shield
	shield_mesh = MeshInstance3D.new()
	shield_mesh.mesh = U.sphere(1.7, 48, 24)
	var shm := ShaderMaterial.new()
	shm.shader = load("res://shaders/shield.gdshader")
	shield_mesh.material_override = shm
	shield_mesh.position = Vector3(0, 0.8, 0)
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.visible = false
	add_child(shield_mesh)


func _build_audio() -> void:
	# Layered engine, tyre squeal, wind and gravel (see EngineAudio). The old single
	# engine players stay null, so the per-frame pitch code below has nothing to do.
	var ea := EngineAudio.new()
	add_child(ea)
	ea.setup(self, is_player)


func start_engine() -> void:
	var ea := get_node_or_null("EngineAudio") as EngineAudio
	if ea:
		ea.start()


func stop_engine() -> void:
	var ea := get_node_or_null("EngineAudio") as EngineAudio
	if ea:
		ea.stop()


# ------------------------------------------------------------------ physics

func top_speed() -> float:
	var t = top_base * stats["top"] * rubber
	if offroad and boost_time <= 0.0:
		t *= 0.82 if roam else 0.55
	if boost_time > 0.0:
		t *= 1.32 if boost_kind == 0 else 1.42
	if immersion > 0.0:
		t *= lerpf(1.0, 0.912, immersion)
	return t


func step(dt: float, race_time: float) -> void:
	bump_cd = maxf(bump_cd - dt, 0.0)
	hit_guard = maxf(hit_guard - dt, 0.0)
	shield_time = maxf(shield_time - dt, 0.0)
	if roulette > 0.0:
		roulette -= dt
		if roulette <= 0.0:
			item = roulette_result
			if is_player:
				Game.play_sfx("item_get", -2.0)

	var throttle := in_throttle
	var brake := in_brake
	var steer := in_steer
	if spin_time > 0.0:
		spin_time -= dt
		throttle = 0.0
		brake = 0.0
		steer = 0.0
		_cancel_drift(false)
	if frozen:
		throttle = 0.0
		brake = 0.0
		steer = 0.0

	# Free Drive rides the hills, not the road ribbon: the road's jumps, cannons and
	# glides would snap a roaming kart onto their guide (or back to their lip every
	# step, which froze it in place), so crossings are for racing only
	if spans != null and not roam:
		_land_guard = maxf(_land_guard - dt, 0.0)
		if not fly.is_empty() or _crossing_check():
			_fly_step(dt, steer, brake)
			_air_items_and_timers(dt)
			_update_progress(race_time, dt)
			return

	var q := track.query(position, track_idx)
	track_idx = q["i"]
	lat = q["lat"]
	cur_hw = q["hw"]
	var up: Vector3 = q["up"]
	var c: Vector3 = q["c"]
	offroad = absf(lat) > cur_hw + TrackData.CURB
	if roam:
		var p2 := Vector2(position.x, position.z)
		c = Vector3(position.x, StarwayRoute.ground(p2), position.z)
		up = StarwayRoute.normal(p2)
		offroad = offroad and not _on_spoke(p2)
	ground_up = ground_up.slerp(up, 1.0 - exp(-12.0 * dt)).normalized()

	# --- ground contact
	var h := (position - c).dot(up)
	var vn := vel.dot(up)
	var was_grounded := grounded
	if h <= 0.02 or (grounded and h < 0.5 and vn < 1.2):
		grounded = true
		position -= up * h
		if not was_grounded and vn < -5.0:
			squash = clampf(-vn * 0.025, 0.0, 0.35)
			if is_player: Game.play_sfx("bump", -7.0, 0.7)
		if not was_grounded and vn < -1.5:
			_land_kick = maxf(_land_kick, -vn)
		vel -= up * vn
	else:
		grounded = false
		if immersion > 0.0:
			# water holds the kart up: drift hops hang longer under the surface
			vel += Vector3.DOWN * GRAVITY * lerpf(1.0, 0.62, immersion) * dt
		else:
			vel += Vector3.DOWN * GRAVITY * dt
	if spans != null:
		_update_water(h)

	var fwd := (heading - up * heading.dot(up)).normalized()
	var right := fwd.cross(up).normalized()
	heading = fwd
	fspeed = vel.dot(fwd)
	var lspeed := vel.dot(right)
	var vup := vel.dot(up)

	# --- drift input
	var drift_pressed := in_drift and not _prev_drift
	_prev_drift = in_drift
	if drift_pressed and grounded and not frozen and spin_time <= 0.0 and fspeed > 6.0:
		vup = 4.2
		grounded = false
		hop_pending = true
		hop_time = 0.0
		_hop_kick = true
		if is_player: Game.play_sfx("hop", -9.0)
		if absf(steer) > 0.2:
			drift_dir = signf(steer)
	if hop_pending:
		hop_time += dt
		if absf(steer) > 0.2 and drift_dir == 0.0:
			drift_dir = signf(steer)
		if grounded and hop_time > 0.05:
			hop_pending = false
			if in_drift and drift_dir != 0.0 and fspeed > 8.0:
				drifting = true
				drift_charge = 0.0
				drift_tier = 0
			else:
				drift_dir = 0.0
	if drifting and (not in_drift or fspeed < 7.0):
		_cancel_drift(in_drift == false and fspeed >= 7.0)

	var top := top_speed()
	var accel: float = 15.0 * stats["accel"]
	if grounded:
		if throttle > 0.01:
			if fspeed < top:
				var k := clampf(fspeed / maxf(top, 1.0), 0.0, 1.0)
				fspeed += accel * throttle * (1.15 - 0.75 * k * k) * dt
				fspeed = minf(fspeed, top)
			else:
				fspeed = move_toward(fspeed, top, (9.0 if offroad else 5.0) * dt)
		if brake > 0.01:
			if fspeed > 0.5:
				fspeed -= 30.0 * brake * dt
			else:
				fspeed = maxf(fspeed - 14.0 * brake * dt, -9.0)
		if throttle <= 0.01 and brake <= 0.01:
			fspeed = move_toward(fspeed, 0.0, 5.0 * dt)
		if fspeed > top:
			fspeed = move_toward(fspeed, top, (12.0 if offroad else 4.0) * dt)
		if boost_time > 0.0:
			fspeed = move_toward(fspeed, top, 55.0 * dt)
		var grip := 2.6 if drifting else 11.0
		if immersion > 0.0:
			grip *= lerpf(1.0, 0.73, immersion)
		if spin_time > 0.0:
			grip = 1.5
			fspeed = move_toward(fspeed, 0.0, 14.0 * dt)
		lspeed *= exp(-grip * dt)
	vel = fwd * fspeed + right * lspeed + up * vup

	# --- steering
	var turn := 0.0
	var spf := clampf(absf(fspeed) / 7.0, 0.0, 1.0)
	if throttle > 0.1 and absf(fspeed) < 7.0:
		spf = maxf(spf, 0.45)
	if drifting:
		var tight := steer * drift_dir
		# steering out opens the drift up past a straight line, so a drift
		# can follow gentle sweepers as well as hairpins
		turn = -drift_dir * (1.25 + (0.75 if tight >= 0.0 else 1.4) * tight)
		# the drift only charges with the wheels on the ground, and slower on grass
		var charge_k := (0.5 if offroad else 1.0) if grounded else 0.0
		drift_charge += dt * charge_k * (0.75 + 0.45 * maxf(tight, 0.0) + 0.25)
		var new_tier := 0
		for t in TIER_TIMES.size():
			if drift_charge >= TIER_TIMES[t]:
				new_tier = t + 1
		if new_tier != drift_tier:
			drift_tier = new_tier
			_tier_pop = 1.0
			for pm in spark_mats:
				pm.color = SPARK_COLORS[drift_tier - 1] * 2.5
			if is_player:
				Game.play_sfx("spark", -4.0, 0.9 + drift_tier * 0.15)
	else:
		var hs := clampf(absf(fspeed) / maxf(top_base, 1.0), 0.0, 1.0)
		turn = -steer * 2.0 * spf * (1.0 - 0.32 * hs)
		if fspeed < -0.5:
			turn = -turn
	if not grounded:
		turn *= 0.7
	if spin_time > 0.0:
		turn = 0.0
	heading = heading.rotated(up, turn * dt).normalized()

	# --- items
	var item_pressed := in_item and not _prev_item
	_prev_item = in_item
	if item_pressed and item != "" and not frozen and spin_time <= 0.0:
		_use_item()

	# --- integrate
	position += vel * dt
	boost_time = maxf(boost_time - dt, 0.0)
	boost_hi_time = maxf(boost_hi_time - dt, 0.0)
	boost_kind = 1 if boost_hi_time > 0.0 else 0

	if roam:
		_roam_bounds(dt)
		_update_progress(race_time, dt)
		return

	# --- barriers
	q = track.query(position, track_idx)
	var wall := float(q["hw"]) + TrackData.SHOULDER - RADIUS * 0.75
	var l2: float = q["lat"]
	var touching := absf(l2) > wall
	if touching:
		var s := signf(l2)
		var r2: Vector3 = q["right"]
		position -= r2 * (l2 - s * wall)
		var vr := vel.dot(r2)
		var hn := heading.dot(r2) * s          # how much the nose points into the wall
		if vr * s > 0.0:
			vel -= r2 * vr * 1.35
			var impact := absf(vr)
			if not _wall_touch:
				# a fresh hit costs speed once, by how hard it was
				fspeed *= clampf(1.0 - impact * 0.03, 0.55, 1.0)
			else:
				# scraping along costs a little, more the more you push into it
				fspeed = move_toward(fspeed, 0.0, 10.0 * maxf(hn, 0.0) * dt)
			vel = vel - heading * vel.dot(heading) + heading * fspeed
			if impact > 2.5:
				_bump_kick += -s * minf(impact, 14.0)
			if impact > 4.0 and bump_cd <= 0.0:
				bump_cd = 0.35
				squash = 0.15
				if is_player:
					Game.play_sfx("bump", -3.0, randf_range(0.9, 1.1))
					if race:
						race.shake(0.25)
			if drifting and impact > 6.0:
				_cancel_drift(false)
		# the wall turns the nose along it, so the kart glances off instead of
		# grinding; head-on it turns the way the road goes
		if hn > 0.02:
			var along := heading - r2 * heading.dot(r2)
			along -= ground_up * along.dot(ground_up)
			if along.length() < 0.3:
				var tf: Vector3 = q["fwd"]
				along = tf if heading.dot(tf) >= 0.0 else -tf
			heading = heading.slerp(along.normalized(), 1.0 - exp(-7.0 * dt)).normalized()
	_wall_touch = touching

	_update_progress(race_time, dt)


# ------------------------------------------------------------------ Free Drive

func _on_spoke(p: Vector2) -> bool:
	for arm in StarwayRoute.SPOKES:
		if Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, StarwayRoute.point(arm)).distance_to(p) < 6.2:
			return true
	return false


var _roam_prev := Vector2.ZERO

## Obstacles and the edge of the world push the kart out and take speed like a wall.
func _roam_bounds(dt: float) -> void:
	var p := Vector2(position.x, position.z)
	var touching := false
	if race and race.has_method("roam_near"):
		for o in race.roam_near(p):
			var rel := p - Vector2(o.x, o.y)
			var r: float = o.z + RADIUS
			var d := rel.length()
			if d < r and d > 0.001:
				p += rel / d * (r - d)
				_glance(Vector3(rel.x / d, 0.0, rel.y / d), dt)
				touching = true
	if p.length() > StarwayRoute.RADIUS:
		var n2 := -p.normalized()
		p = -n2 * StarwayRoute.RADIUS
		_glance(Vector3(n2.x, 0.0, n2.y), dt)
		touching = true
	position.x = p.x
	position.z = p.y
	# pressed into a pocket between obstacles the kart barely moves, so its speed
	# follows the distance it really covers; sliding along one obstacle keeps it
	var moved := p.distance_to(_roam_prev) / maxf(dt, 0.0001)
	if touching and _wall_touch and absf(fspeed) > moved + 1.0:
		var f2 := move_toward(fspeed, signf(fspeed) * moved, 30.0 * dt)
		vel += heading * (f2 - fspeed)
		fspeed = f2
	_roam_prev = p
	_wall_touch = touching


## n: the horizontal normal pointing back out at the kart.
func _glance(n: Vector3, dt: float) -> void:
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= n * vn * 1.35
		var impact := -vn
		if not _wall_touch:
			fspeed *= clampf(1.0 - impact * 0.03, 0.55, 1.0)
		vel = vel - heading * vel.dot(heading) + heading * fspeed
		if impact > 4.0 and bump_cd <= 0.0:
			bump_cd = 0.35
			squash = 0.15
			if is_player:
				Game.play_sfx("bump", -3.0, randf_range(0.9, 1.1))
				if race:
					race.shake(0.25)
		if drifting and impact > 6.0:
			_cancel_drift(false)
	var hn := -heading.dot(n)
	if hn > 0.02:
		var along := heading - n * heading.dot(n)
		along -= ground_up * along.dot(ground_up)
		if along.length() > 0.2:
			heading = heading.slerp(along.normalized(), 1.0 - exp(-7.0 * dt)).normalized()


# ------------------------------------------------------------------ crossings

## On a crossing's sample range: launch from the take-off side, or (pushed back over the
## far lip, reversing in, or creeping in after a hit) put the kart back on solid road.
## Returns true when the kart has just launched.
func _crossing_check() -> bool:
	var s: Array = spans.launch_at(track.find_index(position, track_idx))
	if s.is_empty():
		return false
	var start: int = s[1]
	var length: int = s[2]
	var q := track.query(position, track_idx)
	var along := float(q["progress"]) - start
	var guarded := _land_span == start and _land_guard > 0.0
	if not guarded and fspeed > 0.5 and along < length * 0.5:
		_launch(s, q)
		return true
	# the far half (or a crossing just landed): out onto the landing; the near half
	# while rolling backwards: back onto the take-off
	var to := start + length if (along >= length * 0.5 or guarded) else start - 2
	var hw := track.hw[track.widx(to)]
	position = track.point_at(to, clampf(float(q["lat"]), -hw + 0.8, hw - 0.8))
	track_idx = track.widx(to)
	if to < start and fspeed < 0.0:
		vel -= heading * fspeed
		fspeed = 0.0
	return false


func _launch(s: Array, q: Dictionary) -> void:
	var kind: String = s[0]
	fly = s
	fly_d = float(q["progress"])
	fly_t = 0.0
	var hw: float = q["hw"]
	fly_lat = clampf(float(q["lat"]), -hw + 0.8, hw - 0.8)
	fly_lat_v = clampf(vel.dot(q["right"]), -AIR_LAT[kind], AIR_LAT[kind])
	var own_top: float = top_base * float(stats["top"])
	fly_speed = clampf(fspeed, own_top * AIR_MIN[kind], own_top * AIR_MAX[kind])
	fly_dive = 0.0
	fly_rings = 0
	_fly_ring_boost = 0.0
	_fly_vy = 0.0
	if drifting:
		_cancel_drift(true)    # a drift held to the lip fires its mini-turbo into the jump
	hop_pending = false
	grounded = false
	_hop_kick = true
	if kind == "cannon":
		add_boost(0.7, 0)
	if is_player:
		match kind:
			"cannon":
				Game.play_sfx("rocket", 0.0, 0.8)
				Game.play_sfx("boost", -1.0, 0.75)
			"glide":
				Game.play_sfx("whoosh", -2.0, 0.85)
				Game.play_sfx("hop", -8.0, 0.8)
			_:
				Game.play_sfx("hop", -4.0, 0.75)
	if race and race.has_method("on_launch"):
		race.on_launch(self, kind)


## One step along a crossing: carried along the guide at the flight speed, steered
## sideways, lifted by the crossing's arc (a glide can dive for speed with the brake).
func _fly_step(dt: float, steer: float, brake: float) -> void:
	var s := fly
	var kind: String = s[0]
	var start := float(s[1])
	var length := float(s[2])
	var lat_max: float = AIR_LAT[kind]
	fly_lat_v = move_toward(fly_lat_v, steer * lat_max, (34.0 if kind == "glide" else 22.0) * dt)
	if kind == "glide":
		var diving := brake > 0.3 and spin_time <= 0.0
		fly_dive = move_toward(fly_dive, 1.0 if diving else 0.0, (1.8 if diving else 1.1) * dt)
	var spd := fly_speed * (1.0 + GLIDE_DIVE_SPEED * fly_dive)
	fly_d += spd * dt
	var t := clampf((fly_d - start) / length, 0.0, 1.0)
	# rings: each is checked once, as the kart passes its spot, however fast it goes
	var n := Sections.rings(s)
	for j in n:
		var f := (j + 1.0) / (n + 1.0)
		if fly_t < f and t >= f:
			_ring_check(s, j, f)
	fly_t = t
	var i0 := int(floor(fly_d / TrackData.STEP))
	var fr := fly_d / TrackData.STEP - i0
	var a := track.widx(i0)
	var b := track.widx(i0 + 1)
	var centre := track.pts[a].lerp(track.pts[b], fr)
	var r := track.right[a].lerp(track.right[b], fr).normalized()
	var f3 := track.fwd[a].lerp(track.fwd[b], fr).normalized()
	var hw := lerpf(track.hw[a], track.hw[b], fr)
	fly_lat += fly_lat_v * dt
	if absf(fly_lat) > hw - 0.8:
		fly_lat = signf(fly_lat) * (hw - 0.8)
		fly_lat_v = 0.0
	var alt := Sections.height(s, t) - fly_dive * GLIDE_DIVE * sin(PI * t)
	var p := centre + r * fly_lat + Vector3.UP * alt
	if dt > 0.0:
		vel = (p - position) / dt
		_fly_vy = vel.y
	position = p
	heading = (f3 * spd + r * fly_lat_v).normalized()
	ground_up = ground_up.slerp(track.up[a].lerp(Vector3.UP, 0.5).normalized(), 1.0 - exp(-5.0 * dt)).normalized()
	fspeed = spd
	grounded = false
	offroad = false
	lat = fly_lat
	cur_hw = hw
	track_idx = a
	immersion = 0.0
	if t >= 1.0:
		_land()


func _ring_check(s: Array, j: int, f: float) -> void:
	var target := Sections.target(s, j)
	var ring_alt := Sections.height(s, f) + 1.28
	var body_alt := Sections.height(s, f) - fly_dive * GLIDE_DIVE * sin(PI * f) + 0.6
	if Vector2(fly_lat - target, body_alt - ring_alt).length() > RING_REACH:
		return
	fly_rings += 1
	fly_speed += RING_SPEED
	_fly_ring_boost += RING_BOOST
	_flame_pop = 1.0
	if is_player:
		Game.play_sfx("item_get", -3.0, 1.05 + 0.12 * fly_rings)
	if race and race.has_method("on_ring"):
		race.on_ring(self, position + Vector3.UP * 1.3)


func _land() -> void:
	var s := fly
	var kind: String = s[0]
	var end: int = int(s[1]) + int(s[2])
	var spd := fly_speed * (1.0 + GLIDE_DIVE_SPEED * fly_dive)
	fly = []
	fly_dive = 0.0
	_land_span = int(s[1])
	_land_guard = 0.75
	var i := track.widx(end)
	var hw := track.hw[i]
	position = track.point_at(i, clampf(fly_lat, -hw + 0.8, hw - 0.8))
	track_idx = i
	ground_up = track.up[i]
	var fwd := track.fwd[i]
	var rgt := track.right[i]
	heading = (fwd * maxf(spd, 1.0) + rgt * fly_lat_v * 0.35).normalized()
	# every landing settles to the same band (a cannon's speed would otherwise put the
	# kart into the next wall); the rings and the cannon pay out as a timed boost instead
	spd = minf(spd, top_base * float(stats["top"]) * LAND_MAX)
	fspeed = spd
	vel = heading * fspeed + rgt * fly_lat_v * 0.3
	grounded = true
	_land_kick = clampf(-_fly_vy, 6.0, 15.0)
	if _fly_ring_boost > 0.0:
		add_boost(_fly_ring_boost, 0)
	elif kind == "cannon":
		add_boost(0.5, 0)
	if is_player:
		Game.play_sfx("bump", -5.0, 0.72)
	if race:
		race.stat("land_" + kind)
		if fly_rings > 0:
			race.stat("rings_%d" % fly_rings)


## Items, boosts and timers keep running in the air.
func _air_items_and_timers(dt: float) -> void:
	var item_pressed := in_item and not _prev_item
	_prev_item = in_item
	_prev_drift = in_drift
	if item_pressed and item != "" and not frozen and spin_time <= 0.0:
		_use_item()
	boost_time = maxf(boost_time - dt, 0.0)
	boost_hi_time = maxf(boost_hi_time - dt, 0.0)
	boost_kind = 1 if boost_hi_time > 0.0 else 0


## Water on a dive section: how deep the kart sits (h: height above the road).
func _update_water(h: float) -> void:
	var depth: float = spans.depths[track_idx]
	immersion = clampf((depth - maxf(h, 0.0)) / 1.3, 0.0, 1.0) if depth > 0.0 else 0.0
	var wet := immersion > 0.35
	if wet != _wet:
		_wet = wet
		if absf(fspeed) > 4.0:
			_emit_land_puff(9.0)
			if gear:
				gear.splash()
			if is_player:
				Game.play_sfx("whoosh", -6.0, 0.55 if wet else 0.7)


func _cancel_drift(give_boost: bool) -> void:
	if drifting and give_boost and drift_tier > 0:
		add_boost(TIER_BOOST[drift_tier - 1], 0)
		if race:
			race.stat("drift_miniturbo_tier%d" % drift_tier)
		if is_player:
			Game.play_sfx("boost", -3.0, 0.9 + drift_tier * 0.1)
	drifting = false
	drift_dir = 0.0
	drift_charge = 0.0
	drift_tier = 0
	for pm in spark_mats:
		pm.color = SPARK_COLORS[0] * 2.5


func add_boost(t: float, kind := 0) -> void:
	if boost_time <= 0.05 or kind > boost_kind:
		_flame_pop = 1.0
		_pitch_v += 0.9  # the nose kicks up as the boost bites
	boost_time = maxf(boost_time, t)
	# a mini-turbo or pad during a jelly/mega boost must not downgrade it
	if kind >= 1:
		boost_hi_time = maxf(boost_hi_time, t)
	boost_kind = 1 if boost_hi_time > 0.0 else 0
	if is_player and race:
		race.on_player_boost()


func _update_progress(race_time: float, dt := 1.0 / 120.0) -> void:
	if roam:
		# no laps in Free Drive: the race ends when the last star is found
		race_dist = 0.0
		wrong_way = 0.0
		return
	var q := track.query(position, track_idx)
	var p: float = q["progress"]
	var L := track.length
	var d := p - progress
	if d < -L * 0.5:
		lap += 1
		# only a lap never reached before counts: reversing back over the line and
		# driving over it again must not log a lap (or a fake best lap time)
		var new_lap := lap > lap_high
		lap_high = maxi(lap_high, lap)
		if new_lap and lap >= 2:
			var lt := race_time - lap_start_time
			lap_times.append(lt)
			lap_completed.emit(self, lap - 1, lt)
			lap_start_time = race_time
		if new_lap and lap > Game.laps and not finished:
			finished = true
			finish_time = race_time
			finished_race.emit(self)
	elif d > L * 0.5:
		lap -= 1
	progress = p
	race_dist = (lap - 1) * L + progress
	# wrong way detection
	var fwd_t: Vector3 = q["fwd"]
	# in seconds, whatever the step size (the HUD warns above 1.2 s)
	if heading.dot(fwd_t) < -0.35 and fspeed > 3.0:
		wrong_way += dt
	else:
		wrong_way = maxf(wrong_way - 3.0 * dt, 0.0)


# ------------------------------------------------------------------ items

func give_item_from_box() -> bool:
	if item != "" or roulette > 0.0:
		return false
	roulette = 1.4
	roulette_result = race.roll_item(self) if race else "jelly"
	if is_player:
		Game.play_sfx("box", -2.0)
	return true


func _use_item() -> void:
	var it := item
	item = ""
	if race:
		race.stat("item_used_" + it)
	match it:
		"rocket":
			race.spawn_rocket(self)
		"goo":
			race.spawn_goo(self)
		"pulse":
			race.fire_pulse(self)
		"magnet":
			race.fire_magnet(self)
		"twin":
			# Leave a normal Turbo Jelly in the slot for the next button press.
			item = "jelly"
			add_boost(1.3, 1)
			if is_player:
				Game.play_sfx("boost", -1., 1.32)
		"jelly":
			add_boost(1.3, 1)
			if is_player:
				Game.play_sfx("boost", -1.0, 1.1)
		"mega":
			add_boost(2.6, 1)
			if is_player:
				Game.play_sfx("boost", 0.0, 0.85)
		"shield":
			shield_time = 10.0
			if is_player:
				Game.play_sfx("shield", -2.0)


## Spins the kart out. Returns false if the kart is still protected from its
## last hit, so the item passes by instead of hitting it again.
func hit(strength := 1.0, goo_splat := false) -> bool:
	if hit_guard > 0.0:
		return false
	if shield_time > 0.0:
		shield_time = 0.0
		if race:
			race.stat("shield_blocked_hit")
			race.burst(position + Vector3.UP, Color(0.6, 0.9, 1.0))
		Game.play_sfx("pop", -4.0 if not is_player else 0.0)
		return true
	spin_time = 1.1 * strength
	hit_guard = spin_time + 1.0
	if race:
		race.stat("kart_hit_and_spun")
	vel *= 0.35
	if not fly.is_empty():
		fly_speed *= 0.8     # still carried across: a hit in the air only costs speed
		fly_dive = 0.0
	boost_time = 0.0
	boost_hi_time = 0.0
	boost_kind = 0
	_cancel_drift(false)
	_start_spin_fx(strength, goo_splat)
	if is_player:
		Game.play_sfx("hit", 0.0)
		if race:
			race.shake(0.5)
			if race.has_method("hit_stop"):
				race.hit_stop(0.07)
	elif race and race.player and race.player.position.distance_to(position) < 30.0:
		Game.play_sfx("hit", -8.0, 1.1)
	return true


# ------------------------------------------------------------------ effects (runtime)

func _fx_now() -> float:
	if race and "race_time" in race:
		return race.race_time
	return Time.get_ticks_msec() * 0.001


## Tint dust, smoke and skid marks to the track's ground and road.
func _apply_surface() -> void:
	if race == null or not ("def" in race) or race.def == null:
		return
	var th: Dictionary = race.def.get("theme", {})
	if th.is_empty():
		return
	var dust_c: Color = th.get("dust", Color(0.84, 0.8, 0.62))
	var g1: Color = th.get("g1", Color(0.4, 0.58, 0.29))
	var g2: Color = th.get("g2", g1)
	var night := float(th.get("stars", 0.0)) > 0.5
	_road_smoke_col = Color(0.95, 0.95, 0.97).lerp(dust_c, 0.22)
	_haze_col = dust_c.lerp(Color(1, 1, 1), 0.25)
	_dirt_col = g1.lerp(g2, 0.4)
	# richer clods: push saturation a little so they read against the ground
	_dirt_col = Color.from_hsv(_dirt_col.h, minf(_dirt_col.s * 1.25, 1.0), _dirt_col.v)
	if night:
		_road_smoke_col = Color(0.62, 0.6, 0.78)
		_haze_col = Color(0.5, 0.46, 0.66)
		_dirt_col = _dirt_col.lightened(0.35)
	for dp in dust:
		(dp.process_material as ParticleProcessMaterial).color = _dirt_col


func _update_effects(dt: float) -> void:
	var on_ground := grounded and spin_time <= 0.0
	var fast := absf(fspeed) > 6.0
	var dusty := offroad and grounded and fast
	var spinning := spin_time > 0.0 and grounded and absf(fspeed) > 2.0
	var smoking := (drifting and on_ground) or dusty or spinning
	var smoke_col := _haze_col if offroad else _road_smoke_col
	# soft but sparse: the smoke thins out as sparks appear so the crisp shapes dominate
	var ratio := 0.7 if dusty else (0.42 - 0.04 * drift_tier)
	for k in sparks.size():
		sparks[k].emitting = drifting and drift_tier > 0 and on_ground
		var sr := 0.55 + 0.15 * drift_tier
		if sparks[k].amount_ratio != sr:
			sparks[k].amount_ratio = sr
		smoke[k].emitting = smoking
		if smoke[k].amount_ratio != ratio:
			smoke[k].amount_ratio = ratio
		var sm := smoke[k].process_material as ParticleProcessMaterial
		if sm.color != smoke_col:
			sm.color = smoke_col
		dust[k].emitting = dusty
	if dt <= 0.0:
		return
	# drift flares
	_tier_pop = maxf(_tier_pop - dt * 4.0, 0.0)
	var show_glow := drifting and drift_tier > 0 and on_ground
	for gl in _spark_glows:
		gl.visible = show_glow
		if show_glow:
			var col: Color = SPARK_COLORS[drift_tier - 1]
			var sz := (0.42 + 0.12 * drift_tier) * (1.0 + _tier_pop * 1.1) * (0.92 + randf() * 0.16)
			gl.scale = Vector3(sz, sz, sz)
			gl.set_instance_shader_parameter("tint", col)
			gl.set_instance_shader_parameter("pop", _tier_pop)
	# skid marks
	var marking := grounded and ((drifting and fast) or spinning or (in_brake > 0.6 and fspeed > 12.0))
	var strength := 0.5
	if drifting:
		strength = 0.3 + 0.05 * drift_tier
	elif not spinning:
		strength = 0.28
	_skid_update(marking, strength)
	if is_player and _skid_mat:
		_skid_mat.set_shader_parameter("now", _fx_now())
	# boost: flames flare at ignition and gutter out at the end, wind streaks around the kart
	var boosting := boost_time > 0.0
	_flame_pop = maxf(_flame_pop - dt * 3.5, 0.0)
	var big := 1.35 if boost_kind == 1 else 1.0
	var tail := clampf(boost_time / 0.3, 0.0, 1.0)
	for i in flames.size():
		var f := flames[i]
		f.visible = boosting
		if boosting:
			var ln := (0.85 + randf() * 0.25) * (0.45 + 0.55 * tail) * big * (1.0 + _flame_pop * 0.6)
			var wd := big * (1.0 + _flame_pop * 0.3)
			f.basis = _flame_bases[i] * Basis.from_scale(Vector3(wd, ln, wd))
			f.position = _flame_dirs[i] * 0.5 * ln
	for c in _flame_cores:
		c.visible = boosting
		if boosting:
			var cs := (0.16 + randf() * 0.03) * big * (1.0 + _flame_pop * 0.5) * (0.6 + 0.4 * tail) * float(c.get_meta("k", 1.0))
			c.scale = Vector3(cs, cs, cs)
	for bp in boost_particles:
		bp.emitting = boosting
	var near: bool = is_player or (race and race.player and race.player.position.distance_squared_to(position) < 45.0 * 45.0)
	_shell_a = move_toward(_shell_a, 1.0 if boosting and near else 0.0, dt * (5.0 if boosting else 2.5))
	if _shell_a > 0.0:
		_ensure_shell()
		_speed_shell.visible = true
		var amt := _shell_a * (0.85 + _flame_pop * 0.6) * (1.2 if boost_kind == 1 else 1.0)
		_speed_shell.set_instance_shader_parameter("amount", amt)
		_speed_shell.set_instance_shader_parameter("tint", Color(1.0, 0.45, 0.8) if boost_kind == 1 else Color(1.0, 0.7, 0.3))
	elif _speed_shell:
		_speed_shell.visible = false
	# dizzy stars after a hit
	_dizzy_t = maxf(_dizzy_t - dt, 0.0)
	if _dizzy_t > 0.0:
		_update_dizzy(dt)
	elif _dizzy and _dizzy.visible:
		_dizzy.visible = false
	# shield
	shield_mesh.visible = shield_time > 0.0 and camera_distance_sq >= 2.6 * 2.6
	if shield_mesh.visible:
		var age := 10. - shield_time
		var pulse := 1. + sin(age * 5.) * .018
		shield_mesh.scale = Vector3.ONE * pulse * lerpf(.68, 1., smoothstep(0., .16, age))
		(shield_mesh.material_override as ShaderMaterial).set_shader_parameter("remaining", shield_time)


func _start_spin_fx(strength: float, goo_splat: bool) -> void:
	_spin_base = wrapf(spin_angle, -PI, PI)
	_spin_total = TAU * (2.0 if strength >= 0.95 else 1.0)
	_spin_dur = maxf(spin_time, 0.3)
	_spin_t = 0.0
	_spin_dir = 1.0 if randf() < 0.5 else -1.0
	_sq_v -= 2.0
	_dizzy_t = spin_time + 0.8
	if goo_splat and (is_player or (race and race.player and race.player.position.distance_squared_to(position) < 60.0 * 60.0)):
		_goo_splat()


## A ring of dust that puffs out from under the kart on touch-down.
func _emit_land_puff(power: float) -> void:
	if _land_puff == null:
		_ensure_textures()
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = 0.75
		pm.emission_ring_inner_radius = 0.55
		pm.emission_ring_height = 0.05
		pm.direction = Vector3.UP
		pm.spread = 10.0
		pm.initial_velocity_min = 0.3
		pm.initial_velocity_max = 0.8
		pm.radial_velocity_min = 2.5
		pm.radial_velocity_max = 4.0
		pm.damping_min = 5.0
		pm.damping_max = 7.0
		pm.gravity = Vector3(0, 0.4, 0)
		pm.inherit_velocity_ratio = 0.8
		pm.scale_min = 0.6
		pm.scale_max = 1.0
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.5))
		grow.add_point(Vector2(1, 1.25))
		var gt := CurveTexture.new()
		gt.curve = grow
		pm.scale_curve = gt
		pm.color_ramp = _ramp([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.0)])
		_land_puff = _make_particles(self, 12, 0.55, pm, 0.7, _smoke_tex, false)
		_land_puff.one_shot = true
		_land_puff.explosiveness = 0.95
		_land_puff.position = Vector3(0, 0.08, 0.1)
	(_land_puff.process_material as ParticleProcessMaterial).color = _haze_col if offroad else _road_smoke_col
	_land_puff.amount_ratio = clampf(power / 8.0, 0.4, 1.0)
	_land_puff.restart()


## Purple droplets thrown up when a kart drives into goo.
func _goo_splat() -> void:
	_ensure_textures()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 60.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0, -16, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(0.75, 0.8))
	sc.add_point(Vector2(1, 0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	pm.color_ramp = _ramp([Color(0.85, 0.45, 1.0), Color(0.6, 0.2, 0.9), Color(0.5, 0.15, 0.8)])
	var g := _make_particles(get_parent(), 14, 0.7, pm, 0.3, _blob_tex, false)
	g.global_position = global_position + ground_up * 0.6
	g.one_shot = true
	g.explosiveness = 1.0
	g.emitting = true
	get_tree().create_timer(1.0).timeout.connect(g.queue_free)


func _ensure_shell() -> void:
	if _speed_shell:
		return
	if _shell_shared == null:
		_shell_shared = ShaderMaterial.new()
		_shell_shared.shader = load("res://shaders/speed_shell.gdshader")
	_speed_shell = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.5
	cm.bottom_radius = 1.2
	cm.height = 3.6
	cm.radial_segments = 24
	cm.rings = 2
	cm.cap_top = false
	cm.cap_bottom = false
	_speed_shell.mesh = cm
	_speed_shell.material_override = _shell_shared
	_speed_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# tube axis points backward; front end narrower than the back
	_speed_shell.basis = Basis.from_euler(Vector3(PI / 2, 0, 0))
	_speed_shell.position = Vector3(0, 0.7, 0.7)
	add_child(_speed_shell)


func _update_dizzy(dt: float) -> void:
	if _dizzy == null:
		_ensure_textures()
		_dizzy = Node3D.new()
		# flat five-point stars: saturated yellow, a pale flat highlight star inside
		# and a thin deeper-orange outline, so they read as clean shapes anywhere
		var m := fx_mat("star", Color(1.0, 0.8, 0.1), Color(1.0, 0.98, 0.72), 1.0, 1.0, false, Color(0.82, 0.42, 0.22))
		for k in DIZZY_N:
			var s := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.34, 0.34)
			s.mesh = q
			s.material_override = m
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_dizzy.add_child(s)
		add_child(_dizzy)
	_dizzy.visible = true
	var head = model.get("head") if model else null
	var top: Vector3 = position + ground_up * 1.75
	if head is Node3D and is_instance_valid(head):
		top = (head as Node3D).global_position + ground_up * 0.55
	_dizzy.global_position = top
	_dizzy.global_basis = Basis.looking_at(heading, ground_up)
	var t := Time.get_ticks_msec() * 0.001
	var fade := clampf(_dizzy_t / 0.3, 0.0, 1.0)
	for k in DIZZY_N:
		var a := t * 5.0 + TAU * k / DIZZY_N
		var s := _dizzy.get_child(k) as Node3D
		s.position = Vector3(cos(a) * 0.46, sin(a * 2.0) * 0.05, sin(a) * 0.34)
		# nearer stars a touch bigger, so the ring reads in depth
		s.scale = Vector3.ONE * (0.85 + 0.15 * sin(a)) * fade


# --- skid marks: one shared MultiMesh ring buffer per race

func _skid_mesh() -> MultiMesh:
	if _skid_node != null and is_instance_valid(_skid_node) and _skid_node.is_inside_tree():
		return _skid_node.multimesh
	var parent := get_parent()
	if parent == null:
		return null
	_skid_mat = ShaderMaterial.new()
	_skid_mat.shader = load("res://shaders/skid.gdshader")
	_skid_mat.set_shader_parameter("life", SKID_LIFE)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	mm.mesh = pm
	mm.instance_count = SKID_MAX
	var zero := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in SKID_MAX:
		mm.set_instance_transform(i, zero)
		mm.set_instance_custom_data(i, Color(-1000.0, 0.0, 0.0, 0.0))
		mm.set_instance_color(i, Color.WHITE)
	_skid_node = MultiMeshInstance3D.new()
	_skid_node.name = "SkidMarks"
	_skid_node.multimesh = mm
	_skid_node.material_override = _skid_mat
	_skid_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skid_node.custom_aabb = AABB(Vector3(-5000, -1000, -5000), Vector3(10000, 2000, 10000))
	parent.add_child(_skid_node)
	_skid_next = 0
	return mm


func _skid_update(marking: bool, strength: float) -> void:
	var pts := model.rear_wheel_points
	for k in mini(pts.size(), 2):
		if not marking:
			_skid_on[k] = false
			continue
		var p: Vector3 = pts[k].global_position
		p -= ground_up * (p - global_position).dot(ground_up)
		if not _skid_on[k]:
			_skid_on[k] = true
			_skid_last[k] = p
			continue
		var seg := p - _skid_last[k]
		var ln := seg.length()
		if ln < 0.45:
			continue
		if ln > 5.0:
			_skid_last[k] = p
			continue
		var mm := _skid_mesh()
		if mm == null:
			return
		var z := seg / ln
		var x := ground_up.cross(z).normalized()
		var tf := Transform3D(Basis(x * 0.26, ground_up, z * ln), (p + _skid_last[k]) * 0.5 + ground_up * 0.035)
		var col := Color(0.2, 0.19, 0.21)
		if offroad:
			col = _dirt_col.darkened(0.45)
		mm.set_instance_transform(_skid_next, tf)
		mm.set_instance_color(_skid_next, col)
		mm.set_instance_custom_data(_skid_next, Color(_fx_now(), strength, 0.0, 0.0))
		_skid_next = (_skid_next + 1) % SKID_MAX
		_skid_last[k] = p
		if _skid_mat and not is_player:
			_skid_mat.set_shader_parameter("now", _fx_now())


# ------------------------------------------------------------------ visuals

## Latest read-only snapshot of this kart (position, yaw/roll, steering, drift,
## slip, boost, impacts, spin-out), refreshed once per rendered frame after
## the physics step. Null until the kart is first placed. See DriverState.
func get_driver_state() -> DriverState:
	return _driver_state


## The seat/cockpit anchor of the rendered kart (Marker3D under the body).
func get_seat_anchor() -> Marker3D:
	return model.seat_anchor if model != null else null


func _publish_driver_state(dt: float, hop: bool, land: float, bump: float) -> void:
	_driver_state = DriverState.capture(self, hop, land, bump, _driver_state, maxf(dt, 0.0))
	model.update_driver_rig(_driver_state, dt)


func _process(dt: float) -> void:
	_update_transform(dt)


func _update_transform(dt: float) -> void:
	var b := Basis.looking_at(heading, ground_up)
	transform.basis = b
	if model == null:
		return
	if dt <= 0.0:
		_vis_prev_vel = vel
		model.rotation = Vector3(tilt_pitch, model_yaw + spin_angle, tilt_roll)
		model.animate(0.0, fspeed, 0.0)
		_update_effects(0.0)
		_publish_driver_state(0.0, false, 0.0, 0.0)
		return
	var sf := clampf(absf(fspeed) / 20.0, 0.0, 1.0)
	# measured acceleration in kart space: turning, braking, bumps and shoves all show up
	var acc_w := (vel - _vis_prev_vel) / dt
	_vis_prev_vel = vel
	var raw := Vector2(acc_w.dot(b.x), acc_w.dot(-b.z)).clamp(Vector2(-70, -70), Vector2(70, 70))
	_acc_local = _acc_local.lerp(raw, 1.0 - exp(-9.0 * dt))
	# one-off kicks from the physics step
	var ev_hop := _hop_kick       # read for the driver state before they are used up
	var ev_land := _land_kick
	var ev_bump := _bump_kick
	squash = 0.0
	if _hop_kick:
		_hop_kick = false
		_sq_v -= 2.4        # stretch up as the kart pops off the road
		_susp_v += 0.5
		_pitch_v += 0.6
	if _land_kick > 0.0:
		var lk := minf(_land_kick, 16.0)
		_sq_v += lk * 0.55   # squash down on touch-down, then wobble back
		_susp_v -= lk * 0.1
		_pitch_v -= lk * 0.06
		if lk > 3.0:
			_emit_land_puff(lk)
		_land_kick = 0.0
	if _bump_kick != 0.0:
		_roll_v += _bump_kick * 0.09
		_yaw_v += _bump_kick * 0.04
		_sq_v += absf(_bump_kick) * 0.1
		_bump_kick = 0.0
	# targets: lean out of turns, squat on the throttle, dive on the brakes
	var target_yaw := -drift_dir * 0.42 if drifting else 0.0
	var target_roll := clampf(_acc_local.x * 0.0021, -0.1, 0.1)
	var target_pitch := clampf(_acc_local.y * 0.0032, -0.09, 0.06)
	if drifting:
		target_roll += drift_dir * 0.035
	if boost_time > 0.0:
		target_pitch += 0.035
	if not grounded:
		target_roll *= 0.4
		target_pitch = target_pitch * 0.4 + 0.02
	var tilt_max := 0.2
	if not fly.is_empty():
		# in the air: nose follows the arc, and the kart banks into midair steering
		tilt_max = 0.42
		target_pitch = clampf(_fly_vy * 0.028, -0.36, 0.3)
		target_roll = clampf(-fly_lat_v * (0.03 if fly[0] == "glide" else 0.018), -0.36, 0.36)
	# road feel: a gentle ripple on tarmac, choppier off-road, rumble on the kerbs
	_road_dist += absf(fspeed) * dt
	var d := _road_dist
	var ripple := 0.0
	if grounded:
		var curb := absf(lat) > cur_hw and absf(lat) <= cur_hw + TrackData.CURB
		ripple = (sin(d * 1.9) * 0.5 + sin(d * 3.7 + 1.3) * 0.3 + sin(d * 6.1 + 0.4) * 0.2) * 0.005 * sf
		if offroad:
			ripple = (sin(d * 2.9) * 0.5 + sin(d * 5.3 + 0.7) * 0.35 + sin(d * 8.9) * 0.15) * 0.022 * sf
			target_roll += sin(d * 1.7 + 0.3) * 0.02 * sf
			target_pitch += sin(d * 2.3) * 0.012 * sf
		elif curb:
			ripple += absf(sin(d * 4.5)) * 0.02 * sf
	# springs (sub-stepped so they stay stable at low frame rates)
	var steps := clampi(int(ceil(dt * 120.0)), 1, 10)
	var h := dt / steps
	for i in steps:
		_yaw_v += ((target_yaw - model_yaw) * 140.0 - _yaw_v * 15.0) * h
		model_yaw += _yaw_v * h
		_roll_v += ((target_roll - tilt_roll) * 150.0 - _roll_v * 11.0) * h
		tilt_roll += _roll_v * h
		_pitch_v += ((target_pitch - tilt_pitch) * 130.0 - _pitch_v * 10.0) * h
		tilt_pitch += _pitch_v * h
		_susp_v += ((0.0 - _susp_y) * 220.0 - _susp_v * 13.0) * h
		_susp_y += _susp_v * h
		_sq_v += ((0.0 - _sq) * 320.0 - _sq_v * 9.0) * h
		_sq += _sq_v * h
	tilt_roll = clampf(tilt_roll, -tilt_max, tilt_max)
	tilt_pitch = clampf(tilt_pitch, -maxf(0.16, tilt_max), maxf(0.16, tilt_max))
	_susp_y = clampf(_susp_y, -0.12, 0.12)
	_sq = clampf(_sq, -0.22, 0.3)
	# spin-out: a fast whip that winds down, a hop, and a wobble as it settles
	var extra_roll := 0.0
	var extra_pitch := 0.0
	var spin_hop := 0.0
	if spin_time > 0.0 and _spin_total != 0.0:
		var t0 := _spin_t
		_spin_t += dt
		var x := clampf(_spin_t / _spin_dur, 0.0, 1.0)
		spin_angle = _spin_base + _spin_dir * _spin_total * (1.0 - pow(1.0 - x, 3.0))
		var hop_len := 0.42
		var hx := clampf(_spin_t / hop_len, 0.0, 1.0)
		var hop_h := 0.55 if _spin_total > TAU * 1.5 else 0.25
		spin_hop = sin(PI * hx) * hop_h
		extra_pitch = sin(PI * hx) * 0.16
		extra_roll = sin(_spin_t * 17.0) * 0.1 * (1.0 - x)
		if t0 < hop_len and _spin_t >= hop_len:
			_sq_v += 2.6
			_emit_land_puff(7.0)
	else:
		_spin_total = 0.0
		spin_angle = lerpf(wrapf(spin_angle, -PI, PI), 0.0, 1.0 - exp(-12.0 * dt))
	model.rotation = Vector3(tilt_pitch + extra_pitch, model_yaw + spin_angle, tilt_roll + extra_roll)
	model.position = Vector3(0, _susp_y + ripple + spin_hop, 0)
	model.scale = Vector3(1.0 + _sq * 0.45, 1.0 - _sq, 1.0 + _sq * 0.45)
	# a quick blink while the kart is still protected after a spin-out
	model.visible = camera_distance_sq > 2.4 * 2.4 and not (hit_guard > 0.0 and spin_time <= 0.0 and fmod(hit_guard * 8.0, 1.0) < 0.3)
	model.animate(dt, fspeed, in_steer if spin_time <= 0.0 else 0.0)
	if spans != null:
		if gear == null:
			gear = KartGear.new()
			model.add_child(gear)
			gear.setup(self)
		gear.update(dt)
	_publish_driver_state(dt, ev_hop, ev_land, ev_bump)
	_update_effects(dt)
	var boosting := boost_time > 0.0
	# engine pitch
	var sp := clampf(absf(fspeed) / maxf(top_base, 1.0), 0.0, 1.4)
	var pitch := 0.62 + sp * 0.95 + (0.12 if boosting else 0.0)
	if engine_2d:
		engine_2d.pitch_scale = lerpf(engine_2d.pitch_scale, pitch, 1.0 - exp(-8.0 * dt)) if dt > 0.0 else pitch
	if engine:
		engine.pitch_scale = pitch
