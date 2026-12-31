extends SceneTree
## Run with godot --headless --path . -s tools/drivers/fit_check.gd.
## Exercise actual wheel movement on every chassis in showroom mode.
const RUNS := 500


func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var game := root.get_node("Game")
	var failures := 0
	for driver: Dictionary in game.CHARACTERS:
		for variant: Dictionary in game.CHASSIS:
			var info := driver.duplicate()
			info.chassis = variant.id
			if not _test(info):
				failures += 1
	print("fit_check: %d failure(s)" % failures)
	quit(1 if failures else 0)

func _test(info: Dictionary) -> bool:
	var kart := KartModel.new()
	root.add_child(kart)
	kart.build(info)
	var rig := kart.driver_rig
	if not rig or kart.driver.visible:
		push_error("Missing replacement for " + info.name)
		kart.free()
		return false
	if info.name == "Boo Neutral":
		var handless := not rig.has_node("Wob_PalmL") and not rig.has_node("Wob_PalmR")
		var low := INF
		var high := -INF
		for j in 120:
			kart.animate(.016, 23.0, sin(j*.22))
			var y: float = rig.jacket.position.y
			low = minf(low, y)
			high = maxf(high, y)
		print("Hover / %s   travel %.3f m" % [info.chassis, high-low])
		kart.free()
		return handless and low > 0. and high-low > .05
	var left := rig.get_node("Wob_PalmL") as Node3D
	var right := rig.get_node("Wob_PalmR") as Node3D
	var gap := 0.0
	var axis_error := 0.
	var bars := kart.wheel_anchor.basis.is_equal_approx(Basis.IDENTITY)
	for j in 90:
		kart.animate(.016, 23.0, sin(j*.22))
		var tangent := kart.steering_wheel.global_basis.x if bars else kart.steering_wheel.global_basis.z
		for hand in [left, right]:
			axis_error = maxf(axis_error, 1. - absf(hand.global_basis.z.normalized().dot(tangent.normalized())))
		gap = maxf(gap, left.global_position.distance_to(kart.grip_l.global_position))
		gap = maxf(gap, right.global_position.distance_to(kart.grip_r.global_position))
	var snapshot := rig.state
	var start := Time.get_ticks_usec()
	for j in RUNS:
		rig.driver_update(snapshot, .016)
	var elapsed := float(Time.get_ticks_usec() - start) / RUNS
	print("%s / %s   max grip gap %.4f mm   mean update %.2f us" % [
		info.name, info.chassis, gap*1000., elapsed])
	kart.free()
	# Timing is diagnostic only since CPU contention varies across hosts.
	return gap < .001 and axis_error < .0001
