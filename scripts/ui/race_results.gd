extends Control
## Snapshot the score sheet once. Animation never resubmits points or records.
const GOLD := Color("ffd040")
const MINT := Color("5df1d1")
const INK := Color("0a132d")
const PALE := Color("c7d6ed")
const SMALL := preload("res://assets/fonts/Fredoka-SemiBold.ttf")
const TOP := 238.
const END := 869.
var entries: Array[Dictionary] = []
var heading := ""
var mode := ""
var message := ""
var driver := ""
var vehicle := ""
var stamp := ""
var personal := ""
var note := ""
var track_image: Texture2D
var splits: Array[float] = []
var elapsed := 0.
var accent := GOLD
var row_h := 0.
var gp := false
var trial := false
var explore := false
var rally := false


func build(race, rows: Array, place: int, record: bool, lap_record: bool) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(1920,1080)
	var k: Kart = race.player
	gp = Game.mode == "gp"
	trial = Game.mode == "time_trial"
	explore = race.free_drive
	rally = race.rally
	var out := rally and not k.finished
	heading = Game.TRACK_NAMES[Game.track_index].to_upper()
	mode = Game.MODE_NAMES[Game.mode].to_upper()
	track_image = MenuUI.track_still(Game.track_index)
	driver = k.display_name.to_upper()
	var ride: Dictionary = Game.CHASSIS[Game.Fleet.index(k.char_data.chassis)]
	vehicle = ride.name.to_upper() + "   /   " + ride.type.to_upper()
	accent = MenuUI.PLACE_COLS[place-1] if place in [1,2,3] else MINT
	message = "VICTORY!" if place == 1 else Game.ordinal(place).to_upper() + " PLACE"
	if gp:
		mode = "%s    /    RACE %d OF %d" % [Game.cup_name().to_upper(),Game.cup_race+1,Game.cup_size()]
	elif trial:
		message = "NEW RECORD!" if record else "TIME TRIAL"
	elif explore:
		mode = "FREE DRIVE"
		message = "ALL STARS!"
	elif rally:
		mode = "ELIMINATION RALLY"
		if out:
			message = "OUT IN " + Game.ordinal(place).to_upper()
	stamp = Game.format_time(k.finish_time) if not out else "ELIMINATED"
	if record or lap_record:
		personal = "NEW BEST TIME" if record else "NEW BEST LAP"
		if record and lap_record:
			personal = "NEW BEST TIME  +  BEST LAP"
	if trial:
		var fastest: float = k.lap_times.min() if not k.lap_times.is_empty() else 0.
		for i in k.lap_times.size():
			var lap := k.lap_times[i]
			var diff := lap - fastest
			entries.append({"rank":i+1, "title":"Lap %d" % (i+1), "value":Game.format_time(lap),
					"tag":"BEST" if is_zero_approx(diff) else "+%.3f" % diff, "highlight":is_zero_approx(diff)})
		note = "Best time   %s      /      Best lap   %s" % [Game.format_time(Game.get_best_time()),Game.format_time(Game.get_best_lap())]
	elif explore:
		entries.append({"rank":1,"title":"Stars collected","value":"%d / %d" % [race.stars_found,race.markers.size()],"highlight":true})
		entries.append({"rank":2,"title":"Collection time","value":stamp})
		entries.append({"rank":3,"title":"Best time","value":Game.format_time(Game.get_best_time())})
	else:
		_standings(rows)
		if Game.mode == "duel":
			splits.assign(k.lap_times.slice(0,9))
	row_h = minf(89. if entries.size() <= 4 else 77., (END-TOP)/maxi(entries.size(),1))
	var stage := preload("res://scripts/ui/result_stage.gd").new()
	add_child(stage)
	stage.position = Vector2(1030,228)
	stage.size = Vector2(868,522)
	stage.build(k.char_data, not out and (place <= 3 or trial or explore), accent)
	if (place == 1 and not trial) or record:
		var conf := MenuUI.Confetti.new()
		conf.mouse_filter = MOUSE_FILTER_IGNORE
		conf.loop = false
		conf.position.x = 1050
		conf.size = Vector2(870,920)
		add_child(conf)
		conf.burst(58)
		conf.get_tree().create_timer(25.).timeout.connect(conf.queue_free)


func _standings(rows: Array) -> void:
	for row in rows:
		var rank := int(row.place)
		var cut: bool = rally and rank > Game.RALLY_CUTS[-1]
		var tag := ""
		if gp:
			tag = "+%d PTS" % Game.CUP_POINTS[rank-1]
		elif cut:
			tag = "CUT"
		elif row.done and rank > 1 and rows[0].done:
			tag = "+%.3f" % maxf(0., row.time-rows[0].time)
		var value := Game.format_time(row.time)
		if cut:
			value = "ELIMINATED"
		elif not row.done:
			value = "EST   " + value
			note = "EST   Projected finish for drivers still racing"
		var key := KartModel.driver_key(row.get("char",row.name))
		var path := "res://assets/ui/roster/%s.webp" % key
		entries.append({"rank":rank,"title":row.name,"value":value,"tag":tag,"highlight":row.player,
				"portrait":load(path) if ResourceLoader.exists(path) else null,"color":row.color})


func _process(dt: float) -> void:
	elapsed += dt
	queue_redraw()
	if elapsed > .95:
		set_process(false)


func _stripe(x: float, y: float, w: float, h: float, color: Color) -> void:
	var d := h * .24
	draw_colored_polygon([Vector2(x+d,y),Vector2(x+w+d,y),Vector2(x+w,y+h),Vector2(x,y+h)],color)


func _text(s: String, x: float, y: float, w: float, px: int, col: Color, font: Font = SMALL, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while px > 16 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > w:
		px -= 1
	draw_string(font,Vector2(x,y),s,align,w,px,col)


func _draw() -> void:
	MenuUI.draw_cover(self,track_image,Rect2(Vector2.ZERO,size),1.1,Vector2(.24,0.))
	draw_rect(Rect2(Vector2.ZERO,size),Color("0b123781"))
	draw_polygon([Vector2.ZERO,Vector2(1620,0),Vector2(1620,1080),Vector2(0,1080)],
			[INK,Color(INK,0.),Color(INK,0.),INK])
	draw_polygon([Vector2(0,415),Vector2(1920,415),size,Vector2(0,1080)],
			[Color(INK,0.),Color(INK,0.),INK,INK])
	draw_colored_polygon([Vector2.ZERO,Vector2(1128,0),Vector2(966,1080),Vector2(0,1080)],Color("080e26e8"))
	for i in 3:
		_stripe(74+i*16,60,10,25,GOLD)
	_text(mode,142,83,875,25,GOLD,MenuUI.style_font("caps",25))
	_text(heading,69,164,968,83,Color.WHITE,MenuUI.RACING)
	_text("LAP TIMES" if trial else ("STAR HUNT" if explore else "CLASSIFICATION"),86,219,480,22,PALE,MenuUI.style_font("caps",22))
	if not explore:
		_text("TO BEST" if trial else ("POINTS" if gp else "GAP"),594,219,128,20,PALE,SMALL,HORIZONTAL_ALIGNMENT_RIGHT)
		_text("TIME",785,219,183,20,PALE,SMALL,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in entries.size():
		_draw_row(i, entries[i])
	_text(note,82,TOP+row_h*entries.size()+33,920,24,PALE)
	if not splits.is_empty():
		_draw_splits()
	draw_polygon([Vector2(1128,0),Vector2(1920,0),Vector2(1920,340),Vector2(1077,340)],
			[Color(INK,.75),Color(INK,.75),Color(INK,0),Color(INK,0)])
	var a := smoothstep(.0,.35,elapsed)
	_text(message,1068,181+(1.-a)*22,791,107,Color(accent,a),MenuUI.RACING,HORIZONTAL_ALIGNMENT_CENTER)
	_text(stamp,1080,242,768,47,Color.WHITE,MenuUI.style_font("num",47),HORIZONTAL_ALIGNMENT_CENTER)
	_text(driver,1044,820,840,63,Color.WHITE,MenuUI.RACING,HORIZONTAL_ALIGNMENT_CENTER)
	_text(vehicle,1044,864,840,27,PALE,SMALL,HORIZONTAL_ALIGNMENT_CENTER)
	if personal != "":
		_text(personal,1064,911,800,29,MINT,MenuUI.RACING,HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(0,936,1920,144),Color("070d21"))
	draw_rect(Rect2(72,936,1776,2),Color("4e6084"))
	for i in 2:
		for j in 12:
			if (i+j)%2 == 0:
				_stripe(88+j*20-i*5,985+i*20,20,20,Color("546380"))


func _draw_row(i: int, entry: Dictionary) -> void:
	var t := smoothstep(.03*i,.03*i+.33,elapsed)
	var x := 73. - 145. * (1.-t)
	var y := TOP + i * row_h
	var h := row_h - 6.
	var cy := y + h*.5
	var rank := int(entry.rank)
	var hi := bool(entry.get("highlight",false))
	var ink := INK if hi else Color.WHITE
	var num := MenuUI.style_font("num",34)
	_stripe(x,y,925,h,Color(GOLD if hi else Color("192744"),t))
	_stripe(x,y,7,h,Color(entry.get("color",MINT),t))
	if not explore and not trial:
		var medal: Color = MenuUI.PLACE_COLS[rank-1] if rank <= 3 and not hi else ink
		_text(str(rank),x+20,cy+12,56,35,Color(medal,t),MenuUI.RACING,HORIZONTAL_ALIGNMENT_CENTER)
		if entry.portrait:
			var d := minf(64.,h)
			draw_texture_rect(entry.portrait,Rect2(x+107-d*.5,cy-d*.5,d,d),false,Color(1,1,1,t))
	_text(entry.title,x+(37 if trial or explore else 156),cy+12,358,34,Color(ink,t))
	_text(entry.get("tag",""),x+516,cy+10,133,27,Color(INK if hi else MINT,t),num,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(entry.value,x+665,cy+12,229,34,Color(ink,t),num,HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_splits() -> void:
	_text("YOUR LAPS",86,519,480,24,PALE,MenuUI.style_font("caps",24))
	var best: float = splits.min()
	for i in splits.size():
		var x := 76. + 313. * (i%3)
		var y := 550. + 105. * floorf(i / 3.)
		var highlight := is_zero_approx(splits[i]-best)
		_stripe(x,y,289,91,Color("192744"))
		_stripe(x,y,6,91,MINT if highlight else PALE)
		var label := "LAP %d" % (i+1)
		_text(label + ("    FASTEST" if highlight else ""),x+36,y+32,246,22,MINT if highlight else PALE)
		_text(Game.format_time(splits[i]),x+27,y+74,245,36,Color.WHITE,MenuUI.style_font("num",36))
