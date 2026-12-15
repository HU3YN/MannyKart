extends Node3D
## Course-only camera. The public race and its track indices are never loaded.
const Proposal = preload("res://scripts/tracks/horizons/builder.gd")
const Sections = preload("res://scripts/tracks/horizons/sections.gd")
var slot := 12
var course: Node3D
var line: TrackData
var data: Dictionary
var camera: Camera3D
var distance := 0.0
var playing := true
var gallery := ""
var selected := -1
var slots: Array = range(TracksExtra.HORIZONS_COUNT)

func _ready() -> void:
	var crossing := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--slot="):
			slot = int(arg.get_slice("=",1))
			if not arg.get_slice("=",1).is_valid_int() or slot not in range(TracksExtra.HORIZONS_COUNT):
				push_error("Expected --slot=0 through --slot=23")
				get_tree().quit(1)
				return
		elif arg.begins_with("--crossing="):
			crossing = int(arg.get_slice("=",1))
			if not arg.get_slice("=",1).is_valid_int() or crossing < 1:
				push_error("Crossings start at 1 in the route guide")
				get_tree().quit(1)
				return
		elif arg == "--paused":
			playing = false
		elif arg.begins_with("--slots="):
			slots.clear()
			for value in arg.trim_prefix("--slots=").split(","):
				if value.is_valid_int() and int(value) in range(TracksExtra.HORIZONS_COUNT):
					slots.append(int(value))
		elif arg.begins_with("--gallery="):
			gallery = arg.trim_prefix("--gallery=")
	camera = Camera3D.new()
	camera.far = 4000
	camera.fov = 65
	add_child(camera)
	if gallery.is_empty():
		_show_course(slot)
		if crossing > data.crossings.size():
			push_error("%s has only %d crossing(s)" % [data.name, data.crossings.size()])
			get_tree().quit(1)
			return
		if crossing:
			_select(crossing - 1)
	else:
		_capture.call_deferred()

func _show_course(i: int) -> void:
	if course:
		course.free()
	slot = posmod(i, TracksExtra.HORIZONS_COUNT)
	data = TracksExtra.horizons_proposal(slot)
	line = TrackData.new()
	line.build(data.control)
	distance = 0.
	selected = -1
	course = Node3D.new()
	add_child(course)
	_light(data.theme)
	Proposal.new().build(course,line,data)
	_view(0.)

# The route guide numbers crossings from 1. Keep the selected array index for
# revisiting the same entry and exit even after the camera passes the landing.
func _select(index: int) -> void:
	selected = posmod(index, data.crossings.size())
	var span: Array = data.crossings[selected]
	print("Horizons %02d %s / %d %s / %d to %d m" % [
		slot, data.name, selected + 1, span[0], span[1], span[1] + span[2]])
	_view(span[1] - 45.0)

func _seek(at: float) -> void:
	playing = false
	_view(at)

func _light(th: Dictionary) -> void:
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://shaders/sky.gdshader")
	for key in ["top","mid","horizon","ground"]:
		sky.set_shader_parameter(key+"_color", th["sky_"+key])
	sky.set_shader_parameter("sun_tint",th.sun_tint)
	sky.set_shader_parameter("cloud_cover",th.clouds)
	sky.set_shader_parameter("stars",th.stars)
	var env := Game.make_environment(sky)
	env.fog_light_color = th.fog
	env.fog_density = th.fog_density
	env.ambient_light_energy = th.ambient
	env.adjustment_color_correction = Themes.grade_lut(th.get("grade",{}))
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.light_energy = th.sun_energy
	sun.light_color = th.sun_color
	sun.rotation_degrees = th.sun_rot
	course.add_child(sun)
	Game.apply_graphics(env,sun)

func _point(at: float) -> Vector3:
	var i := line.widx(floori(at))
	var p := line.pts[i].lerp(line.pts[line.widx(i+1)],at-floorf(at))
	for span in data.crossings:
		if span[0]!="dive" and at>=span[1] and at<span[1]+span[2]:
			p.y += Sections.height(span,(at-span[1])/span[2])
	return p

func _view(at: float) -> void:
	distance = fposmod(at,line.n)
	var i := floori(distance)
	var th: Dictionary = data.theme
	var wet := 0.
	for span in data.crossings:
		if span[0]=="dive":
			wet = maxf(wet,smoothstep(3.,6.,Sections.depth(span,distance)))
	camera.environment.fog_light_color = (th.fog as Color).lerp(Color("0887ad"),wet)
	camera.environment.fog_density = lerpf(th.fog_density,.024,wet)
	camera.position = _point(distance)+Vector3.UP*4.3+line.right[i]*1.3
	camera.look_at(_point(distance+19.)+Vector3.UP*3.25)
	if gallery.is_empty():
		var focus := "Space  Select crossing"
		if selected >= 0:
			var s: Array = data.crossings[selected]
			focus = "%d  %s  %d–%d m" % [selected + 1, s[0].capitalize(), s[1], s[1]+s[2]]
		get_window().title = "Horizons %02d   %s   |   %s   |   %d m   |   %s" % [
			slot, data.name, focus, i, "P  Pause" if playing else "P  Play"]

func _process(dt: float) -> void:
	if gallery.is_empty() and playing:
		_view(distance+minf(dt,.1)*28.)

func _unhandled_key_input(event: InputEvent) -> void:
	if not gallery.is_empty() or not event.is_pressed() or event.is_echo() or not event is InputEventKey:
		return
	match event.keycode:
		KEY_LEFT: _show_course(slot-1)
		KEY_RIGHT: _show_course(slot+1)
		KEY_P:
			playing = not playing
			_view(distance)
		KEY_SPACE: _select(selected + 1)
		KEY_HOME, KEY_END:
			if selected < 0:
				_select(0)
			var s: Array = data.crossings[selected]
			_seek(s[1] if event.keycode == KEY_HOME else s[1] + s[2])
		KEY_UP, KEY_DOWN:
			var step := 10 if event.shift_pressed else 1
			_seek(floori(distance) + (step if event.keycode == KEY_UP else -step))
		KEY_ESCAPE: get_tree().quit()

func _capture() -> void:
	if DirAccess.make_dir_recursive_absolute(gallery)!=OK:
		push_error("Could not create gallery")
		get_tree().quit(1)
		return
	for i in slots:
		_show_course(i)
		_view(42.)
		await _save("%02d-start" % i)
		for j in data.crossings.size():
			var s: Array = data.crossings[j]
			var at: float = s[1]+s[2]*.37
			if s[0]=="cannon": at = s[1]-58.
			_view(at)
			await _save("%02d-%d-%s" % [i,j,s[0]])
		print("Rendered ",data.name)
	get_tree().quit()

func _save(label: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_jpg(gallery.path_join(label+".jpg"),.94)!=OK:
		push_error("Could not save "+label)
		get_tree().quit(1)
