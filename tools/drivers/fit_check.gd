extends SceneTree
## Run with godot --headless --path . -s tools/drivers/fit_check.gd.
## Exercise actual wheel movement on every chassis in showroom mode.
const RUNS := 500
var _seated := {}

func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var game := root.get_node("Game")
	var failures := 0
	for c in game.ALL_STARS:
		_seated[c.name] = true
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
	# The restored drivers use the seated GLB contract instead of a separate rig.
	if info.name in _seated:
		var path := KartModel.RACER_DIR + str(info.name).to_lower() + ".glb"
		var ok := KartModel._racer_cache.has(path) and kart.head != null and kart.driver.visible and kart.steering_wheel != null
		for j in 90:
			kart.animate(.016, 23.0, sin(j*.22))
		ok = ok and kart.head.global_transform.is_finite() and kart.steering_wheel.global_transform.is_finite()
		print("%s / %s   seated animation %s" % [info.name, info.chassis, "PASS" if ok else "FAIL"])
		kart.free()
		return ok
	var rig := kart.driver_rig
	if not rig or kart.driver.visible:
		push_error("Missing replacement for " + info.name)
		kart.free()
		return false
	var left := rig.get_node("Wob_PalmL") as Node3D
	var right := rig.get_node("Wob_PalmR") as Node3D
	var gap := 0.0
	for j in 90:
		kart.animate(.016, 23.0, sin(j*.22))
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
	return gap < .001
