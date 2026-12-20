class_name MenuStage
extends Node3D
## Sunset Lagoon is a separate menu world. The opening grid tracks down the
## start straight, then the camera cuts to the parked car for menu navigation.
## The indoor showroom has its own lights and reflection probe.

const SET_TRACK := 0
const HERO_OFFSET_M := 16.0   # where the hero kart is parked, metres from the start line
## Framings in the hero spot's frame: -Z runs down the track, +X is the road's right.
const VIEWS := {
	"side": {"pos": Vector3(-2.35, 1.85, 7.4), "look": Vector3(-2.25, 0.85, 0.0)},
	"garage": {"pos": Vector3(-2.6, 2.23, 8.05), "look": Vector3(-2.50, 0.59, 0.0)},
	"studio": {"pos": Vector3(0, 1.61, 5.36), "look": Vector3(0, .79, 0)},
	"sky": {"pos": Vector3(2.0, 3.6, 13.0), "look": Vector3(0.0, 2.6, -40.0)},
	"podium": {"pos": Vector3(0.0, 3.0, 12.0), "look": Vector3(0.0, 1.35, 0.0)},
}
const FACE_YAW := PI - 0.55   # three-quarter front view, nose towards the panels
const TITLE_YAW := PI - 0.49

var camera: Camera3D
const Studio := preload("res://scripts/garage/studio.gd")
var studio: Studio
var course: Node3D
var outdoor_fill: DirectionalLight3D
var zoom := 0.0
var camera_lift := 0.0
var _last_paint := Color.WHITE
var anchor: Node3D
var turntable: Node3D
var steps: Node3D
var current: KartModel
var step_karts: Array[KartModel] = []
var track: TrackData
var sun: DirectionalLight3D
var env: Environment
var dusk := 0.0              # 0 daylight .. 1 twilight with the first stars
var dip := 0.0                 # 0..1 ink dip over the 3D (drawn by the title screen) for camera cuts
var spin_mode := "face"        # face (sway towards the panels) or spin (slow showroom turn)
var spin := 0.0
var _cache: Dictionary = {}
const GRID := [Vector2(-3.42, 4.6), Vector2(-6., 6.9), Vector2(-1.52, 10.5)]
const ROLL := 1.14
var _field: Array[KartModel] = []
var _leader := -1
var _road_basis := Basis.IDENTITY
var _finish := preload("res://scripts/ui/showcase.gd").new()
var _balloons: Array[Node3D] = []
const FLOATS := [Vector3(-14, 12, -89), Vector3(11, 17, -118), Vector3(-1, 16, -132)]

var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _tgt_pos := Vector3.ZERO
var _tgt_look := Vector3.ZERO
var _from_pos := Vector3.ZERO
var _from_look := Vector3.ZERO
var _move_u := 1.0
var _move_dur := 1.0
var _view := ""
var _t := 0.0
var _present := 0.0     # eased turn when a new racer is presented
var _rev := 0.0
var _ds := 1.0
const DURATIONS := [15., 6., 7.]
const LOOP_SECONDS := DURATIONS[0] + DURATIONS[1] + DURATIONS[2]
var _shot := 0
var _shot_t := 0.0
var _cutting := false
var _cut_pending := false
var _dof_far := 14.0
var _dof_tr := 18.0
var _fov := 40.0
var _sky_mat: ShaderMaterial
var _golden: Dictionary
var _twilight: Dictionary
var _dusk_shown := -1.0
var ring: MeshInstance3D       # a glowing disc under the presented kart, in its colour
var _ring_mat: ShaderMaterial
var _ring_a := 0.0
var _ring_off := Vector3.ZERO


func build() -> void:
	var def: Dictionary = Tracks.get_track(SET_TRACK)
	track = TrackData.new()
	track.build(def["control"])
	_ds = track.length / float(track.n)
	var hero_i := track.widx(int(round(HERO_OFFSET_M / _ds)))
	anchor = Node3D.new()
	add_child(anchor)
	anchor.global_transform = Transform3D(track.basis_at(hero_i), track.pts[hero_i])
	_build_environment(def["theme"])
	var tb := TrackBuilder.new()
	tb.build(self, track, def)
	course = tb.root
	for j in FLOATS.size():
		var balloon := course.get_node_or_null("Balloon%d" % j) as Node3D
		if balloon:
			balloon.scale = Vector3.ONE * [.54, .65, .53][j]
			_balloons.append(balloon)
	_build_steps()
	turntable = Node3D.new()
	anchor.add_child(turntable)
	_build_ring()
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.08
	camera.far = 4000.0
	var ca := CameraAttributesPractical.new()
	# far softness only on Ultra, as in the race (a crisp set reads as more premium)
	ca.dof_blur_far_enabled = Game.graphics >= 2
	ca.dof_blur_amount = .023
	camera.attributes = ca
	add_child(camera)
	camera.make_current()
	set_view("title", true)


## A warm key and cool fill shift from daylight to twilight on the menu set.
func _build_environment(th: Dictionary) -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var warm := Color("fff0db")
	_golden = {
		"top": Color("2f61ab"), "mid": Color("3696ea"), "hor": Color("b6e5ff"),
		"sun": Color("fff0db"), "sun_e": .82 if gl else 1.61,
		"amb": .43 if gl else .66, "fog": Color("cee4f7"), "stars": 0., "clouds": .52,
	}
	_twilight = {
		"top": Color("24245f"), "mid": Color("6a70ad"), "hor": Color("ffaf89"),
		"sun": Color("ffd4af"), "sun_e": .67 if gl else 1.21,
		"amb": .38 if gl else .54, "fog": Color("a899ba"), "stars": .32, "clouds": .39,
	}
	_sky_mat.set_shader_parameter("ground_color", th["sky_ground"])
	_sky_mat.set_shader_parameter("sun_tint", warm)
	_apply_sky(dusk)   # before make_environment: its grade only applies to a coloured sky
	# One menu grade across courses. Track LUTs include a second saturation
	# boost and the OpenGL renderer already shades colours in display space.
	env = Game.make_environment(_sky_mat)
	env.adjustment_color_correction = null
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfdeff")
	env.adjustment_contrast = 1.015 if gl else 1.0
	env.adjustment_saturation = 1.02
	env.fog_density = .00145
	env.fog_sun_scatter = .1
	env.fog_aerial_perspective = .4
	env.tonemap_exposure = .95
	env.tonemap_white = 5.
	env.glow_intensity = .22
	env.glow_bloom = 0.
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = .65
	sun.shadow_blur = 1.6
	sun.light_angular_distance = 0.
	sun.light_specular = .27
	add_child(sun)
	var d_local := Vector3(.86, -.92, -.38).normalized()
	var d := anchor.global_transform.basis * d_local
	sun.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), Vector3.ZERO)
	var fill := DirectionalLight3D.new()
	outdoor_fill = fill
	fill.light_color = Color("bedaff")
	fill.light_energy = .24 if gl else .46
	fill.light_specular = 0.0
	add_child(fill)
	fill.global_transform = Transform3D(Basis.looking_at(-d + Vector3.DOWN * 1.18, Vector3.UP), Vector3.ZERO)
	Game.apply_graphics(env, sun)
	# the front end stays light outside Ultra: no screen-space AO, a shorter shadow
	# reach, and the sky's light probe refreshed a little at a time as dusk drifts
	# (a full radiance re-bake on every dusk step caused hitches)
	if Game.graphics == 2:
		sun.directional_shadow_max_distance = 62.
		sun.directional_shadow_split_1 = .16
	else:
		env.ssao_enabled = false
		sun.directional_shadow_max_distance = 44.0
		sun.directional_shadow_split_1 = .24
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if env.sky:
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		# the menu sky only lights glossy kart paint, so a small probe is plenty
		if env.sky.radiance_size > Sky.RADIANCE_SIZE_128:
			env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	_apply_dusk()


func _apply_sky(v: float) -> void:
	var u := clampf(v, 0.0, 1.0)
	var g := _golden
	var w := _twilight
	_sky_mat.set_shader_parameter("top_color", (g["top"] as Color).lerp(w["top"], u))
	_sky_mat.set_shader_parameter("mid_color", (g["mid"] as Color).lerp(w["mid"], u))
	_sky_mat.set_shader_parameter("horizon_color", (g["hor"] as Color).lerp(w["hor"], u))
	_sky_mat.set_shader_parameter("cloud_cover", lerpf(g["clouds"], w["clouds"], u))
	# stars only once the sky has dimmed
	_sky_mat.set_shader_parameter("stars", lerpf(g["stars"], w["stars"], smoothstep(0.45, 1.0, u)))


func _apply_dusk() -> void:
	var u := clampf(dusk, 0.0, 1.0)
	var g := _golden
	var w := _twilight
	_apply_sky(u)
	sun.light_color = (g["sun"] as Color).lerp(w["sun"], u)
	sun.light_energy = lerpf(g["sun_e"], w["sun_e"], u)
	env.ambient_light_energy = lerpf(g["amb"], w["amb"], u)
	env.fog_light_color = (g["fog"] as Color).lerp(w["fog"], u)
	_dusk_shown = dusk


func _build_steps() -> void:
	steps = Node3D.new()
	steps.visible = false
	anchor.add_child(steps)
	var stone := U.mat(Color(0.86, 0.84, 0.8), 0.78)
	var metals := [Color(0.95, 0.71, 0.27), Color(0.78, 0.8, 0.84), Color(0.8, 0.52, 0.32)]
	var defs := [[0.0, 1.5, "1"], [-3.3, 1.0, "2"], [3.3, 0.6, "3"]]
	for k in defs.size():
		var dd: Array = defs[k]
		var x: float = dd[0]
		var h: float = dd[1]
		steps.add_child(U.mesh_node(U.box(Vector3(3.1, h, 2.9)), stone, Vector3(x, h * 0.5, 0)))
		steps.add_child(U.mesh_node(U.box(Vector3(3.18, 0.08, 2.98)), U.mat(metals[k], 0.38, 0.85), Vector3(x, h + 0.02, 0)))
		var l := Label3D.new()
		l.text = dd[2]
		l.font = MenuUI.font(700, 100)
		l.font_size = 200
		l.pixel_size = 0.0042 * minf(1.0, h / 1.1)
		l.modulate = Color(0.16, 0.17, 0.22)
		l.outline_size = 0
		l.shaded = true
		l.position = Vector3(x, h * 0.5, 1.46)
		steps.add_child(l)


const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.76, 0.24, 1.0);
uniform float amount = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float pool = exp(-r * r * 3.2) * 0.5;
	float ring = exp(-pow(abs(r - 0.8) * 22.0, 2.0)) * (0.75 + 0.25 * sin(a * 3.0 + TIME * 1.6));
	float dash = exp(-pow(abs(r - 0.9) * 40.0, 2.0)) * step(0.5, fract(a * 4.0 / 3.14159 + TIME * 0.12));
	float v = (pool + ring + dash * 0.6) * amount * (1.0 - smoothstep(0.95, 1.0, r));
	ALBEDO = col.rgb * v;
	ALPHA = 1.0;
}
"""


func _build_ring() -> void:
	ring = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.8, 3.8)
	ring.mesh = pm
	var sh := Shader.new()
	sh.code = RING_SHADER
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = sh
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.035, 0)
	# kept visible (at zero strength) from the start, so its shader is compiled
	# during the launch rather than on first entering a showroom screen
	anchor.add_child(ring)
	_ring_mat.set_shader_parameter("amount", 0.0)


## Centre the disc under the kart's visible body (models are not built around their origin).
func _centre_ring(km: KartModel) -> void:
	if not km.has_meta("ring_c"):
		var box := AABB()
		var first := true
		var stack: Array[Node] = [km]
		var inv := km.global_transform.affine_inverse()
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				var b := inv * (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
				box = b if first else box.merge(b)
				first = false
			stack.append_array(n.get_children())
		var cc := box.get_center() if not first else Vector3.ZERO
		km.set_meta("ring_c", Vector2(cc.x, cc.z))
	var c2: Vector2 = km.get_meta("ring_c")
	_ring_off = Vector3(c2.x, 0.0, c2.y)


## The glowing disc's colour (the racer's or the paint's).
func set_ring_color(c: Color) -> void:
	if _ring_mat:
		_ring_mat.set_shader_parameter("col", c)


func _kart_for(c: Dictionary) -> KartModel:
	# Reuse meshes when only the paint changes. Bound previews while browsing rims.
	var key := "%s|%s|%s" % [c.name, c.get("chassis", c.weight), c.get("rim", "")]
	if _cache.has(key):
		_cache[key].set_livery(c)
		return _cache[key]
	if _cache.size() >= 36:
		for old in _cache.keys():
			if _cache[old] != current:
				_cache[old].queue_free()
				_cache.erase(old)
				break
	var km := KartModel.new()
	km.build(c)
	_detail(km)
	turntable.add_child(km)
	km.visible = false
	_cache[key] = km
	return km


# Menu materials are per-kart. Never change the shared race material.
func _detail(km: KartModel) -> void:
	if km._kmat:
		km._kmat.set_shader_parameter("showcase", true)
		km._kmat.set_shader_parameter("saturation", 1.)
		km._kmat.set_shader_parameter("soft_saturation", .99)
		km._kmat.set_shader_parameter("slot_saturation", 1.04)
		km._kmat.set_shader_parameter("velvet_rim", .46)
		km._kmat.set_shader_parameter("velvet_glow", .065)
		km._kmat.set_shader_parameter("paint_gloss", .92)
	for part in km.find_children("*", "MeshInstance3D", true, false):
		part.lod_bias = 4.
		_finish.shade(part)
		if part.material_override == KartModel.shared_material():
			part.material_override = km._kmat
	var shade := MeshInstance3D.new()
	var patch := PlaneMesh.new()
	patch.size = Vector2(3.6,4.2)
	shade.mesh = patch
	shade.position.y = .019
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var contact := ShaderMaterial.new()
	contact.shader = preload("res://scripts/ui/contact.gdshader")
	var hubs: Array[Vector2] = []
	for w in km._wheel_defs:
		hubs.append(Vector2(w[0].x, w[0].z))
	contact.set_shader_parameter("hubs", hubs)
	contact.set_shader_parameter("bike", km._bike)
	shade.material_override = contact
	km.add_child(shade)
	km.set_meta("contact", shade)


func start_grid() -> void:
	if _leader == Game.player_character:
		return
	_leader = Game.player_character
	for km in _field:
		km.visible = false
		km.queue_free()
	_field.clear()
	var cars := ["mistral", "sport", "dune"]
	for id in [10,9,8,11]:
		if id == Game.player_character:
			continue
		var k := _field.size()
		var c := Game.CHARACTERS[id].duplicate()
		c.chassis = cars[k]
		var km := KartModel.new()
		km.build(c)
		_detail(km)
		km.visible = false
		anchor.add_child(km)
		_field.append(km)
		if _field.size() == GRID.size():
			break


## Put a racer (character dict, optionally with chassis/kart keys) on the set.
func show_racer(c: Dictionary, pop := true) -> void:
	var km := _kart_for(c)
	_last_paint = c.kart
	km.get_meta("contact").visible = _view not in ["garage","studio"]
	if studio and studio.visible:
		studio.display(km, c.kart)
	set_ring_color(MenuUI.racer_color(c))
	_centre_ring(km)
	if km == current:
		return
	if current:
		current.visible = false
	current = km
	km.visible = true
	if pop:
		_present = 1.0
		_rev = 1.0
		if km.has_method("react"):
			km.call("react", "happy", 1.0)


## Build (and hide) a racer's kart ahead of time, so picking it later is instant.
func prebuild(c: Dictionary) -> void:
	_kart_for(c)


func set_view(view: String, snap := false) -> void:
	var v: Dictionary = VIEWS.get(view, VIEWS["side"])
	if not snap and view == _view and _move_u >= 1.0 and view != "title":
		return
	var was := _view
	_view = view
	var indoor := view in ["garage", "studio"]
	if indoor and studio == null:
		studio = Studio.new()
		anchor.add_child(studio)
		studio.build()
	if studio:
		studio.visible = indoor
		if indoor and current:
			studio.display(current, _last_paint)
	camera.environment = studio.environment if indoor else null
	if current:
		current.get_meta("contact").visible = not indoor
	course.visible = not indoor
	sun.visible = not indoor
	outdoor_fill.visible = not indoor
	ring.visible = not indoor
	var podium := view == "podium"
	steps.visible = podium
	turntable.visible = not podium
	if view == "title":
		spin = TITLE_YAW
		_present = 0.
		_shot = 0
		_shot_t = 0.0
		if snap or was in ["", "title"]:
			dip = 0.0
			_apply_shot(0.0)
		else:
			_cut(func() -> void: _apply_shot(0.0))
		return
	_tgt_pos = anchor.to_global(v["pos"])
	_tgt_look = anchor.to_global(v["look"])
	var dof := {"side": [9.5, 14.0], "garage": [9.9, 14.0], "sky": [22.0, 40.0], "podium": [16.0, 20.0]}
	var dv: Array = dof.get(view, [12.0, 16.0])
	if snap or (indoor and was not in ["studio", "garage"]):
		_snap_to(dv)
	elif was == "title" or _cam_pos.distance_to(_tgt_pos) > 14.0:
		_cut(_snap_to.bind(dv))
	else:
		_from_pos = _cam_pos
		_from_look = _cam_look
		_move_u = 0.0
		_move_dur = clampf(0.7 + _from_pos.distance_to(_tgt_pos) * 0.06 + _from_look.distance_to(_tgt_look) * 0.008, 0.8, 1.4)
		_dof_far = dv[0]
		_dof_tr = dv[1]
		_fov = 40.0


func _snap_to(dv: Array) -> void:
	turntable.position = Vector3.ZERO
	for km in _field:
		km.visible = false
	_cam_pos = _tgt_pos
	_cam_look = _tgt_look
	_move_u = 1.0
	_dof_far = dv[0]
	_dof_tr = dv[1]
	_fov = 40.0
	_apply_cam()


## Dip to ink, run the cut, come back up.
func _cut(fn: Callable) -> void:
	_cutting = true
	_cut_pending = true
	var tw := create_tween()
	tw.tween_property(self, "dip", 1.0, maxf(0.22 * (1.0 - dip), 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(fn)
	tw.tween_callback(func() -> void:
		_cut_pending = false
		_cutting = false)
	tw.tween_property(self, "dip", 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func show_podium(cdatas: Array) -> void:
	for k in step_karts:
		k.queue_free()
	step_karts.clear()
	var xs := [0.0, -3.3, 3.3]
	var hs := [1.5, 1.0, 0.6]
	for i in mini(3, cdatas.size()):
		var km := KartModel.new()
		km.build(cdatas[i])
		_detail(km)
		steps.add_child(km)
		km.position = Vector3(xs[i], hs[i] + 0.06, -0.1)
		km.rotation.y = PI + [0.0, 0.4, -0.4][i]
		km.scale = Vector3.ONE * 0.001
		var tw := create_tween()
		tw.tween_interval(0.5 + i * 0.3)
		tw.tween_property(km, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if km.has_method("react"):
			tw.tween_callback(km.call.bind("react", "cheer" if i == 0 else "happy", 1.0))
		step_karts.append(km)


func step_top(i: int) -> Vector3:
	var xs := [0.0, -3.3, 3.3]
	var hs := [1.5, 1.0, 0.6]
	return anchor.to_global(Vector3(xs[i], hs[i] + 1.95, 0))


# ------------------------------------------------------ rolling start
# Interpolate both edges of the road so the tyres stay on banked asphalt.
func _grid_frame(distance: float, lane: float) -> Transform3D:
	var sample := distance / _ds
	var i := floori(sample)
	var t := sample - i
	var xyz := track.point_at(i, lane).lerp(track.point_at(i + 1, lane), t)
	return Transform3D(track.basis_at(i).slerp(track.basis_at(i + 1), t), xyz)


func _apply_shot(u: float) -> void:
	var e := smoothstep(0., 1., u)
	var seconds := _shot_t
	for i in _shot:
		seconds += DURATIONS[i]
	var distance := HERO_OFFSET_M + (LOOP_SECONDS - seconds) * ROLL
	var leader := _grid_frame(distance, 0.)
	turntable.global_position = leader.origin
	_road_basis = leader.basis
	for i in _field.size():
		var grid := _grid_frame(distance + GRID[i].y, GRID[i].x)
		grid.basis = grid.basis.rotated(grid.basis.y, PI - .14 + .12 * i)
		if not _field[i].visible:
			_field[i].visible = true
		_field[i].global_transform = grid
	# Keep the race number and front wing clear of the title, even on the trucks.
	var large := Game.kart_chassis in ["rig", "titan", "rally", "dune"]
	var extra := .68 if large else (.20 if Game.kart_chassis in ["comet", "jet", "arrow"] else 0.)
	var p: Vector3
	var aim: Vector3
	match _shot:
		0:
			p = Vector3(lerpf(-1.27, -1.02, e), lerpf(1.08, 1.22, e), lerpf(5.58, 5.48, e) + extra)
			aim = Vector3(-1.34 - extra * .27, .94 + extra * .24, 0.)
			_fov = 35.
		1:
			p = Vector3(lerpf(-4.9,-2.6,e), lerpf(2.1,4.2,e), 6.5 + extra)
			aim = Vector3(-1.86, .72, -1.55)
			_fov = 40.
		_:
			p = Vector3(lerpf(1.12,-.68,e), lerpf(1.82,1.12,e), 5.85 + extra)
			aim = Vector3(-1.4, 1., 0.)
			_fov = 36.
	_cam_pos = leader * p
	_cam_look = leader * aim
	_dof_far = p.length() + 1.1
	_dof_tr = 15.
	_move_u = 1.
	_apply_cam()


func _title_camera(dt: float) -> void:
	var dur: float = DURATIONS[_shot]
	_shot_t += dt
	if not _cutting:
		var left := dur - _shot_t
		dip = maxf(dip, clampf(1.0 - left / 0.45, 0.0, 1.0)) if left < 0.45 else move_toward(dip, 0.0, dt / 0.6)
	if _shot_t >= dur:
		_shot = (_shot + 1) % DURATIONS.size()
		_shot_t = 0.0
		dip = 1.0
	_apply_shot(clampf(_shot_t / DURATIONS[_shot], 0.0, 1.0))


func _apply_cam() -> void:
	# a slow hand-held drift on top of the framing, so the set never feels frozen
	var sway := Vector3(sin(_t * 0.31) * 0.05, sin(_t * 0.47 + 1.0) * 0.03, sin(_t * 0.23 + 2.0) * 0.04)
	if _view == "studio":
		sway = Vector3.UP * camera_lift
	camera.global_position = _cam_pos + sway
	camera.look_at(_cam_look if _view == "studio" else _cam_look + sway * 0.3, Vector3.UP)
	var fov := _fov - (zoom if _view == "studio" else 0.)
	if _view == "title":
		# The UI expands vertically on a tall display. Preserve the horizontal
		# framing there so the outer driver and wheels stay in view.
		var aspect := camera.get_viewport().get_visible_rect().size.aspect()
		if aspect > 0. and aspect < 16. / 9.:
			fov = rad_to_deg(2. * atan(tan(deg_to_rad(fov) * .5) * 16. / (9. * aspect)))
	camera.fov = fov
	var ca := camera.attributes as CameraAttributesPractical
	if ca:
		ca.dof_blur_far_distance = _dof_far
		ca.dof_blur_far_transition = _dof_tr


func _process(dt: float) -> void:
	_t += dt
	for i in _balloons.size():
		var offset := Vector3(sin(_t * .135 + i) * 3., cos(_t * .39 + i) * .68, 0.)
		_balloons[i].global_position = anchor.to_global(FLOATS[i] + offset)
	# The daylight cycle lasts two laps of the shot list in each direction.
	# Ease back to daylight on the parked outdoor views.
	if _view == "title":
		dusk = .46 - .46 * cos(_t * TAU / (4. * LOOP_SECONDS))
	elif dusk > 0.4:
		dusk = maxf(dusk - dt / 8.0, 0.4)
	if absf(dusk - _dusk_shown) > 0.015:
		_apply_dusk()
	if _cut_pending:
		_apply_cam()
	elif _view == "title":
		_title_camera(dt)
	else:
		if _move_u < 1.0:
			_move_u = minf(_move_u + dt / _move_dur, 1.0)
			var u := _move_u
			var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
			_cam_pos = _from_pos.lerp(_tgt_pos, e)
			_cam_look = _from_look.lerp(_tgt_look, e)
		_apply_cam()
	# Turn the lead car towards the other drivers during the rolling start.
	_present = maxf(_present - dt * 1.25, 0.0)
	var k := 1.0 - exp(-4.0 * dt)
	if _view == "title":
		spin = lerp_angle(spin, TITLE_YAW + .045 * sin(_t * .69), k)
		for km in _field:
			km.animate(dt, ROLL, .07 * sin(_t + km.position.x))
	elif spin_mode == "spin":
		spin = wrapf(spin + dt * 0.3, -PI, PI)
	elif spin_mode == "face":
		spin = lerp_angle(spin, FACE_YAW + sin(_t * 0.45) * 0.16, k)
	# a new racer turns in from the side, easing out (no bounce)
	var p := _present * _present * _present
	if _view == "title":
		turntable.global_basis = _road_basis.rotated(_road_basis.y, spin)
	else:
		turntable.rotation = Vector3(0., spin - p * 1.1, 0.)
	if ring:
		ring.position = turntable.transform * _ring_off + Vector3(0, 0.035, 0)
	_rev = maxf(_rev - dt * 1.4, 0.0)
	if studio and studio.visible:
		studio.deck.set_shader_parameter("spin", turntable.rotation.y)
	var ring_on := _view == "side"
	var ra := move_toward(_ring_a, 1.0 if ring_on else 0.0, dt * 2.0)
	if ra != _ring_a:
		_ring_a = ra
		_ring_mat.set_shader_parameter("amount", ra * (1.0 + 0.6 * _present))
	elif _present > 0.0 and ring_on:
		_ring_mat.set_shader_parameter("amount", ra * (1.0 + 0.6 * _present))

	if current:
		current.animate(dt, ROLL if _view == "title" else _rev * _rev * 10.0, sin(_t * 1.1) * .16)
	for km in step_karts:
		km.animate(dt, 0.0, 0.0)
