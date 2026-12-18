extends Control
## Optional read-only instrumentation. Install once after HUD.setup().
## All positions are in the same logical viewport units as the circuit HUD.
const Sections = preload("res://scripts/tracks/horizons/sections.gd")
const INK := Color("10152bee")
const ICE := Color("52f4e0")
const SUN := Color("ffcf52")
const CORAL := Color("ff6681")
const PAPER := Color("fffaf0")
var hud: HUD
var race
var free_drive := false
var rally := false
var enabled := true
var peak_boost := 0.
var plate := StyleBoxFlat.new()

func install(display: HUD) -> void:
	hud = display
	race = hud.race
	free_drive = race.def.get("explore", false)
	rally = not free_drive and "stage" in race
	name = "FestivalTelemetry"
	mouse_filter = MOUSE_FILTER_IGNORE
	hud.root.add_child(self)
	hud.root.move_child(self, hud.ribbon.get_index())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	plate.bg_color = Color("0a1028c9")
	plate.set_corner_radius_all(16)
	plate.skew = Vector2(.18,0.)
	plate.shadow_size = 6
	plate.shadow_color = Color("080c2345")
	plate.shadow_offset = Vector2(0,4)
	plate.border_color = Color("ffffff47")
	plate.border_width_top = 2
	hide()

func _unhandled_key_input(e: InputEvent) -> void:
	if e.keycode == KEY_F4 and e.is_pressed() and not e.is_echo() and not e.alt_pressed:
		enabled = not enabled
		get_viewport().set_input_as_handled()

func _process(_dt: float) -> void:
	visible = enabled and race.state == "race" and not race.paused
	if not visible: return
	var p: Kart = race.player
	peak_boost = maxf(peak_boost,p.boost_time) if p.boost_time>0. else 0.
	queue_redraw()

func _text(txt: String, pos: Vector2, pt: int, tint: Color, font: Font = HUD.TITLE_FONT, align := 0.) -> void:
	pos.x -= font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x*align
	draw_string_outline(font,pos+Vector2.DOWN*2.,txt,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,6,INK)
	draw_string(font,pos,txt,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,tint)

func _draw() -> void:
	var p: Kart = race.player
	_speed(p)
	if hud.center_t > 0.: return
	if free_drive:
		_compass(p)
	else:
		_route(p)

func _speed(p: Kart) -> void:
	var pos := Vector2(size.x-266.,size.y-(331. if hud.pos_label.visible else 150.))
	var active := p.boost_time > 0.
	var accent := SUN if active else ICE
	draw_style_box(plate,Rect2(pos,Vector2(223,92)))
	_text(str(roundi(absf(p.fspeed)*3.6)),pos+Vector2(131,59),62,PAPER,HUD.TITLE_FONT,1.)
	_text("KM/H",pos+Vector2(141,55),23,accent,HUD.BODY_FONT)
	var fill := clampf(absf(p.fspeed)/maxf(p.top_base,1.),0.,1.)
	if active:
		fill = p.boost_time/maxf(peak_boost,.001)
		_text("BOOST",pos+Vector2(206,-9),27,SUN,HUD.TITLE_FONT,1.)
	for i in 14:
		var v := pos+Vector2(12+i*14,80)
		var tint := accent if i < ceili(fill*14) else Color("ffffff44")
		draw_colored_polygon(PackedVector2Array([v,v+Vector2(4,-10),v+Vector2(15,-10),v+Vector2(11,0)]),tint)

func _route(p: Kart) -> void:
	var len_m: float = race.track.length
	var fraction := clampf(p.race_dist/(len_m*maxi(Game.laps,1)),0.,1.)
	var segments := 3 if rally else clampi(Game.laps,1,9)
	var accent := ICE
	var label := "FINISH" if p.lap >= Game.laps else "LAP %d" % maxi(1,p.lap+1)
	var distance := maxi(0,ceili(len_m*maxi(p.lap,1)-p.race_dist))
	if rally:
		var gate: int = race.stage
		var cap: int = [16,8,8][gate]
		accent = CORAL if p.place > cap else [SUN,ICE,Color("ff99d2")][gate]
		distance = maxi(0,ceili(len_m*(gate+1)/3.-p.race_dist))
		label = "TOP %d" % cap if gate < 2 else "FINISH"
	var value := "SAFE" if rally and race.stage < 2 and distance == 0 else "%d m" % distance
	if not p.fly.is_empty():
		var rings := Sections.rings(p.fly)
		segments = 1
		fraction = p.fly_t
		accent = SUN
		label = str(p.fly[0]).to_upper()
		value = "%d/%d RINGS" % [p.fly_rings,rings] if rings else "%d m" % ceili((1.-fraction)*p.fly[2])
	var center := Vector2(size.x*.5,58.)
	draw_style_box(plate,Rect2(center-Vector2(265,30),Vector2(530,60)))
	_text(label,center+Vector2(-244,10),28,accent)
	_text(value,center+Vector2(245,10),25,PAPER,HUD.TITLE_FONT,1.)
	var a := center-Vector2(123,0)
	var end := a+Vector2(224,0)
	draw_line(a,end,Color("5b627d"),10.,true)
	var at := a.lerp(end,fraction)
	draw_line(a,at,accent,10.,true)
	for i in range(1,segments):
		var p0 := a.lerp(end,float(i)/segments)
		draw_circle(p0,10.,INK,true,-1.,true)
		draw_circle(p0,6.,accent if p0.x<=at.x else PAPER,true,-1.,true)
	for j in 3:
		for k in 3:
			draw_rect(Rect2(end+Vector2(j*7,-10+k*7),Vector2(7,7)),PAPER if (j+k)%2==0 else INK)
	draw_circle(at,12.,INK,true,-1.,true)
	draw_circle(at,9.,PAPER,true,-1.,true)

func _compass(p: Kart) -> void:
	var closest := INF
	var target := Vector2.ZERO
	for marker in race.markers:
		if not marker.visible: continue
		var offset: Vector3 = marker.position-p.position
		var dir := Vector2(offset.x,offset.z)
		if dir.length_squared() < closest:
			closest = dir.length_squared()
			target = dir
	if closest == INF: return
	var center := Vector2(size.x*.5,59.)
	draw_style_box(plate,Rect2(center-Vector2(132,31),Vector2(264,62)))
	var arrow := center-Vector2(99,0)
	var heading := Vector2(p.heading.x,p.heading.z)
	var nose := Vector2.UP.rotated(heading.angle_to(target))
	var side := nose.orthogonal()
	draw_colored_polygon(PackedVector2Array([arrow+nose*21.,arrow-nose*15.-side*15.,arrow-nose*8.,arrow-nose*15.+side*15.]),ICE)
	_text("STAR",center+Vector2(-64,11),30,SUN)
	_text("%d m" % ceili(sqrt(closest)),center+Vector2(112,11),30,PAPER,HUD.TITLE_FONT,1.)
