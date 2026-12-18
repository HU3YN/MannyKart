extends "res://tools/tracks/horizons_preview.gd"
## Preview on an unmodified checkout. No registration in Game or TracksExtra.
const World = preload("res://scripts/tracks/starway/builder.gd")
const Route = preload("res://scripts/tracks/starway/route.gd")
const Light = preload("res://scripts/tracks/starway/light.gd")
var sun: DirectionalLight3D

func _show_course(_i:int) -> void:
	if course: course.free()
	data = Route.course()
	line = TrackData.new()
	line.build(data.control)
	course = Node3D.new()
	add_child(course)
	_light(data.theme)
	sun = course.get_child(0)
	sun.shadow_enabled = true
	camera.environment.adjustment_color_correction = null
	World.new().build(course,line,data)
	selected = -1
	_view(0.)

func _view(at:float) -> void:
	super(at)
	Light.grade(camera.environment,sun,camera.position)

func _capture() -> void:
	if DirAccess.make_dir_recursive_absolute(gallery)!=OK:
		get_tree().quit(1)
		return
	_show_course(0)
	for at in [35,132,321,739,970,1158,1494,1610,1712,1897,2130]:
		_view(float(at))
		for frame in 2: await get_tree().process_frame
		await _save("rally-%04d" % at)
	get_tree().quit()
