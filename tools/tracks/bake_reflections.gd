extends SceneTree
## Bake from a square viewport, using the same camera and sky as a live race.
## godot --resolution 448x448 --rendering-method gl_compatibility --disable-render-loop --fixed-fps 30 -s tools/tracks/bake_reflections.gd
const DEST := "res://assets/tracks/reflections/"
const STATIONS := {
	"lagoon": [0, 312], "mesa": [1, 168], "alpine": [2, 150],
	"city": [26, 116], "bay": [32, 116], "moon": [33, 200],
}
const W := 1024
const H := 384

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	var game := root.get_node("Game")
	game.autotest = true
	Engine.set_meta(&"baking_reflections", true)
	game.mode = "time_trial"
	game.graphics = 1
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	# Optional district names allow one changed course to be rebaked alone.
	var requested := OS.get_cmdline_user_args()
	for district in STATIONS:
		if not requested.is_empty() and district not in requested:
			continue
		var station: Array = STATIONS[district]
		game.track_index = station[0]
		seed(42)
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var race := current_scene
		while race.state != "race":
			await process_frame
		race.hud.hide()
		for kart in race.karts:
			kart.hide()
		var cam: Camera3D = race.camera
		for effect in cam.get_children():
			if effect is VisualInstance3D:
				effect.hide()
		cam.global_position = race.track.pts[station[1]] + Vector3.UP * 1.5
		cam.fov = 90.
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var faces: Array[Image] = []
		var frames: Array[Basis] = []
		for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			var vertical := Vector3.FORWARD if axis == Vector3.UP else Vector3.UP
			for sign_dir in [1, -1]:
				cam.global_basis = Basis.looking_at(axis * sign_dir, vertical)
				cam.force_update_transform()
				cam.reset_physics_interpolation()
				RenderingServer.camera_set_transform(cam.get_camera_rid(), cam.global_transform)
				frames.append(cam.global_basis.transposed())
				RenderingServer.force_draw()
				var face := root.get_texture().get_image()
				if face.get_height() != face.get_width():
					printerr("Square viewport required")
					quit(1)
					return
				faces.append(face)
		var pano := project(faces, frames)
		if pano.save_webp(DEST + district + ".webp", true, .95) != OK:
			quit(1)
			return
		print("Baked ", district)
	quit()

# Equal-area cylindrical map. Half the texels fall within 30 degrees
# of the horizon where most of the reflected scenery is visible.
func project(faces: Array[Image], frames: Array[Basis]) -> Image:
	var result := Image.create(W, H, false, Image.FORMAT_RGB8)
	var size := faces[0].get_width()
	for y in H:
		var altitude := 1. - 2. * (y + .5) / H
		var radius := sqrt(1. - altitude * altitude)
		for x in W:
			var angle := TAU * (x + .5) / W
			var ray := Vector3(sin(angle) * radius, altitude, cos(angle) * radius)
			var axis := ray.abs().max_axis_index()
			var index := 2 * axis + int(ray[axis] < 0.)
			var local := frames[index] * ray
			var uv := Vector2(local.x, -local.y) / -local.z
			var pixel := Vector2i((uv * .5 + Vector2.ONE * .5) * size).clampi(0, size - 1)
			result.set_pixel(x, y, faces[index].get_pixelv(pixel))
	return result
