class_name MenuStage
extends Node3D
## The 3D set behind the menus: a real track (Sunset Lagoon, built by the same
## TrackBuilder as the races) lit for golden hour, with the player's kart parked
## on the start straight. On the title the camera flies a slow loop of cinematic
## shots (hero orbit, crane over the course, low corner tracking, wide reveal),
## cutting through a short ink dip. On the menu screens it frames the kart beside
## the panels and glides between framings.

const SET_TRACK := 0
const HERO_OFFSET_M := -26.0   # where the hero kart is parked, metres from the start line
## Framings in the hero spot's frame: -Z runs down the track, +X is the road's right.
const VIEWS := {
	"title": {"pos": Vector3(3.6, 1.25, -4.4), "look": Vector3(0.0, 0.7, 0.0)},
	"side": {"pos": Vector3(-2.35, 1.85, 7.4), "look": Vector3(-2.25, 0.85, 0.0)},
	"garage": {"pos": Vector3(-2.6, 2.23, 8.05), "look": Vector3(-2.50, 0.59, 0.0)},
	"studio": {"pos": Vector3(0, 1.61, 5.36), "look": Vector3(0, .79, 0)},
	"sky": {"pos": Vector3(2.0, 3.6, 13.0), "look": Vector3(0.0, 2.6, -40.0)},
	"podium": {"pos": Vector3(0.0, 3.0, 12.0), "look": Vector3(0.0, 1.35, 0.0)},
}
const FACE_YAW := PI - 0.55   # three-quarter front view, nose towards the panels
const TITLE_YAW := 0.18       # parked on the grid, nose down the road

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
var dusk := 0.12              # 0 golden hour .. 1 twilight with the first stars
var dip := 0.0                 # 0..1 ink dip over the 3D (drawn by the title screen) for camera cuts
var spin_mode := "face"        # face (sway towards the panels) or spin (slow showroom turn)
var spin := 0.0
var _cache: Dictionary = {}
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
var _hero_i := 0
var _ds := 1.0
var _shots: Array = []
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
	_hero_i = track.widx(int(round(HERO_OFFSET_M / _ds)))
	anchor = Node3D.new()
	add_child(anchor)
	var f := track.fwd[_hero_i]
	f.y = 0.0
	f = f.normalized()
	var r := f.cross(Vector3.UP).normalized()
	anchor.global_transform = Transform3D(Basis(r, Vector3.UP, -f), track.pts[_hero_i])
	_build_environment(def["theme"])
	var tb := TrackBuilder.new()
	tb.build(self, track, def)
	course = tb.root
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
	ca.dof_blur_amount = 0.04
	camera.attributes = ca
	add_child(camera)
	camera.make_current()
	_build_shots()
	set_view("title", true)


## Dusk on the set: the course's own sky pushed toward golden hour, a low warm sun
## raking across the grid from the camera's right, a cooler sky fill and gentle haze.
## `dusk` (0..1) carries it from golden hour into twilight, the first stars coming
## out; the title lets it drift there slowly. Only this set's environment changes,
## never a track's own lighting.
func _build_environment(th: Dictionary) -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	var warm := Color(1.0, 0.72, 0.46)
	_golden = {
		"top": (th["sky_top"] as Color).lerp(Color(0.2, 0.3, 0.55), 0.35),
		"mid": (th["sky_mid"] as Color).lerp(Color(0.85, 0.72, 0.66), 0.35),
		"hor": (th["sky_horizon"] as Color).lerp(warm, 0.55),
		"sun": Color(1.0, 0.8, 0.58), "sun_e": float(th["sun_energy"]) * 0.92,
		"amb": float(th["ambient"]) * 0.78, "fog": (th["fog"] as Color).lerp(warm, 0.45), "stars": 0.0, "clouds": float(th["clouds"]),
	}
	_twilight = {
		"top": Color(0.05, 0.07, 0.19), "mid": Color(0.27, 0.24, 0.42), "hor": Color(0.98, 0.56, 0.36),
		"sun": Color(1.0, 0.6, 0.45), "sun_e": float(th["sun_energy"]) * 0.42,
		"amb": float(th["ambient"]) * 0.5, "fog": Color(0.55, 0.42, 0.5), "stars": 0.55, "clouds": float(th["clouds"]) * 0.6,
	}
	_sky_mat.set_shader_parameter("ground_color", th["sky_ground"])
	_sky_mat.set_shader_parameter("sun_tint", warm)
	_apply_sky(dusk)   # before make_environment: its grade only applies to a coloured sky
	# make_environment grades by Game.track_index; grade this set as its own course
	var keep := Game.track_index
	Game.track_index = SET_TRACK
	env = Game.make_environment(_sky_mat)
	Game.track_index = keep
	env.fog_density = th["fog_density"] * 1.25
	env.fog_sun_scatter = 0.45
	env.tonemap_exposure *= 0.97
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.6
	sun.light_specular = 0.45
	add_child(sun)
	var d_local := Vector3(-0.8, -0.2, 0.52).normalized()   # travelling from the right, low, slightly toward the camera
	var d := anchor.global_transform.basis * d_local
	sun.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), Vector3.ZERO)
	var fill := DirectionalLight3D.new()
	outdoor_fill = fill
	fill.light_color = Color(0.62, 0.72, 1.0)
	fill.light_energy = 0.22
	fill.light_specular = 0.0
	add_child(fill)
	fill.global_transform = Transform3D(Basis.looking_at(-d + Vector3.DOWN * 0.6, Vector3.UP), Vector3.ZERO)
	Game.apply_graphics(env, sun)
	# the front end stays light outside Ultra: no screen-space AO, a shorter shadow
	# reach, and the sky's light probe refreshed a little at a time as dusk drifts
	# (a full radiance re-bake on every dusk step caused hitches)
	if Game.graphics < 2:
		env.ssao_enabled = false
		sun.directional_shadow_max_distance = 55.0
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
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.76, 0.24, 1.0);
uniform float amount = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float pool = exp(-r * r * 3.2) * 0.5;
	float ring = exp(-pow((r - 0.8) * 22.0, 2.0)) * (0.75 + 0.25 * sin(a * 3.0 + TIME * 1.6));
	float dash = exp(-pow((r - 0.9) * 40.0, 2.0)) * step(0.5, fract(a * 4.0 / 3.14159 + TIME * 0.12));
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
	turntable.add_child(km)
	km.visible = false
	_cache[key] = km
	return km


## Put a racer (character dict, optionally with chassis/kart keys) on the set.
func show_racer(c: Dictionary, pop := true) -> void:
	var km := _kart_for(c)
	_last_paint = c.kart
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
	if not snap and view == _view and _move_u >= 1.0:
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
	course.visible = not indoor
	sun.visible = not indoor
	outdoor_fill.visible = not indoor
	ring.visible = not indoor
	var podium := view == "podium"
	steps.visible = podium
	turntable.visible = not podium
	if view == "title":
		_shot = 0
		_shot_t = 0.0
		if snap or was == "":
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


# ------------------------------------------------------------------ title flyover

func _road(i: int, lat: float, h: float) -> Vector3:
	var k := track.widx(i)
	return track.point_at(k, lat) + Vector3.UP * h


func _m(metres: float) -> int:
	return int(round(metres / _ds))


func _ease(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)


## The loop of title shots. Each returns [pos, look, fov, dof_far] for u in 0..1.
func _build_shots() -> void:
	_shots.clear()
	var hi := _hero_i
	var a := anchor
	# 1. hero: a slow arc around the parked kart, low, long lens
	_shots.append({"dur": 11.0, "fn": func(u: float) -> Array:
		var e := lerpf(u, _ease(u), 0.5)
		var ang := lerpf(PI - 0.95, PI - 0.38, e)
		var rad := lerpf(5.4, 4.6, e)
		var p := Vector3(sin(ang) * rad, lerpf(0.95, 1.3, e), cos(ang) * rad)
		return [a.to_global(p), a.to_global(Vector3(0.0, 0.62, -0.3)), 33.0, 7.5]})
	# 2. drone: high over the road beyond the line, drifting forward down the course
	var c0 := hi + _m(70.0)
	_shots.append({"dur": 10.0, "fn": func(u: float) -> Array:
		var i := c0 + int(_m(90.0) * u)
		var w := track.hw[track.widx(i)]
		return [_road(i, w * 0.25, lerpf(12.0, 15.0, u)), _road(i + _m(65.0), 0.0, 0.0), 46.0, 200.0]})
	# 3. low tracking along the outside of the tightest corner
	var best := 0
	var bc := 0.0
	for i in range(_m(160.0), track.n - _m(120.0), 4):
		var c := absf(track.curv[i])
		if c > bc:
			bc = c
			best = i
	var side := -1.0 if track.curv[best] > 0.0 else 1.0
	_shots.append({"dur": 9.0, "fn": func(u: float) -> Array:
		var i := best - _m(42.0) + int(_m(16.0) * u)
		var w := track.hw[track.widx(i)]
		return [_road(i, side * (w + 3.5), 1.5), _road(i + _m(26.0), -side * w * 0.2, 0.6), 38.0, 60.0]})
	# 4. wide reveal: high behind the grid, settling toward the start
	_shots.append({"dur": 9.5, "fn": func(u: float) -> Array:
		var e := _ease(u)
		var i := hi + _m(lerpf(-95.0, -70.0, e))
		var w := track.hw[track.widx(i)]
		return [_road(i, w * 0.6 + 6.0, lerpf(26.0, 19.0, e)), a.to_global(Vector3(0, 2.0, -30.0)), 44.0, 260.0]})


func _apply_shot(u: float) -> void:
	var r: Array = (_shots[_shot]["fn"] as Callable).call(u)
	_cam_pos = r[0]
	_cam_look = r[1]
	_fov = r[2]
	_dof_far = r[3]
	_dof_tr = r[3] * 1.4
	_move_u = 1.0
	_apply_cam()


func _title_camera(dt: float) -> void:
	var dur: float = _shots[_shot]["dur"]
	_shot_t += dt
	if not _cutting:
		var left := dur - _shot_t
		dip = maxf(dip, clampf(1.0 - left / 0.45, 0.0, 1.0)) if left < 0.45 else move_toward(dip, 0.0, dt / 0.6)
	if _shot_t >= dur:
		_shot = (_shot + 1) % _shots.size()
		_shot_t = 0.0
		dip = 1.0
	_apply_shot(clampf(_shot_t / _shots[_shot]["dur"], 0.0, 1.0))


func _apply_cam() -> void:
	# a slow hand-held drift on top of the framing, so the set never feels frozen
	var sway := Vector3(sin(_t * 0.31) * 0.05, sin(_t * 0.47 + 1.0) * 0.03, sin(_t * 0.23 + 2.0) * 0.04)
	if _view == "studio":
		sway = Vector3.UP * camera_lift
	camera.global_position = _cam_pos + sway
	camera.look_at(_cam_look if _view == "studio" else _cam_look + sway * 0.3, Vector3.UP)
	camera.fov = _fov - (zoom if _view == "studio" else 0.)
	var ca := camera.attributes as CameraAttributesPractical
	if ca:
		ca.dof_blur_far_distance = _dof_far
		ca.dof_blur_far_transition = _dof_tr


func _process(dt: float) -> void:
	_t += dt
	# on the title the light slowly goes from golden hour to twilight (about a minute);
	# the showroom screens keep enough light on the karts, easing back if it got late
	if _view == "title":
		dusk = minf(dusk + dt / 60.0, 1.0)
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
	# the kart: parked nose-down-the-road on the title, presented on the menus
	_present = maxf(_present - dt * 1.25, 0.0)
	var k := 1.0 - exp(-4.0 * dt)
	if _view == "title":
		spin = lerp_angle(spin, TITLE_YAW, k)
	elif spin_mode == "spin":
		spin = wrapf(spin + dt * 0.3, -PI, PI)
	elif spin_mode == "face":
		spin = lerp_angle(spin, FACE_YAW + sin(_t * 0.45) * 0.16, k)
	# a new racer turns in from the side, easing out (no bounce)
	var p := _present * _present * _present
	turntable.rotation.y = spin - p * 1.1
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
		current.animate(dt, _rev * _rev * 10.0, sin(_t * 1.1) * 0.25)
	for km in step_karts:
		km.animate(dt, 0.0, 0.0)
