class_name MenuStage
extends Node3D
## The 3D set behind the menus: a racer on a spinning podium in front of
## rolling hills, a winners' podium for the cup ceremony, and a camera that
## glides between framings for each screen.

const VIEWS := {
	"title": {"pos": Vector3(0.0, 2.0, 9.4), "look": Vector3(0.0, 1.65, 0.0)},
	"side": {"pos": Vector3(-2.5, 2.3, 8.2), "look": Vector3(-2.5, 1.0, 0.0)},
	"sky": {"pos": Vector3(0.0, 2.6, 9.0), "look": Vector3(0.0, 4.5, -40.0)},
	"podium": {"pos": Vector3(0.0, 3.3, 12.5), "look": Vector3(0.0, 1.2, 0.0)},
}

var camera: Camera3D
var turntable: Node3D
var round_podium: Node3D
var steps: Node3D
var current: KartModel
var step_karts: Array[KartModel] = []
var spin := 0.0
var _cache: Dictionary = {}
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _tgt_pos := Vector3.ZERO
var _tgt_look := Vector3.ZERO
var _t := 0.0
var _hop := 0.0
var _from_pos := Vector3.ZERO
var _from_look := Vector3.ZERO
var _move_u := 1.0
var _move_dur := 1.0
var _view := "title"
var _flourish := 0.0     # extra turntable spin when a new racer is presented
var _rev := 0.0          # fake wheel speed for a little engine blip
var _land := 0.0         # squash when the hop lands
const FACE_YAW := PI - 0.6  # three-quarter front view, nose towards the menu cards


func build() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var env := Game.make_environment(sky_mat)
	env.fog_enabled = false
	env.tonemap_exposure = 0.9
	env.glow_intensity = 0.35
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.5
	add_child(sun)
	Game.apply_graphics(env, sun)
	sun.directional_shadow_max_distance = 60.0
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 160, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(1.0, 0.85, 0.7)
	add_child(rim)
	round_podium = Node3D.new()
	add_child(round_podium)
	round_podium.add_child(U.mesh_node(U.cyl(3.2, 3.4, 0.5, 48), U.mat(Color(0.16, 0.36, 0.82), 0.35, 0.05, 0.8), Vector3(0, -0.25, 0)))
	round_podium.add_child(U.mesh_node(U.torus(3.28, 3.48), U.emissive(Color(0.3, 0.9, 1.0), 1.6), Vector3(0, 0.0, 0), Vector3.ZERO, Vector3(1, 0.5, 1)))
	round_podium.add_child(U.mesh_node(U.cyl(2.2, 2.2, 0.04, 40), U.mat(Color(1.0, 0.82, 0.25), 0.3, 0.2, 0.8), Vector3(0, 0.0, 0)))
	add_child(U.mesh_node(U.cyl(160, 160, 0.2, 96), U.mat(Color(0.42, 0.78, 0.36), 0.9), Vector3(0, -0.6, 0)))
	_build_backdrop()
	_build_steps()
	turntable = Node3D.new()
	add_child(turntable)
	camera = Camera3D.new()
	camera.fov = 40
	camera.attributes = Game.make_camera_attributes(16.0, 20.0)
	add_child(camera)
	camera.make_current()
	set_view("title", true)


## Rolling hills, trees and a few flags behind the podium.
func _build_backdrop() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var greens := [Color(0.36, 0.72, 0.3), Color(0.45, 0.8, 0.34), Color(0.3, 0.64, 0.32)]
	var hill_mat := U.vcol_mat(0.85)
	for i in 16:
		var a := lerpf(-2.7, -0.45, float(i) / 15.0) + rng.randf_range(-0.08, 0.08)
		var d := rng.randf_range(55.0, 85.0)
		var r := rng.randf_range(14.0, 26.0)
		var m := U.lumpy_sphere(r, r * 0.12, 100 + i, 14, 9, greens[i % 3], false)
		add_child(U.mesh_node(m, hill_mat, Vector3(cos(a) * d, -r * 0.55, sin(a) * d), Vector3(0, rng.randf() * TAU, 0), Vector3(1.6, rng.randf_range(0.55, 0.9), 1.3)))
	var trunk := U.mat(Color(0.5, 0.33, 0.2), 0.8)
	var leaf_mat := U.vcol_mat(0.6)
	for i in 22:
		var a := rng.randf_range(-2.7, -0.45)
		var d := rng.randf_range(16.0, 42.0)
		var tr := Node3D.new()
		tr.position = Vector3(cos(a) * d, -0.5, sin(a) * d)
		tr.scale = Vector3.ONE * rng.randf_range(0.8, 1.5)
		add_child(tr)
		tr.add_child(U.mesh_node(U.cyl(0.18, 0.28, 2.4, 10), trunk, Vector3(0, 1.2, 0)))
		for j in 3:
			var col: Color = greens[(i + j) % 3].lightened(0.05 * j)
			var c := U.lumpy_sphere(1.3 - j * 0.25, 0.25, i * 10 + j, 12, 8, col, true)
			tr.add_child(U.mesh_node(c, leaf_mat, Vector3(rng.randf_range(-0.3, 0.3), 2.8 + j * 0.85, rng.randf_range(-0.3, 0.3))))
	# bunting poles either side
	var pole := U.mat(Color(0.95, 0.95, 0.98), 0.4)
	var flag_cols := [Color(1.0, 0.3, 0.3), Color(1.0, 0.82, 0.2), Color(0.2, 0.6, 1.0), Color(0.3, 0.9, 0.5)]
	for sx: float in [-1.0, 1.0]:
		for k in 3:
			var p := Vector3(sx * (9.0 + k * 3.5), 0, -6.0 - k * 4.0)
			add_child(U.mesh_node(U.cyl(0.08, 0.1, 5.0, 8), pole, p + Vector3(0, 2.0, 0)))
			var f := U.mesh_node(U.box(Vector3(1.4, 0.8, 0.05)), U.mat(flag_cols[(k + (1 if sx > 0 else 0)) % 4], 0.5), p + Vector3(sx * -0.75, 4.0, 0))
			f.set_meta("flag", k)
			add_child(f)


func _build_steps() -> void:
	steps = Node3D.new()
	steps.visible = false
	add_child(steps)
	var defs := [[0.0, 1.5, MenuUI.PLACE_COLS[0], "1"], [-3.3, 1.0, MenuUI.PLACE_COLS[1], "2"], [3.3, 0.6, MenuUI.PLACE_COLS[2], "3"]]
	for d in defs:
		var x: float = d[0]
		var h: float = d[1]
		var col: Color = d[2]
		steps.add_child(U.mesh_node(U.box(Vector3(3.2, h, 3.0)), U.mat(Color(0.96, 0.97, 1.0), 0.35, 0.0, 0.6), Vector3(x, h * 0.5 - 0.5, 0)))
		steps.add_child(U.mesh_node(U.box(Vector3(3.3, 0.16, 3.1)), U.mat(col, 0.25, 0.4, 1.0), Vector3(x, h - 0.5, 0)))
		var l := Label3D.new()
		l.text = d[3]
		l.font = MenuUI.TITLE_FONT
		l.font_size = 220
		l.pixel_size = 0.0045 * minf(1.0, h / 1.1)
		l.modulate = col
		l.outline_size = 36
		l.outline_modulate = MenuUI.INK
		l.position = Vector3(x, h * 0.5 - 0.5, 1.52)
		steps.add_child(l)


func _kart_for(c: Dictionary) -> KartModel:
	var key := "%s|%s|%s" % [c["name"], c.get("chassis", c["weight"]), (c["kart"] as Color).to_html()]
	if _cache.has(key):
		return _cache[key]
	var km := KartModel.new()
	km.build(c)
	turntable.add_child(km)
	km.visible = false
	_cache[key] = km
	return km


## Put a racer (character dict, optionally with chassis/kart keys) on the turntable.
func show_racer(c: Dictionary, pop := true) -> void:
	var km := _kart_for(c)
	if km == current:
		return
	if current:
		current.visible = false
	current = km
	km.visible = true
	if pop:
		km.scale = Vector3.ONE * 0.55
		var tw := create_tween()
		tw.tween_property(km, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_hop = 1.0
		_flourish = 1.0
		_rev = 1.0
		if _view != "title":
			spin = wrapf(spin, FACE_YAW - PI, FACE_YAW + PI) - TAU  # one showy turn, settling to face us
		if km.has_method("react"):
			km.call("react", "happy", 1.0)


## Build (and hide) the karts for these racers ahead of time, so picking them later
## is instant. Returns after building one, so a loading screen can show progress.
func prebuild(c: Dictionary) -> void:
	_kart_for(c)


func set_view(view: String, snap := false) -> void:
	var v: Dictionary = VIEWS.get(view, VIEWS["side"])
	if not snap and view == _view and _move_u >= 1.0:
		return
	if _view == "title" and view != "title":
		spin = wrapf(spin, FACE_YAW - PI, FACE_YAW + PI)
	_view = view
	_tgt_pos = v["pos"]
	_tgt_look = v["look"]
	_from_pos = _cam_pos
	_from_look = _cam_look
	_move_u = 0.0
	_move_dur = clampf(0.55 + _from_pos.distance_to(_tgt_pos) * 0.09 + _from_look.distance_to(_tgt_look) * 0.012, 0.6, 1.3)
	if snap:
		_cam_pos = _tgt_pos
		_cam_look = _tgt_look
		_move_u = 1.0
		_apply_cam()
	var podium := view == "podium"
	steps.visible = podium
	round_podium.visible = not podium
	turntable.visible = not podium and view != "sky"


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
		km.position = Vector3(xs[i], hs[i] - 0.42, -0.1)
		km.rotation.y = PI + [0.0, 0.45, -0.45][i]
		km.scale = Vector3.ONE * 0.01
		var tw := create_tween()
		tw.tween_interval(0.5 + i * 0.35)
		tw.tween_property(km, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if km.has_method("react"):
			tw.tween_callback(km.call.bind("react", "cheer" if i == 0 else "happy", 1.0))
		step_karts.append(km)


func step_top(i: int) -> Vector3:
	var xs := [0.0, -3.3, 3.3]
	var hs := [1.5, 1.0, 0.6]
	return Vector3(xs[i], hs[i] + 1.85, 0)


func _apply_cam() -> void:
	# a slow hand-held drift on top of the framing, so the set never feels frozen
	var sway := Vector3(sin(_t * 0.37) * 0.07, sin(_t * 0.53 + 1.0) * 0.04, sin(_t * 0.29 + 2.0) * 0.05)
	if _view == "title":
		sway += Vector3(sin(_t * 0.21) * 0.45, 0.0, 0.0)
	camera.position = _cam_pos + sway
	camera.look_at(_cam_look + sway * 0.3, Vector3.UP)


func _process(dt: float) -> void:
	_t += dt
	if _move_u < 1.0:
		# eased glide (smootherstep) with a gentle crane lift in the middle
		_move_u = minf(_move_u + dt / _move_dur, 1.0)
		var u := _move_u
		var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
		var lift := sin(u * PI) * clampf(_from_pos.distance_to(_tgt_pos) * 0.12, 0.0, 0.8)
		_cam_pos = _from_pos.lerp(_tgt_pos, e) + Vector3.UP * lift
		_cam_look = _from_look.lerp(_tgt_look, e)
	else:
		_cam_pos = _tgt_pos
		_cam_look = _tgt_look
	_apply_cam()
	# the turntable turns slowly; a new racer gets a quick showy spin that settles
	_flourish = maxf(_flourish - dt * 1.3, 0.0)
	if _view == "title":
		spin += dt * (0.5 + 5.5 * _flourish * _flourish)
	else:
		# on the select screens the racer faces us and sways gently
		var tgt := FACE_YAW + sin(_t * 0.7) * 0.32
		spin = lerpf(spin, tgt, 1.0 - exp(-3.2 * dt))
	turntable.rotation.y = spin
	var was := _hop
	_hop = maxf(_hop - dt * 2.4, 0.0)
	if was > 0.0 and _hop == 0.0:
		_land = 1.0
	_land = maxf(_land - dt * 4.0, 0.0)
	var sq := sin(_land * PI) * 0.09
	turntable.position.y = sin(_hop * PI) * 0.42
	turntable.scale = Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
	_rev = maxf(_rev - dt * 1.4, 0.0)
	if current:
		current.animate(dt, _rev * _rev * 14.0, sin(_t * 1.3) * 0.4 + sin(_t * 9.0) * 0.5 * _rev)
	for km in step_karts:
		km.animate(dt, 0.0, 0.0)
	for c in get_children():
		if c.has_meta("flag"):
			c.rotation.y = sin(_t * 2.0 + float(c.get_meta("flag"))) * 0.25
