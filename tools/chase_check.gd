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
		game.graphics = 0 if id == "sport" else 1
		change_scene_to_file("res://scenes/race.tscn")
		await scene_changed
		var race = current_scene
		while race.state == "loading":
			await process_frame
		race.set_process(false)
		race.state = "race"
		var kart = race.player
		var paint: ShaderMaterial = kart.model._kmat
		var probe: Texture2D = paint.get_shader_parameter("horizon_map")
		var enabled: bool = game.graphics > 0
		if (probe != null) != enabled or paint.get_shader_parameter("course_reflections") != enabled:
			push_error("Wrong reflection tier on %s" % id)
			failures += 1
		if probe and not probe.resource_path.ends_with("/bay.webp"):
			push_error("Incorrect district on %s" % id)
			failures += 1
		for speed in [0.,26.,0.]:
			kart.model.animate(1./60.,speed,0.)
			if paint.get_shader_parameter("rolling") != float(speed > 0.):
				push_error("Wheel shutter failed at %s m/s" % speed)
				failures += 1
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
				var driver_head: Node3D = kart.model.head
				if kart.model.driver_rig:
					driver_head = kart.model.driver_rig.find_child("Head",true,false)
				var projected: Vector2 = race.camera.unproject_position(driver_head.global_position)
				var ok: bool = delta.dot(kart.heading) * (1. if back else -1.) > 2.
				ok = ok and root.get_visible_rect().has_point(projected)
				ok = ok and absf(race.camera.fov - (44. if back else fov)) < .05
				if not back:
					# A visible head alone does not guarantee a usable chase view.
					# Check both rear contact patches (one for a bike) and
					# reserve space above the driver for the next group of items.
					var viewport := root.get_visible_rect()
					# Measure against the road plane on slopes, independent of FOV.
					ok = ok and -delta.dot(kart.heading) > 4.4 and delta.dot(kart.ground_up) > 2.15
					ok = ok and projected.y > viewport.size.y * .32
					for point in kart.model.rear_wheel_points:
						var tyre: Vector2 = race.camera.unproject_position(point.global_position)
						ok = ok and viewport.has_point(tyre) and tyre.y > projected.y
						ok = ok and tyre.y < viewport.size.y * .97
				if not ok:
					push_error("%s at %d, reverse %s, head %s" % [id, i, back, projected])
					failures += 1
		# Reproduce the full update order. A passing driver's head and shield
		# must not cover the lens, then must return once clear of the camera.
		for rival in race.karts:
			if rival == kart:
				continue
			var start: Vector3 = rival.global_position
			rival.shield_time = 1.
			for in_view in [false, true]:
				rival.global_position = race.camera.global_position + Vector3.DOWN*(4. if in_view else 1.2)
				race._hide_near_camera()
				rival._update_transform(1./30.)
				if rival.model.visible != in_view or rival.shield_mesh.visible != in_view:
					push_error("Rival or shield occlusion on %s" % id)
					failures += 1
			var lens: Vector3 = race.camera.global_position
			var axis: Vector3 = (kart.global_position - lens).slide(Vector3.UP).normalized()
			rival.fly = ["glide",332,180,18]
			for offset in [0., 4.]:
				rival.global_position = lens + axis * 1.6 + Vector3.DOWN * 2.6 + axis.cross(Vector3.UP) * offset
				race._hide_near_camera()
				rival._update_transform(1./30.)
				if rival.model.visible != (offset > 0.) or rival.shield_mesh.visible != (offset > 0.):
					push_error("Glider occlusion on %s" % id)
					failures += 1
			rival.fly = []
			rival.global_position = start
			rival.shield_time = 0.
			break
		# Check wheel contact independently from the chassis suspension.
		var contact: MeshInstance3D = kart.model._contact
		if contact == null:
			push_error("Missing ground contact for %s" % id)
			failures += 1
		else:
			for phase in ["road","hop","glide","land"]:
				kart.grounded = phase != "hop"
				kart.fly = ["glide",332,180,18] if phase == "glide" else []
				kart.model.rotation = Vector3(.12,.32,-.09)
				kart.model.position.y = .08
				kart.model.animate(1./60.,12.,.1)
				var road_frame: Transform3D = kart.model.transform * contact.transform
				var touching: bool = phase in ["road","land"]
				if contact.visible != touching or (touching and (road_frame.basis.y.dot(Vector3.UP)<.999 or absf(road_frame.origin.y-.031)>.001)):
					push_error("Incorrect wheel contact during %s on %s" % [phase,id])
					failures += 1
			kart.fly = []
		game.autotest = true
	print("Chase and look back, 24 view and 12 tire contact checks, %d failure(s)" % failures)
	quit(int(failures > 0))
