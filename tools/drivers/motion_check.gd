extends SceneTree
## godot --headless --path . -s tools/drivers/motion_check.gd
## One steering pulse at three update rates. Sample at the same elapsed times.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := root.get_node("Game")
	var count := 0
	var peak := 0.
	for info in game.CHARACTERS:
		if not ResourceLoader.exists("res://assets/drivers/%s/driver.tscn" % KartModel.driver_key(info.name)):
			continue
		var reference := _pulse(info,120)
		for fps in [30,60]:
			var sample := _pulse(info,fps)
			for i in reference.size():
				var delta := reference[i].distance_to(sample[i])
				peak = maxf(peak,delta)
				if delta > .015 or not sample[i].is_finite():
					push_error("Pose mismatch %s at %d fps on sample %d" % [info.name,fps,i])
					failures += 1
		count += 1
	print("motion_check: %d rigs, max pose difference %.5f, %d failure(s)" % [count,peak,failures])
	quit(1 if failures or count == 0 else 0)


func _pulse(info: Dictionary, fps: int) -> Array[Vector3]:
	var kart := KartModel.new()
	root.add_child(kart)
	kart.build(info.duplicate())
	var rig = kart.driver_rig
	var poses: Array[Vector3] = []
	var step := fps / 10
	var blink_seen := false
	for i in fps*4:
		kart.animate(1./fps,28.,1. if i < fps else 0.)
		if i == step-1 and not (rig.gaze > rig.lean and rig.lean > rig.drag and rig.drag > 0.):
			push_error("Incorrect turn-in sequence on " + info.name)
			failures += 1
		blink_seen = blink_seen or rig.eyes.scale.y < .2
		if (i+1)%step == 0:
			poses.append(rig.eyes.scale)
			poses.append(rig.head.rotation)
			poses.append(rig.jacket.rotation)
			for part in rig.soft:
				poses.append(part.rotation)
	if not blink_seen:
		push_error("No blink on " + info.name)
		failures += 1
	kart.free()
	return poses
