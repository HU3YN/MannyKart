extends "res://tools/track_check.gd"
## Run the unregistered design through the same layout and traversal checks.
const Layout = preload("res://scripts/tracks/starway/route.gd")
const World = preload("res://scripts/tracks/starway/builder.gd")

func _run() -> void:
	for open in [false,true]:
		var course := Layout.course(open)
		var road := TrackData.new()
		road.build(course.control)
		if open: Layout.fit_open(road)
		_check_line(28,road)
		var host := Node3D.new()
		add_child(host)
		var b := World.new()
		b.build(host,road,course)
		var tris: int = b._stats(host)[2]
		_info("Starway %s, %d m, %d triangles" % ["exploration" if open else "rally", road.n, tris])
		_check(tris < 2000000 and b.start_lights.size()==5, "budget and gantry")
		_check(b.item_spots.size()==course.item_rows.size()*5,"item locations")
		for row in course.item_rows:
			_check(not b.spans.in_gap(int(row*road.n)), "item row clear of launch")
		var pads_ok: bool = b.boost_pads.size()==course.boost_pads.size()
		for pad in b.boost_pads:
			for at in range(pad.i,pad.i+pad.len+1):
				if b.spans.in_gap(at) or absf(pad.lat)+pad.w>road.hw[at]:
					pads_ok = false
		_check(pads_ok, "pads on solid road")
		if open:
			var clear := true
			for p in Layout.TARGETS:
				for obstacle in b.obstacles:
					if p.distance_to(Vector2(obstacle.x,obstacle.y)) < obstacle.z+3.:
						clear = false
			_check(clear and b.routes.size()==5,"five spokes and unobstructed destinations")
		else:
			for s in course.crossings:
				_check(b.spans.launch_at(s[1])==s and not b.spans.in_gap(s[1]+s[2]),s[0]+" landing")
		host.free()
		if not open: _check_race(28,road,2,b.spans)
	print("starway_check: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
