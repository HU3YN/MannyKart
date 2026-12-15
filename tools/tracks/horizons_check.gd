extends "res://tools/track_check.gd"
## Separate from the live four-track suite. The optional AI test follows the
## continuous centreline. No launch or water handling is installed in the game.
const Proposal = preload("res://scripts/tracks/horizons/builder.gd")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# The traversal branch accepts a fourth argument with the crossing lookup.
	# Refuse to substitute a guide race when a real traversal check was requested.
	var race := Callable(self, "_check_race")
	if args.has("--traversal") and race.get_argument_count() != 4:
		push_error("The traversal check needs the Horizons mechanics branch")
		get_tree().quit(1)
		return
	var start := 0
	var end := TracksExtra.HORIZONS_COUNT
	for arg in args:
		if arg.begins_with("--first="):
			start = int(arg.get_slice("=",1))
		if arg.begins_with("--end="):
			end = int(arg.get_slice("=",1))
	if start < 0 or end > TracksExtra.HORIZONS_COUNT or start >= end:
		get_tree().quit(1)
		return
	var seen := {}
	var counts := {}
	var checked := 0
	for slot in range(start,end):
		var d := TracksExtra.horizons_proposal(slot)
		print("== proposal ", slot, " ", d.name)
		_check(not seen.has(hash(d.control)), "unique control points")
		seen[hash(d.control)] = true
		_check(d.control.size() >= 8 and not d.theme.is_empty(), "layout and theme")
		for v: Vector4 in d.control:
			if v.w < HW_MIN or v.w > HW_MAX:
				_check(false,"width out of range")
		var line := TrackData.new()
		line.build(d.control)
		_check_line(slot, line)
		if d.name == "Tideglass Ruins":
			_check_columns(line)
		var last := 50
		for span in d.crossings:
			var at: int = span[1]
			var stop: int = at + span[2]
			counts[span[0]] = counts.get(span[0],0) + 1
			_check(span[0] in ["jump","cannon","glide","dive"] and at > last and stop < line.n-50 and stop > at and span[3] > 0, str(span))
			last = stop
		if fails: break
		var host := Node3D.new()
		add_child(host)
		var b := Proposal.new()
		b.build(host, line, d)
		var stats := b._stats(host)
		_info("%s, %d m, %d triangles" % [d.name,line.n,stats[2]])
		_check(stats[2] <= 2000000 and b.start_lights.size()==5, "triangle budget and start lights")
		_check(d.item_rows.size() in range(2,6) and b.item_spots.size()==5*d.item_rows.size(), "item row count")
		_check(b.boost_pads.size()==d.boost_pads.size(), "pad count")
		for row in d.item_rows:
			_check(row > 0. and row < 1. and not b.spans.in_gap(int(row*line.n)), "item row on road")
		for pad in b.boost_pads:
			var on_road: bool = pad.i > 0 and pad.i + pad.len < line.n
			if on_road:
				for step in range(pad.i, pad.i + pad.len + 1):
					if absf(pad.lat) + pad.w > line.hw[step] or b.spans.in_gap(step):
						on_road = false
			_check(on_road, "entire boost on road")
		for s in d.crossings:
			var mid := int(s[1] + s[2]*.5)
			if s[0]=="dive":
				_check(b.spans.depths[mid] > 0 and not b.spans.in_gap(mid), "submerged road")
			else:
				_check(b.spans.launch_at(s[1]) == s and b.spans.in_gap(mid) and not b.spans.in_gap(s[1]+s[2]), "takeoff and landing")
		host.free()
		if args.has("--traversal"):
			race.call(slot + 4, line, 2, b.spans)
		elif args.has("--ai"):
			_check_race(slot, line, 1)
		checked += 1
		await get_tree().process_frame
	_check(checked==end-start, "all requested proposals checked")
	if checked==TracksExtra.HORIZONS_COUNT:
		_check(counts=={"jump":20,"cannon":12,"glide":14,"dive":10}, "56 crossings")
	print("horizons_check: %d proposals, %s, %d failure(s)" % [checked,counts,fails])
	get_tree().quit(1 if fails else 0)

# A pillar on the elevated lane can block the dive even if its own lane is clear.
func _check_columns(line: TrackData) -> void:
	for start in preload("res://scripts/tracks/horizons/districts.gd").COLONNADES:
		for j in 4:
			var k: int = start + j * 12
			var right := line.right[k].slide(Vector3.UP).normalized()
			for side in [-1, 1]:
				var base: Vector3 = line.pts[k] + right * (side * 20.0)
				for i in line.n:
					var clearance := line.hw[i] + TrackData.SHOULDER + 3.32
					if (line.pts[i] - base).slide(Vector3.UP).length() < clearance:
						_check(false, "column at %d overlaps road at %d" % [k, i])
						return
	_check(true, "Tideglass columns clear both levels of the road")
