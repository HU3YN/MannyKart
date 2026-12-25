extends SceneTree
## Recreate the course photography, one or more IDs at a time.
## godot --path . --resolution 1280x720 --fixed-fps 30 -s tools/tracks/cover_stills.gd -- /tmp/covers 28 29 30 31
## The output is for review. Copy approved JPGs into assets/ui/tracks/ and reimport.

# For Horizons, 0 is the starting straight and positive numbers are crossing
# indices starting at one. Other courses use a fixed camera location below.
const ANGLE := {
	4: 0, 5: 1, 6: 1, 7: 0, 8: 1, 9: 0, 10: 0, 11: 0,
	12: 1, 13: 2, 14: 0, 15: 0, 16: 2, 17: 2, 18: 1, 19: 3,
	20: 0, 21: 1, 22: 1, 23: 0,
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game = root.get_node("Game")
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Specify a writable absolute output directory followed by track IDs.")
		quit(1)
		return
	game.mode = "time_trial"
	for value in args.slice(1):
		var id := int(value)
		if not value.is_valid_int() or id < 0 or id >= game.TRACK_NAMES.size():
			push_error("Unknown track ID " + value)
			quit(1)
			return
		seed(199)
		game.track_index = id
		var stage = load("res://tools/tracks/cover_stage.gd").new()
		root.add_child(stage)
		var camera: Camera3D = stage.camera
		if id == game.FREE_DRIVE_TRACK:
			var star: Vector3 = stage.markers[1].global_position
			camera.position = star + Vector3(6, 2, 10)
			camera.look_at(star + Vector3.UP)
			camera.fov = 56
		else:
			var shot := _shot(id, stage.def)
			var n: int = stage.track.widx(int(shot[0]))
			camera.position = stage.track.point_at(n, 1.2) + Vector3.UP * shot[1]
			camera.look_at(camera.position + stage.track.fwd[n] * shot[2] + Vector3.UP * shot[3])
			camera.fov = shot[4]
		if stage.def.get("starway", false):
			stage._grade_light(camera.position)
		await process_frame
		await RenderingServer.frame_post_draw
		var path := args[0].path_join("track_%d.jpg" % id)
		var result := root.get_texture().get_image().save_jpg(path, 0.961)
		stage.free()
		if result != OK:
			push_error("Cannot write " + path)
			quit(1)
			return
		print("Saved ", path)
	quit()

# Distance on road, camera height, look-ahead, vertical aim and field of view.
func _shot(id: int, course: Dictionary) -> Array:
	match id:
		0: return [-28, 3.8, 34, 2.5, 60]
		28: return [1000, 26, 40, 5, 66]
		30: return [56, 5, 40, 3, 61]
		31: return [1070, 6, 48, 3, 60]
		32: return [-33, 3.5, 36, 3.6, 46]
		33: return [64, 4.5, 45, 7, 61]
	var angle: int = ANGLE.get(id, 0)
	if angle == 0:
		return [57, 5.6, 44, 1, 59]
	var span: Array = course.crossings[angle - 1]
	match span[0]:
		"dive": return [span[1] + span[2] * 0.4, 3.8, 35, 1, 67]
		"cannon": return [span[1] - 59, 5, 53, 1, 62]
	return [span[1] + span[2] * 0.38, span[3] + 3, 38, -1, 64]
