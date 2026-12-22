extends SceneTree
## godot --headless --fixed-fps 60 -s tools/powerup_check.gd
## Exercise pickups, CPU decisions, hit protection and both kinds of hazard
## in a real race, with the race clock stopped for deterministic placement.

var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var g = root.get_node("Game")
	g.mode = "single"
	g.track_index = 0
	g.autotest = true
	change_scene_to_file("res://scenes/race.tscn")
	await scene_changed
	var r = current_scene
	while r.state != "countdown":
		await process_frame
	r.set_process(false)
	var p = r.player
	var rivals = r.karts.duplicate()
	rivals.erase(p)
	var rival = rivals[0]
	var box = r.item_boxes[0]
	var info = load("res://scripts/items.gd")
	var hud = load("res://scripts/hud.gd")
	var pool := {}
	for table in [r.FRONT, r.MID, r.BACK]:
		var total := 0
		for entry in table:
			total += entry[1]
			pool[entry[0]] = true
		_check(total == 100, "Item weights must total 100")
	_check(pool.size() == info.NAMES.size(), "Unexpected item pool")
	var icons: Dictionary = hud.ItemIcon.ART
	_check(icons.get("") is Texture2D, "Empty slot needs an emblem")
	_check(box.gem.mesh.get_surface_count() == 1, "Badge must share the prize surface")
	_check(box.gem.mesh == r.item_boxes[1].gem.mesh, "Box geometry should be shared")
	_check(box.gem.mesh.get_aabb().size.x > 1.35, "Missing raised badge")
	for key in info.NAMES:
		_check(pool.has(key) and hud.REEL.has(key) and hud.ITEM_ACCENT.has(key), "Missing item " + key)
		var icon: Texture2D = icons.get(key)
		_check(icon != null and icon.get_size() == Vector2(256, 256), "Missing render for " + key)
		p.roulette_result = key
		p.roulette = 1.4
		r.hud._update_item(p, 1./60.)
		p.roulette = .001
		r.hud._update_item(p, 1./60.)
		var reel = r.hud.item_icon
		var nearest = reel.item2 if reel.scroll > .5 else reel.item
		_check(nearest == key, "Reel landed on wrong symbol for " + key)
		p.roulette = 0.
		p.item = key
		r.hud._update_item(p, 1./60.)
		_check(reel.item == key and reel.item2.is_empty(), "Held item changed " + key)

	p.place_at(r.builder.item_spot_idx[0], -r.track.hw[r.builder.item_spot_idx[0]] * .72)
	p.item = "shield"
	r._check_boxes(.01)
	_check(box.active and p.item == "shield", "Full inventory broke box")
	p.item = ""
	p.roulette = .6
	r._check_boxes(.01)
	_check(box.active, "Rolling inventory broke box")
	rival.position = p.position
	r._check_boxes(.01)
	_check(not box.active and rival.roulette > 0., "Eligible rival missed contested box")
	p.roulette = 0.
	r._check_boxes(2.1)
	_check(not box.active and p.roulette == 0., "Early reactivation")
	box.recharge(.11)
	_check(box.active and box.gem.visible, "Box did not reappear")
	r._check_boxes(.01)
	_check(not box.active and p.roulette > 0., "Missed pickup on respawn")
	p.roulette = 0.
	for k in rivals:
		k.position = p.position + p.heading * 12.
	rival.position = p.position + p.heading * 4.
	rivals[1].position = p.position + p.heading * 5.
	rivals[1].shield_time = 5.
	rivals[2].position = p.position + p.ground_up * 5.
	rivals[3].position = p.position + p.heading * 3.
	rivals[3].hit_guard = 1.
	p.item = "pulse"
	p._use_item()
	_check(rival.spin_time > 0. and p.spin_time == 0. and p.item == "", "Pulse targeting")
	_check(rivals[1].shield_time == 0. and rivals[1].spin_time == 0., "Bubble Shield failed")
	for i in range(2, rivals.size()):
		_check(rivals[i].spin_time == 0., "Guard, bridge or range exclusion")

	r.spawn_goo(p)
	r.spawn_goo(rival)
	r.spawn_rocket(rival)
	var own = r.projectiles[0]
	var goo = r.projectiles[1]
	var rocket = r.projectiles[2]
	own.position = p.position - p.heading * 6.
	goo.position = p.position + p.heading * 6.
	rocket.position = p.position - p.heading * 16.
	_check(not r.magnet_target(p, rocket), "Magnet beyond range")
	rocket.position = p.position - p.heading * 8.
	_check(own._body.get_child(0).mesh == goo._body.get_child(0).mesh, "Goo mesh should be shared")
	for shot in [goo, rocket]:
		var mesh: Mesh = shot._body.get_child(0).mesh
		_check(mesh.get_surface_count() == 1, "Expected one surface per hazard")
		_check(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0, "Missing hazard paint")
	_check(g._sfx.has("incoming"), "Missing rocket warning sound")
	var status = r.hud.item_status
	r.state = "race"
	rocket.target = p
	rocket.heading = p.heading
	status.step(r, p, .016)
	_check(status.visible and is_equal_approx(status.range_m, 8.), "Missing rocket alert")
	rocket.position += p.ground_up * 6.
	_check(not rocket.closing_on(p), "Rocket on overpass")
	rocket.position = p.position + p.heading * 4.
	_check(not rocket.closing_on(p), "Rocket has passed")
	rocket.position = p.position - p.heading * 8.
	rocket.heading = -p.heading
	_check(not rocket.closing_on(p), "Rocket travelling away")
	rocket.heading = p.heading
	rocket.target = rival
	_check(not rocket.closing_on(p), "Rocket aimed at another driver")
	rocket.target = p
	p.hit_guard = .2
	status.step(r, p, .016)
	_check(not status.visible and status.cue_time == 0., "Warning during hit protection")
	p.hit_guard = 0.
	p.shield_time = 1.4
	p._update_effects(.01)
	status.step(r, p, .016)
	_check(status.visible and status.protected and status.range_m == 0., "Missing shield timer")
	_check(p.shield_mesh.visible and status.cue_time == 0., "Shield warning should be silent")
	p.shield_time = 0.
	var cpu = rival.controller
	rival.item = "magnet"
	cpu._items(rival, .5, r)
	_check(rival.in_item, "AI ignored nearby hazard")
	p.item = "magnet"
	p.frozen = false
	rocket.position = p.position - p.heading * 15.
	status.step(r, p, .016)
	_check(status.visible and not status.can_catch, "Magnet prompt too early")
	rocket.position = p.position - p.heading * 8.
	status.step(r, p, .016)
	_check(status.can_catch, "Missing magnet prompt")
	p._use_item()
	status.step(r, p, .016)
	_check(not status.visible, "Alert persisted after magnet")
	_check(goo.dead and rocket.dead and not own.dead, "Wrong hazards absorbed")
	_check(is_equal_approx(p.boost_hi_time, 1.75), "Wrong magnet boost")
	r._update_projectiles(.01)
	_check(r.goos.size() == 1 and r.projectiles.size() == 1, "Hazard cleanup")
	rival.in_item = false
	rival.item = "pulse"
	cpu._items(rival, .5, r)
	_check(rival.in_item, "AI missed pulse opportunity")

	p.frozen = false
	p.item = "twin"
	p.boost_hi_time = 0.
	p.boost_time = 0.
	p.in_item = true
	p.step(.01, 1.)
	p.step(.01, 1.01)
	_check(p.item == "jelly" and p.boost_hi_time > 1.2, "Held input lost second charge")
	p.in_item = false
	p.step(.01, 1.02)
	p.boost_hi_time = 0.
	p.boost_time = 0.
	p.in_item = true
	p.step(.01, 1.03)
	_check(p.item == "" and p.boost_hi_time > 1.2, "Second boost failed")

	r.queue_free()
	await process_frame
	await process_frame
	print("[powerups] %d items, %d failure(s)" % [pool.size(), failures])
	quit(int(failures > 0))
