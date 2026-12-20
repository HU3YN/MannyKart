extends SceneTree
## godot --headless --path . -s tools/tracks/race_day/check.gd
## Exercise the signal sequence independently of the track and AI checks.
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var game = root.get_node("Game")
	var arch = load("res://scripts/tracks/race_day/gantry.gd")
	for i in game.TRACK_NAMES.size():
		var course: Dictionary = game.track_def(i)
		var host := Node3D.new()
		root.add_child(host)
		var lights: Array[MeshInstance3D] = []
		var width: float = course.control[0].w + TrackData.SHOULDER + 1.2
		game.graphics = i % 3
		arch.install(host, width, course.theme, course.seed, lights, true)
		_check(lights.size() == 5, course.name + " signal count")
		_check(is_equal_approx(host.scale.x * 15.2, width), course.name + " span")
		var canopy := host.find_children("*", "MeshInstance3D", true, false)
		_check(canopy.size() == 7, course.name + " canopy, flags and five signals")
		var stream = host.get_node_or_null("Streamers")
		if game.graphics == 0:
			_check(stream == null, "No particles on Low")
		else:
			_check(stream != null, "Streamers present on High and Ultra")
			if stream:
				lights[4].material_override = U.emissive(Color(1.,.12,.1),6.)
				stream._process(1.)
				_check(not stream.visible, "Red must not trigger paper")
				lights[4].material_override = U.emissive(Color(.2,1.,.35),6.)
				stream._process(.1)
				_check(stream.visible, "Green releases paper")
				stream._process(3.3)
				_check(stream.is_queued_for_deletion(), "Burst cleans itself up")
		host.free()
	print("Race day: %d grids, %d failure(s)" % [game.TRACK_NAMES.size(),failures])
	quit(1 if failures else 0)
