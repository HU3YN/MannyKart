extends SceneTree
## Run with godot --headless --path . -s tools/drivers/fit_check.gd.
## Exercise actual wheel movement on every chassis in showroom mode.
const RUNS := 500

func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var game := root.get_node("Game")
	var failures := 0
	for driver: Dictionary in game.CHARACTERS + preload("res://scripts/drivers/marquee.gd").GUESTS:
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
