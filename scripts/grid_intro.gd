extends Control
## The camera, driver look and broadcast titles share the same race clock.
## No tweens continue after a skip. The normal chase camera owns the countdown.
const PORTRAIT := 1.85
const RELEASE := 3.78
const LENGTH := 4.6
const GOLD := Color("ffd046")
const INK := Color("07142e")
const DISPLAY := preload("res://assets/fonts/ChangaOne-Italic.ttf")
const SMALL := preload("res://assets/fonts/Fredoka-SemiBold.ttf")

var course := ""
var event := ""
var distance := ""
var racer := ""
var ride := ""
var tag_line := ""
var paint := Color.WHITE
var time := 0.
var _revved := false
var _bounds := PackedVector3Array()
var _lens_height: float
var _fill: OmniLight3D


func setup(race) -> void:
	var kart: Kart = race.player
	var data := kart.char_data
	var vehicle := Game.Fleet.index(data.chassis)
	var card := Game.race_card()
	course = String(card.title).to_upper()
	event = String(card.mode)
	distance = "EXPLORATION" if race.free_drive else "%.2f KM" % (race.track.length * .001)
	racer = kart.display_name.to_upper()
	ride = Game.CHASSIS[vehicle].name.to_upper() + "   /   " + Game.CHASSIS[vehicle].type.to_upper()
	var label := "FREE DRIVE" if race.free_drive else ("TIME TRIAL" if Game.mode == "time_trial" else "ON THE GRID")
	tag_line = "NO. %s    /    %s" % [KartModel.design(kart.display_name).num, label]
	paint = data.kart
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	show()
	_revved = false
	_lens_height = clampf((kart.model.head.global_position - kart.position).dot(kart.ground_up) + .36, 1.48, 2.15)
	_bounds.clear()
	for part: MeshInstance3D in kart.model.find_children("*","MeshInstance3D",true,false):
		if part.is_visible_in_tree() and part.mesh:
			var box := part.get_aabb()
			for i in 8:
				_bounds.append(part.global_transform * box.get_endpoint(i))
	_fill = OmniLight3D.new()
	_fill.light_color = Color("ffefd9")
	_fill.omni_range = 6.
	_fill.light_energy = 1.35
	_fill.position = kart.position + kart.heading * 2.5 + kart.ground_up * 3.1
	_fill.hide()
	race.add_child(_fill)
	if not race.free_drive:
		Game.play_sfx("grandstand", -6.)


func finish() -> void:
	hide()
	if is_instance_valid(_fill):
		_fill.hide()
		_fill.queue_free()
	_bounds.clear()


# Fit the actual vehicle between the letterbox bars, including the wheels.
# Freeze the bounds at setup so breathing and moving ears cannot pump the zoom.
func _fit(cam: Camera3D, focus: Vector3, arm: Vector3, up: Vector3) -> Vector3:
	var low := 0.
	var high := 0.
	for pt in _bounds:
		var rel := pt - cam.position
		var slope := rel.dot(up) / maxf(.1, -rel.dot(arm))
		low = minf(low, slope)
		high = maxf(high, slope)
	var center := tan((atan(low) + atan(high)) * .5)
	var target := focus + up * (_lens_height + center * (cam.position - focus).dot(arm))
	cam.look_at(target, Vector3.UP)
	var view := cam.global_transform.affine_inverse()
	var extent := .31
	for pt in _bounds:
		var v := view * pt
		extent = maxf(extent, maxf(absf(v.y)/.73, absf(v.x)/1.62) / maxf(.1, -v.z))
	cam.fov = rad_to_deg(2. * atan(extent))
	return target


func frame(race) -> void:
	time = race.state_t
	var p: Kart = race.player
	var cam: Camera3D = race.camera
	var up := p.ground_up
	var fwd := p.heading
	var right := fwd.cross(up).normalized()
	var target: Vector3
	if time < PORTRAIT:
		# Follow the centreline from above the rear rows towards the gantry.
		var t := time / PORTRAIT
		var track: TrackData = race.track
		var back := minf(-38., p.race_dist - 10.)
		var origin := track.point_at(roundi(back), 0.)
		cam.position = origin - fwd * (13. - t * 11.) + right * (5. - 8. * t) + up * (9. - t * 4.4)
		target = track.point_at(-14, 0.) + up * (1.4 + t)
		cam.fov = 53. - 6. * t
	elif time < RELEASE:
		# Keep the lens inside the driver's own grid slot even four abreast.
		if not _revved:
			Game.play_sfx("rev", -6.)
			_revved = true
		var t := (time - PORTRAIT) / (RELEASE - PORTRAIT)
		var angle := lerpf(.23, .77, t)
		var arm := fwd * cos(angle) + right * sin(angle)
		_fill.show()
		cam.position = p.position + arm * lerpf(5., 4.55, t) + up * _lens_height
		target = _fit(cam, p.position + arm.cross(up) * .94, arm, up)
		p.model.grid_gaze = smoothstep(0., .19, t) * (1. - smoothstep(.76, 1., t)) * Vector3(
				.045 - .15 * sin(PI * smoothstep(.29, .54, t)), -angle * .75, .065 * sin(t * TAU))
	else:
		_fill.hide()
		p.model.grid_gaze = Vector3.ZERO
		var t := 1. - smoothstep(RELEASE, LENGTH, time)
		var pose: Array = race._chase_pose()
		cam.position = pose[0] - fwd * t * 1.65 + up * t * 1.45
		target = pose[1]
		cam.fov = 62. - 7. * t
	cam.look_at(target, Vector3.UP)
	queue_redraw()


func _stripe(x: float, y: float, width: float, height: float, color: Color) -> void:
	var d := height * .31
	draw_colored_polygon([Vector2(x+d,y),Vector2(x+width+d,y),Vector2(x+width,y+height),Vector2(x,y+height)], color)


func _draw() -> void:
	if time >= RELEASE:
		return
	var portrait := time >= PORTRAIT
	var elapsed := time - PORTRAIT if portrait else time
	var remain := (RELEASE if portrait else PORTRAIT) - time
	var opacity := smoothstep(0., .21, elapsed) * smoothstep(0., .17, remain)
	var title := racer if portrait else course
	var tag := tag_line if portrait else distance
	var line := ride if portrait else event
	var y := size.y - 228.
	var x := 86. - 140. * (1. - opacity)
	var stripe := paint if portrait else GOLD
	# Feather the background out into the live road. Keep the right side clear.
	draw_polygon([Vector2(0,y-256),Vector2(1300,y-256),Vector2(1300,y+132),Vector2(0,y+132)],
			[Color(INK,0),Color(INK,0),Color(INK,0),Color(INK,.96*opacity)])
	var px := 104
	while px > 54 and DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 940.:
		px -= 2
	var width := SMALL.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 31).x + 53.
	_stripe(x+10,y-115,width,48,Color(GOLD,opacity))
	for i in 2:
		_stripe(x+width+19+i*20,y-115,13,48,Color(stripe,opacity))
	draw_string(SMALL, Vector2(x+42,y-80), tag, HORIZONTAL_ALIGNMENT_LEFT,-1,31,Color(INK,opacity))
	var pos := Vector2(x,y+26)
	draw_string_outline(DISPLAY,pos+Vector2(0,6),title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,12,Color(INK,.95*opacity))
	draw_string(DISPLAY,pos,title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(Color.WHITE,opacity))
	var sub := Vector2(x+6,y+86)
	draw_string_outline(SMALL,sub,line,HORIZONTAL_ALIGNMENT_LEFT,-1,36,9,Color(INK,opacity))
	draw_string(SMALL,sub,line,HORIZONTAL_ALIGNMENT_LEFT,-1,36,Color(Color.WHITE,opacity))
