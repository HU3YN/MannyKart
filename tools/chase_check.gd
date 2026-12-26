extends SceneTree
## Run with godot --headless --fixed-fps 30 -s tools/chase_check.gd
## Exercise reverse view through the same action used by a controller.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = root.get_node("Game")
	game.mode = "single"
	game.track_index = 32
	game.player_character = 28
	game.autotest = true
	var failures := 0
	for id in ["mistral", "sport", "titan"]:
		game.kart_chassis = id
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var race = current_scene
		while race.state == "loading":
			await process_frame
		race.set_process(false)
		race.state = "race"
		var kart = race.player
		game.autotest = false
		for i in [0, 244, 628, 1602]:
			kart.place_at(i, 0. if i < 500 else 7.)
			kart.fspeed = kart.top_base
			kart.vel = kart.heading * kart.fspeed
			kart._update_transform(1./30.)
			race._snap_camera()
			for step in 30:
				race._update_camera(1./30.)
			var fov: float = race.camera.fov
			for back in [true, false]:
				if back:
					Input.action_press("look_back")
				else:
					Input.action_release("look_back")
				race._update_camera(1./30.)
				var delta: Vector3 = race.camera.global_position - kart.position
				var projected: Vector2 = race.camera.unproject_position(kart.model.head.global_position)
				var ok: bool = delta.dot(kart.heading) * (1. if back else -1.) > 2.
				ok = ok and root.get_visible_rect().has_point(projected)
				ok = ok and absf(race.camera.fov - (44. if back else fov)) < .05
				if not ok:
					push_error("%s at %d, reverse %s, head %s" % [id, i, back, projected])
					failures += 1
		game.autotest = true
	print("Chase and look back, 24 checks, %d failure(s)" % failures)
	quit(int(failures > 0))
