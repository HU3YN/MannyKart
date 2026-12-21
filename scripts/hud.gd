class_name HUD
extends CanvasLayer
## In-race interface: item slot with a spinning reel, lap and time, the race
## position, minimap, countdown, sweeping banners, intro card, finish splash,
## speed effects, pause menu and results. Original Manny Kart design.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.ttf")
const REEL := ["rocket", "goo", "jelly", "shield", "mega", "pulse", "magnet", "twin"]
const ITEM_ACCENT := {
	"rocket": Color(0.35, 0.95, 1.0), "goo": Color(0.8, 0.45, 1.0), "jelly": Color(0.45, 1.0, 0.65),
	"shield": Color(0.6, 0.85, 1.0), "mega": Color(1.0, 0.85, 0.3),
	"pulse": Color("ff548e"), "magnet": Color("56ffd5"), "twin": Color("ff9942"),
}

const StarwayRoute = preload("res://scripts/tracks/starway/route.gd")
var race
var root: Control
var item_panel: Control
var item_icon: ItemIcon
var slot_mats: Array[ShaderMaterial] = []
var lap_label: Label
var time_label: Label
var best_label: Label
var pos_label: PosBadge
var pos_total: Label
var center_label: Label
var center_ring: CountRing
var banner_label: Label
var ribbon: Ribbon
var wrong_label: Label
var drift_bar: Control
var minimap: Minimap
var lap_plate: Panel
var speedlines: ColorRect
var speed_mat: ShaderMaterial
var speedblur: ColorRect
var blur_mat: ShaderMaterial
var finish_fx: FinishSplash
var bars: Array[ColorRect] = []
var intro_title: Ribbon
var fade: ColorRect
var pause_menu: Control
var results_panel: Control
var loading: Control
var center_t := 0.0
var center_dur := 1.0
var center_s := 1.0
var center_v := 0.0
var banner_t := 0.0
var banner_dur := 2.0
var roulette_t := 0.0
var _last_place := 0
var _last_lap := 0
var _pos_s := 1.0
var _pos_v := 0.0
var _pos_r := 0.0
var _lap_s := 1.0
var _lap_v := 0.0
# item reel
var _rolling := false
var _reel_base := 0
var _reel_x := 0.0
var _shown_item := ""
var _pop_t := 9.0
var _out_t := 9.0
var _icon_s := 1.0
var _icon_v := 0.0
var _spin := 0.0
var _play_a := 1.0
var _intro_on := false
var _intro_t := 0.0
var _play_widgets: Array[CanvasItem] = []
var _blur_ok := false


static func ls(size: int, color := Color.WHITE, outline := 10, font: Font = null) -> LabelSettings:
	var s := LabelSettings.new()
	s.font = font if font else TITLE_FONT
	s.font_size = size
	s.font_color = color
	s.outline_size = outline
	s.outline_color = Color(0.06, 0.07, 0.2, 1.0)
	s.shadow_size = 4
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_offset = Vector2(3, 4)
	return s


static func panel_style(col := Color(0.06, 0.08, 0.22, 0.72), radius := 26) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(1, 1, 1, 0.85)
	sb.set_border_width_all(4)
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 8
	sb.anti_aliasing = true
	return sb


## Underdamped spring toward 1.0 (or `goal`): the bounce used by every pop-in.
static func spring(x: float, v: float, dt: float, stiff := 260.0, damp := 13.0, goal := 1.0) -> Vector2:
	# substeps keep it stable on long frames (and the fast-forwarded test runs)
	var n := mini(maxi(1, int(ceil(dt * 240.0))), 64)
	var h := dt / n
	for i in n:
		v += ((goal - x) * stiff - v * damp) * h
		x += v * h
	return Vector2(x, v)


static func ease_out_back(t: float) -> float:
	t = clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + t * t * (2.7 * t + 1.7)


func setup(r) -> void:
	race = r
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# speed feel: edge blur (reads the screen, so only on the higher graphics
	# tiers and only while boosting), then wind streaks and a cool vignette
	_blur_ok = Game.graphics >= 1
	if _blur_ok:
		speedblur = ColorRect.new()
		speedblur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		speedblur.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blur_mat = ShaderMaterial.new()
		blur_mat.shader = load("res://shaders/speedblur.gdshader")
		speedblur.material = blur_mat
		speedblur.visible = false
		root.add_child(speedblur)
	speedlines = ColorRect.new()
	speedlines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speedlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_mat = ShaderMaterial.new()
	speed_mat.shader = load("res://shaders/speedlines.gdshader")
	speed_mat.set_shader_parameter("amount", 0.0)
	speed_mat.set_shader_parameter("speed", 0.0)
	speedlines.material = speed_mat
	speedlines.visible = false
	root.add_child(speedlines)

	# finish splash sits behind the FINISH! text and under the HUD widgets
	finish_fx = FinishSplash.new()
	finish_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	finish_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finish_fx.visible = false
	root.add_child(finish_fx)

	# item slot (top-left): shadow + well, the reel clipped to the well, then the
	# bevelled rim and a glass gloss over the icon
	item_panel = Control.new()
	item_panel.position = Vector2(30, 24)
	item_panel.size = Vector2(184, 184)
	item_panel.pivot_offset = Vector2(92, 92)
	item_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(item_panel)
	var slot_shader: Shader = load("res://shaders/hud_slot.gdshader")
	for li in [0, 2]:
		var cr := ColorRect.new()
		cr.size = item_panel.size
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = slot_shader
		m.set_shader_parameter("layer", li)
		cr.material = m
		slot_mats.append(m)
		item_panel.add_child(cr)
		if li == 0:
			item_icon = ItemIcon.new()
			item_icon.position = Vector2(28, 28)
			item_icon.size = Vector2(128, 128)
			item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var im := ShaderMaterial.new()
			im.shader = load("res://shaders/hud_icon_mask.gdshader")
			item_icon.material = im
			item_panel.add_child(item_icon)

	# lap + time (top-right) on a dark, forward-leaning plate
	lap_plate = Panel.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.03, 0.04, 0.12, 0.55)
	psb.set_corner_radius_all(18)
	psb.skew = Vector2(0.22, 0.0)
	psb.border_color = Color(1.0, 0.62, 0.25, 0.9)
	psb.border_width_bottom = 4
	psb.shadow_color = Color(0, 0, 0, 0.18)
	psb.shadow_size = 10
	psb.shadow_offset = Vector2(0, 4)
	psb.anti_aliasing = true
	lap_plate.add_theme_stylebox_override("panel", psb)
	lap_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(lap_plate, Control.PRESET_TOP_RIGHT, Vector2(-372, 30), Vector2(332, 132))
	root.add_child(lap_plate)
	lap_label = _label("LAP 1/3", ls(62, Color(1, 1, 1), 11))
	lap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor(lap_label, Control.PRESET_TOP_RIGHT, Vector2(-480, 30), Vector2(420, 78))
	lap_label.pivot_offset = Vector2(420, 40)
	time_label = _label("0:00.000", ls(42, Color(1.0, 0.9, 0.4), 9))
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor(time_label, Control.PRESET_TOP_RIGHT, Vector2(-480, 100), Vector2(420, 54))
	best_label = _label("", ls(26, Color(0.85, 0.95, 1.0), 7, BODY_FONT))
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor(best_label, Control.PRESET_TOP_RIGHT, Vector2(-480, 166), Vector2(420, 40))

	# position (bottom-right): thick, forward-leaning, warm face, dark offset edge
	pos_label = PosBadge.new()
	pos_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(pos_label, Control.PRESET_BOTTOM_RIGHT, Vector2(-372, -212), Vector2(290, 180))
	root.add_child(pos_label)
	pos_total = _label("/8", ls(38, Color(1, 1, 1), 9))
	_anchor(pos_total, Control.PRESET_BOTTOM_RIGHT, Vector2(-96, -100), Vector2(80, 50))

	# drift charge pips (bottom centre)
	drift_bar = DriftMeter.new()
	_anchor(drift_bar, Control.PRESET_CENTER_BOTTOM, Vector2(-114, -64), Vector2(228, 24))
	drift_bar.hud = self
	root.add_child(drift_bar)

	# minimap (bottom-left): the track is drawn once, markers on a layer above
	minimap = Minimap.new()
	_anchor(minimap, Control.PRESET_BOTTOM_LEFT, Vector2(14, -284), Vector2(270, 270))
	minimap.race = race
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(minimap)

	# lap / final-lap ribbon that sweeps across under the countdown area
	ribbon = Ribbon.new()
	_anchor(ribbon, Control.PRESET_CENTER_TOP, Vector2(-560, 290), Vector2(1120, 96))
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.visible = false
	root.add_child(ribbon)
	banner_label = ribbon.label

	# countdown / FINISH sits in the upper third so the road ahead stays clear
	center_ring = CountRing.new()
	_anchor(center_ring, Control.PRESET_CENTER_TOP, Vector2(-300, 41), Vector2(600, 300))
	center_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center_ring)
	center_label = _label("", ls(150, Color(1, 1, 1), 22))
	_anchor(center_label, Control.PRESET_CENTER_TOP, Vector2(-600, 96), Vector2(1200, 190))
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_label.pivot_offset = Vector2(600, 95)
	center_label.label_settings.shadow_offset = Vector2(5, 8)
	center_label.label_settings.shadow_size = 6
	center_label.label_settings.shadow_color = Color(0.02, 0.02, 0.1, 0.45)
	wrong_label = _label("WRONG WAY!", ls(80, Color(1.0, 0.3, 0.3), 14))
	_anchor(wrong_label, Control.PRESET_CENTER_TOP, Vector2(-500, 320), Vector2(1000, 100))
	wrong_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrong_label.visible = false

	# intro: letterbox bars and a title ribbon, cleared when the countdown starts
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color(0.02, 0.02, 0.06, 1.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_anchor(bar, Control.PRESET_TOP_WIDE if i == 0 else Control.PRESET_BOTTOM_WIDE, Vector2(0, -110 if i == 0 else 0), Vector2(0, 110))
		bar.visible = false
		root.add_child(bar)
		bars.append(bar)
	intro_title = Ribbon.new()
	intro_title.tall = true
	_anchor(intro_title, Control.PRESET_BOTTOM_LEFT, Vector2(-40, -300), Vector2(980, 150))
	intro_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_title.visible = false
	root.add_child(intro_title)

	_play_widgets = [item_panel, lap_plate, lap_label, time_label, best_label, pos_label, pos_total, minimap]

	fade = ColorRect.new()
	fade.color = Color(0.04, 0.05, 0.14, 1.0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	_build_pause()


func _anchor(c: Control, preset: int, ofs: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = ofs.x
	c.offset_top = ofs.y
	c.offset_right = ofs.x + sz.x
	c.offset_bottom = ofs.y + sz.y


func _label(text: String, settings: LabelSettings) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = settings
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


func set_loading(on: bool) -> void:
	if on:
		loading = Control.new()
		loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var bg := ColorRect.new()
		bg.color = Color(0.04, 0.05, 0.14)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		loading.add_child(bg)
		var l := Label.new()
		l.text = "Building %s..." % Game.TRACK_NAMES[Game.track_index]
		l.label_settings = ls(64, Color(1, 0.9, 0.4), 10)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		loading.add_child(l)
		add_child(loading)
	elif loading:
		loading.queue_free()
		loading = null


## Big centre text (countdown numbers, GO!, FINISH!): drops in large, springs
## to size with a bounce, with a burst ring behind it.
func show_center(text: String, color := Color.WHITE, dur := 0.9) -> void:
	center_label.text = text
	center_label.label_settings.font_color = color
	center_t = dur
	center_dur = dur
	var big := text.length() > 2
	center_s = 2.3 if not big else 1.9
	center_v = 0.0
	center_label.scale = Vector2(center_s, center_s)
	center_label.rotation = -0.12 if not big else 0.0
	center_label.modulate.a = 1.0
	center_ring.fire(color, 1.0 if not big else 1.6)
	if text.begins_with("FINISH"):
		finish_fx.fire()


## Lap and final-lap ribbon: sweeps in from the right, holds, sweeps out left.
func banner(text: String, color := Color.WHITE, dur := 2.0) -> void:
	ribbon.set_text(text, color)
	ribbon.urgent = text.begins_with("FINAL")
	banner_t = dur
	banner_dur = dur
	ribbon.visible = true
	ribbon.slide = 1.0


## Intro card: letterbox bars slide in and the track name sweeps up.
func intro_card(title: String, sub: String) -> void:
	_intro_on = true
	_intro_t = 0.0
	intro_title.set_text(title, Color(1.0, 0.9, 0.4), sub)
	intro_title.visible = true
	intro_title.slide = 1.0
	for b in bars:
		b.visible = true
	_play_a = 0.0


func intro_out() -> void:
	_intro_on = false
	_intro_t = 0.0


func update(dt: float) -> void:
	var p: Kart = race.player
	if p == null:
		return
	fade.color.a = maxf(fade.color.a - dt * 1.5, 0.0)
	_update_intro(dt)
	_update_item(p, dt)
	# lap / time
	var lap := clampi(p.lap, 1, Game.laps)
	if lap != _last_lap:
		if _last_lap != 0:
			_lap_s = 1.45
			_lap_v = 0.0
		_last_lap = lap
	var ls2 := spring(_lap_s, _lap_v, dt, 300.0, 14.0)
	_lap_s = ls2.x
	_lap_v = ls2.y
	lap_label.scale = Vector2(_lap_s, _lap_s)
	lap_label.text = "LAP %d/%d" % [lap, Game.laps]
	if race.free_drive:
		lap_label.text = "STARS %d/%d" % [race.stars_found, race.markers.size()]
	time_label.text = Game.format_time(race.race_time if race.state != "countdown" and race.state != "intro" else 0.0)
	if p.lap_times.size() > 0:
		var best := p.lap_times[0]
		for t in p.lap_times:
			best = minf(best, t)
		best_label.text = "Best lap  " + Game.format_time(best)
	# position: springs and wiggles when it changes
	if pos_label.place != p.place:
		pos_label.place = p.place
		pos_label.queue_redraw()
	pos_total.text = "/%d" % race.karts.size()
	if p.place != _last_place:
		var gained := _last_place != 0 and p.place < _last_place
		if _last_place != 0:
			_pos_s = 1.5 if gained else 0.7
			_pos_v = 0.0
			_pos_r = -0.2 if gained else 0.14
		_last_place = p.place
	var ps := spring(_pos_s, _pos_v, dt, 280.0, 12.0)
	_pos_s = ps.x
	_pos_v = ps.y
	_pos_r = lerpf(_pos_r, 0.0, 1.0 - exp(-7.0 * dt))
	pos_label.pivot_offset = pos_label.size * Vector2(0.75, 0.62)
	pos_label.scale = Vector2(_pos_s, _pos_s)
	pos_label.rotation = _pos_r * sin(Time.get_ticks_msec() * 0.025) if absf(_pos_r) > 0.005 else 0.0
	# centre text: spring in, then puff out
	if center_t > 0.0:
		center_t -= dt
		var cs := spring(center_s, center_v, dt, 320.0, 15.0)
		center_s = cs.x
		center_v = cs.y
		var out := clampf(1.0 - center_t / 0.25, 0.0, 1.0)
		center_label.scale = Vector2.ONE * (center_s + out * out * 0.35)
		center_label.rotation = lerpf(center_label.rotation, 0.0, 1.0 - exp(-12.0 * dt))
		center_label.modulate.a = 1.0 - out
	else:
		center_label.text = ""
	center_ring.step(dt)
	finish_fx.step(dt)
	# ribbon
	if banner_t > 0.0:
		banner_t -= dt
		var e := banner_dur - banner_t
		if e < 0.42:
			ribbon.slide = 1.0 - ease_out_back(e / 0.42)
		elif banner_t < 0.3:
			var k := 1.0 - banner_t / 0.3
			ribbon.slide = -k * k * k
		else:
			ribbon.slide = 0.0
		ribbon.queue_redraw()
	elif ribbon.visible:
		ribbon.visible = false
	wrong_label.visible = p.wrong_way > 1.2 and int(Time.get_ticks_msec() / 300) % 2 == 0
	_update_speed(p)
	if p.drifting or drift_bar.visible:
		drift_bar.queue_redraw()
	minimap.dots.queue_redraw()


func _update_speed(p: Kart) -> void:
	var boost: float = clampf(p.boost_time * 2.0, 0.0, 1.0) if race.state != "done" or p.boost_time > 0.0 else 0.0
	var spd: float = clampf((p.fspeed / maxf(p.top_base, 1.0) - 0.8) / 0.35, 0.0, 1.0)
	if race.state == "intro" or race.state == "countdown":
		spd = 0.0
	var amt: float = speed_mat.get_shader_parameter("amount")
	amt = lerpf(amt, boost, 0.25 if boost > amt else 0.08)
	var sp: float = speed_mat.get_shader_parameter("speed")
	sp = lerpf(sp, spd, 0.06)
	speed_mat.set_shader_parameter("amount", amt)
	speed_mat.set_shader_parameter("speed", sp)
	var vs := root.size
	var aspect := vs.x / maxf(vs.y, 1.0)
	speed_mat.set_shader_parameter("aspect", aspect)
	speedlines.visible = amt > 0.01 or sp > 0.01
	if _blur_ok:
		blur_mat.set_shader_parameter("strength", amt)
		blur_mat.set_shader_parameter("aspect", aspect)
		speedblur.visible = amt > 0.03


func _update_intro(dt: float) -> void:
	_intro_t += dt
	var bar_h := 0.0
	if _intro_on:
		bar_h = smoothstep(0.0, 0.5, _intro_t)
		intro_title.slide = 1.0 - ease_out_back((_intro_t - 0.35) / 0.55)
		_play_a = 0.0
	elif bars[0].visible:
		bar_h = 1.0 - smoothstep(0.0, 0.45, _intro_t)
		intro_title.slide = -pow(clampf(_intro_t / 0.35, 0.0, 1.0), 3.0)
		if _intro_t > 0.5:
			for b in bars:
				b.visible = false
			intro_title.visible = false
	if bars[0].visible:
		bars[0].offset_top = -110.0 + bar_h * 110.0
		bars[0].offset_bottom = bar_h * 110.0
		bars[1].offset_top = -bar_h * 110.0
		bars[1].offset_bottom = 110.0 - bar_h * 110.0
		intro_title.queue_redraw()
	if not _intro_on:
		_play_a = minf(_play_a + dt * 2.5, 1.0)
	for w in _play_widgets:
		w.modulate.a = _play_a
	item_panel.scale = Vector2.ONE * lerpf(0.6, 1.0, ease_out_back(_play_a))


func _update_item(p: Kart, dt: float) -> void:
	# reel: starts fast and eases to a stop exactly on the item that was rolled
	var accent: Color = ITEM_ACCENT.get(_shown_item, Color(0.35, 0.9, 1.0))
	if p.roulette > 0.0:
		if not _rolling:
			_rolling = true
			_reel_x = 0.0
			var res := REEL.find(p.roulette_result)
			_reel_base = posmod((res if res >= 0 else 0) - 14, REEL.size())
			_icon_s = 0.6
			_icon_v = 0.0
		var tau := clampf(1.0 - p.roulette / 1.4, 0.0, 1.0)
		var nx := 14.0 * (1.0 - pow(1.0 - tau, 2.4))
		if int(nx) != int(_reel_x) and not Game.autotest:
			Game.play_sfx("tick", -12.0, 1.1 + 0.4 * (1.0 - tau))
		var vel := (nx - _reel_x) / maxf(dt, 0.001)
		_reel_x = nx
		var i0 := int(floor(_reel_x))
		item_icon.item = REEL[(_reel_base + i0) % REEL.size()]
		item_icon.item2 = REEL[(_reel_base + i0 + 1) % REEL.size()]
		item_icon.scroll = _reel_x - i0
		item_icon.ghost = clampf(vel / 25.0, 0.0, 1.0)
		_spin = minf(_spin + dt * 6.0, 1.0)
		accent = ITEM_ACCENT.get(item_icon.item, accent)
	else:
		if _rolling:
			_rolling = false
			_pop_t = 0.0
			_icon_s = 1.5
			_icon_v = 0.0
		item_icon.scroll = 0.0
		item_icon.ghost = 0.0
		item_icon.item2 = ""
		if p.item != "":
			_shown_item = p.item
			_out_t = 9.0
			item_icon.item = p.item
		elif _shown_item != "":
			# just used: shrink and spin out
			if _out_t > 0.3:
				_out_t = 0.0
			_out_t += dt
			item_icon.item = _shown_item
			if _out_t >= 0.22:
				_shown_item = ""
				item_icon.item = ""
				_icon_s = 1.0
		else:
			item_icon.item = ""
		_spin = maxf(_spin - dt * 3.0, 0.0)
	var sv := spring(_icon_s, _icon_v, dt, 360.0, 14.0)
	_icon_s = sv.x
	_icon_v = sv.y
	var s := _icon_s
	if _shown_item != "" and p.item == "" and not _rolling:
		s = maxf(1.0 - _out_t / 0.22, 0.0)
		item_icon.draw_rot = _out_t * 6.0
	else:
		item_icon.draw_rot = 0.0
	item_icon.draw_scale = s
	_pop_t += dt
	var pulse := maxf(1.0 - _pop_t / 0.35, 0.0)
	var empty := 1.0 if (item_icon.item == "" and not _rolling) else 0.0
	for m in slot_mats:
		m.set_shader_parameter("pulse", pulse)
		m.set_shader_parameter("spin", _spin)
		m.set_shader_parameter("empty", empty)
		m.set_shader_parameter("accent", accent)
	item_panel.rotation = sin(_pop_t * 30.0) * 0.06 * pulse
	item_icon.queue_redraw()


# ------------------------------------------------------------------ pause

func _unhandled_input(e: InputEvent) -> void:
	# The HUD keeps running while the game is paused, so Esc/P/Start can also unpause.
	if race == null or Game.autotest:
		return
	if e.is_action_pressed("pause") and race.state in ["race", "countdown"]:
		race.set_paused(not race.paused)
		get_viewport().set_input_as_handled()
	elif race.paused and e.is_action_pressed("ui_cancel"):
		race.set_paused(false)
		get_viewport().set_input_as_handled()


func _menu_button(text: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(420, 78)
	b.add_theme_font_override("font", TITLE_FONT)
	b.add_theme_font_size_override("font_size", 42)
	var normal := panel_style(Color(0.1, 0.35, 0.85, 0.95), 20)
	var hover := panel_style(Color(1.0, 0.6, 0.15, 1.0), 20)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.focus_entered.connect(func(): Game.play_sfx("menu_move", -6.0))
	# the mouse moves the keyboard focus too, so only one button is ever highlighted
	b.mouse_entered.connect(b.grab_focus)
	parent.add_child(b)
	return b


func _build_pause() -> void:
	pause_menu = Control.new()
	pause_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_menu.visible = false
	add_child(pause_menu)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.1, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_menu.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -210
	box.offset_top = -200
	box.add_theme_constant_override("separation", 18)
	pause_menu.add_child(box)
	var title := Label.new()
	title.text = "PAUSED"
	title.label_settings = ls(90, Color(1, 0.9, 0.35), 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var resume := _menu_button("Resume", box)
	resume.pressed.connect(func(): race.set_paused(false))
	var restart := _menu_button("Restart", box)
	restart.pressed.connect(func(): Game.start_race())
	var quit := _menu_button("Quit to Menu", box)
	quit.pressed.connect(func(): Game.go_title())


func show_pause(on: bool) -> void:
	pause_menu.visible = on
	if on:
		(pause_menu.get_child(1).get_child(1) as Button).grab_focus()


# ------------------------------------------------------------------ results

func show_results(rows: Array, player_place: int, new_record: bool) -> void:
	var gp: bool = Game.mode == "gp"
	var tt: bool = Game.mode == "time_trial"
	if gp:
		Game.cup_apply_results(rows)
	var lap_record := false
	var best_lap := 0.0
	if tt and race and race.player and race.player.lap_times.size() > 0:
		best_lap = race.player.lap_times[0]
		for lt in race.player.lap_times:
			best_lap = minf(best_lap, lt)
		lap_record = Game.submit_best_lap(best_lap)
	# Styled to match the front end (MenuUI): a shader plate panel, a display-type
	# headline, medal badges, portraits on racer-colour halos, a gold player row and
	# raised buttons with the gold focus ring. Rows slide in one after another.
	var win := player_place == 1 and not tt
	var accent: Color = MenuUI.GOLD if (player_place <= 3 or tt) else MenuUI.CYAN
	results_panel = Control.new()
	results_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(results_panel)
	var dim := ColorRect.new()
	dim.color = Color(MenuUI.DEEP, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	results_panel.add_child(dim)
	if win:
		var conf := MenuUI.Confetti.new()
		conf.loop = false
		conf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		results_panel.add_child(conf)
		conf.burst.call_deferred(90)
	var panel := Control.new()
	_anchor(panel, Control.PRESET_CENTER, Vector2(-560, -470), Vector2(1120, 940))
	panel.pivot_offset = Vector2(560, 470)
	results_panel.add_child(panel)
	var plate := MenuUI.Plate.new()
	plate.size = Vector2(1120, 940)
	panel.add_child(plate)
	plate.param("radius", 30.0).param("accent", accent).param("flood", 0.0).param("sparkle", 0.0).param("glow", 0.55).param("border", 2.5)
	plate.sel = 0.4
	# pop the panel in
	panel.scale = Vector2(0.85, 0.85)
	panel.modulate.a = 0.0
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.25)
	# headline: an overline pill, then the result in big display type
	var msg := "YOU WIN!" if player_place == 1 else ("Podium finish!" if player_place <= 3 else "Race complete")
	if tt:
		msg = "Time Trial complete"
	var over := "RACE RESULTS"
	if gp:
		over = "%s  ·  RACE %d OF %d" % [Game.cup_name().to_upper(), Game.cup_race + 1, Game.cup_size()]
	elif tt:
		over = "TIME TRIAL"
	# Starway's rally and Free Drive name their own result
	if race and not race.results_heading.is_empty():
		over = race.results_heading[0]
		msg = race.results_heading[1]
	var head := MenuUI.Painter.new()
	head.size = Vector2(1120, 150)
	head.pivot_offset = Vector2(560, 96)
	head.fn = func(ci: CanvasItem, r: Rect2, _t: float) -> void:
		var cw := MenuUI.text_width(over, 17, "caps") + 38.0
		var px := (r.size.x - cw) * 0.5
		MenuUI.pill(ci, Rect2(px, 26, cw, 34), accent, accent.darkened(0.5))
		MenuUI.text(ci, Vector2(px, 49), over, 17, Color(MenuUI.DEEP, 0.92) if accent.get_luminance() > 0.5 else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, cw, "caps")
		var hs := 82 if msg.length() < 16 else 70
		MenuUI.pop_text(ci, Vector2(0, 138), msg, hs, accent.lerp(Color.WHITE, 0.15) if accent == MenuUI.GOLD else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		var hw := MenuUI.text_width(msg, hs, "display")
		for sgn in [-1.0, 1.0]:
			MenuUI.star(ci, Vector2(r.size.x * 0.5 + sgn * (hw * 0.5 + 34.0), 108), 11.0, Color(accent, 0.95))
	panel.add_child(head)
	head.scale = Vector2(0.6, 0.6)
	head.modulate.a = 0.0
	var ht := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	ht.tween_property(head, "scale", Vector2.ONE, 0.5).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ht.tween_property(head, "modulate:a", 1.0, 0.2).set_delay(0.12)
	var y := 176.0
	if tt:
		# lap-by-lap breakdown instead of a field of rivals
		var laps_list: Array = race.player.lap_times if race and race.player else []
		for i in laps_list.size():
			var lt: float = laps_list[i]
			var is_best := is_equal_approx(lt, best_lap)
			y = _result_row(panel, y, "Lap %d" % (i + 1), Game.format_time(lt), is_best, false, i)
		var total: float = rows[0]["time"] if rows.size() > 0 else 0.0
		y = _result_row(panel, y + 10.0, "Total", Game.format_time(total), false, true, laps_list.size())
		var rec_text := ""
		if new_record:
			rec_text = "New best time!"
		if lap_record:
			rec_text += ("   " if rec_text != "" else "") + "New best lap!"
		if rec_text == "":
			rec_text = "Best time  %s     Best lap  %s" % [Game.format_time(Game.get_best_time()), Game.format_time(Game.get_best_lap())]
		_record_line(panel, y + 8.0, rec_text, new_record or lap_record)
	else:
		var n := rows.size()
		var gap := 70.0 if n <= 8 else 560.0 / n
		var rh := gap - 8.0
		for r in rows:
			var is_p: bool = r["player"]
			var place := int(r["place"])
			var ci := _char_index(str(r.get("char", r["name"])))
			var rc: Color = MenuUI.racer_color(Game.CHARACTERS[ci]) if ci >= 0 else (r["color"] as Color)
			var pts_text := ""
			if gp:
				pts_text = "+%d" % (Game.CUP_POINTS[place - 1] if place <= Game.CUP_POINTS.size() else 0)
			var time_text: String = Game.format_time(r["time"]) + ("" if r["done"] else "*")
			var nm := str(r["name"])
			var ink: Color = MenuUI.DEEP if is_p else MenuUI.PAPER
			var draw_row := func(c: CanvasItem, rr: Rect2) -> void:
				var cy := rr.size.y * 0.5
				# medal badge for the podium places, a number chip for the rest
				var bc := Vector2(44, cy)
				var br := minf(25.0, rh * 0.42)
				if place <= 3:
					var mc: Color = MenuUI.PLACE_COLS[place - 1]
					c.draw_circle(bc + Vector2(0, 3), br, Color(MenuUI.DEEP, 0.55))
					c.draw_circle(bc, br, mc.darkened(0.25))
					c.draw_circle(bc, br - 4.0, mc)
					c.draw_arc(bc, br - 5.0, PI * 1.1, PI * 1.9, 16, Color(1, 1, 1, 0.6), 2.0, true)
					MenuUI.text(c, bc + Vector2(-br, br * 0.42), str(place), int(br * 1.15), Color(MenuUI.DEEP, 0.92), HORIZONTAL_ALIGNMENT_CENTER, br * 2.0, "place")
				else:
					c.draw_style_box(MenuUI.box(Color(MenuUI.DEEP, 0.55) if not is_p else Color(MenuUI.DEEP, 0.25), 10), Rect2(bc - Vector2(br, br * 0.8), Vector2(br * 2.0, br * 1.6)))
					MenuUI.text(c, bc + Vector2(-br, br * 0.4), str(place), int(br * 1.05), ink if is_p else MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_CENTER, br * 2.0, "place")
				# the racer's portrait on a halo of their colour
				var pc := Vector2(118, cy)
				var pr := minf(27.0, rh * 0.46)
				c.draw_circle(pc, pr + 3.0, Color(MenuUI.DEEP, 0.5))
				c.draw_circle(pc, pr, rc)
				c.draw_circle(pc, pr * 0.72, rc.lerp(Color.WHITE, 0.35))
				var tex: Texture2D = _small_portrait(ci)
				if tex:
					# the picture as a disc inside the halo ring, framed on the head
					var pts := PackedVector2Array()
					var uvs := PackedVector2Array()
					for k in 28:
						var d := Vector2.from_angle(TAU * k / 28.0)
						pts.append(pc + d * (pr - 3.5))
						uvs.append(Vector2(0.5, 0.44) + d * 0.4)
					c.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
				else:
					MenuUI.text(c, pc + Vector2(-pr, pr * 0.42), nm.substr(0, 1), int(pr * 1.15), MenuUI.DEEP, HORIZONTAL_ALIGNMENT_CENTER, pr * 2.0, "place")
				var fs := int(minf(36.0, rh * 0.58))
				var available := 268.0 if is_p else 340.0
				while fs > 16 and MenuUI.text_width(nm, fs, "strong") > available:
					fs -= 1
				var base_y := cy + fs * 0.36
				MenuUI.text(c, Vector2(166, base_y), nm, fs, ink, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
				if is_p:
					var nw := MenuUI.text_width(nm, fs, "strong")
					var yw := MenuUI.text_width("YOU", 15, "caps") + 20.0
					MenuUI.pill(c, Rect2(166 + nw + 14, cy - 14, yw, 28), MenuUI.DEEP, Color(0, 0, 0, 0.4))
					MenuUI.text(c, Vector2(166 + nw + 14, cy + 6), "YOU", 15, MenuUI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, yw, "caps")
				if pts_text != "":
					MenuUI.text(c, Vector2(520, base_y), pts_text, fs, MenuUI.DEEP if is_p else MenuUI.LIME, HORIZONTAL_ALIGNMENT_LEFT, -1, "num")
				MenuUI.text(c, Vector2(rr.size.x - 380, base_y), time_text, fs, ink if is_p else Color("ffe9b8"), HORIZONTAL_ALIGNMENT_RIGHT, 350, "num")
			var row := MenuUI.Card.new()
			row.kind = "primary" if is_p else "panel"
			row.interactive = false
			row.radius = 14.0
			row.accent = MenuUI.GOLD if is_p else rc
			row.tab = 0.0 if is_p else 6.0
			row.content = draw_row
			row.position = Vector2(50, y)
			row.size = Vector2(1020, rh)
			panel.add_child(row)
			if not is_p:
				row.plate.param("top_col", Color(0.16, 0.16, 0.4, 0.75)).param("bot_col", Color(0.07, 0.07, 0.22, 0.75)).param("shadow", 0.5).param("pattern", 0.5)
			else:
				row.set_selected(true)
			row.intro(0.22 + 0.06 * place)
			row.queue_redraw()
			y += gap
		if new_record:
			_record_line(panel, y + 2.0, "New best time!", true)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 30)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.position = Vector2(40, 832)
	buttons.size = Vector2(1040, 80)
	panel.add_child(buttons)
	var cursor := MenuUI.Cursor.new()
	cursor.arrow = false
	panel.add_child(cursor)
	var list: Array[Button] = []
	if gp:
		var nxt := _result_button("Standings", buttons, true)
		nxt.pressed.connect(func(): Game.go_title("standings"))
		list.append(nxt)
	else:
		var again := _result_button("Retry" if tt else "Race Again", buttons, true)
		again.pressed.connect(func(): Game.start_race())
		var change := _result_button("Change Track", buttons)
		change.pressed.connect(func(): Game.go_title("track"))
		var menu := _result_button("Main Menu", buttons)
		menu.pressed.connect(func(): Game.go_title("main"))
		list = [again, change, menu]
		for bt in list:
			bt.custom_minimum_size = Vector2(320, 80)
	# the gold focus ring glides to whichever button has focus
	for bt in list:
		bt.focus_entered.connect(func() -> void:
			if is_instance_valid(cursor):
				cursor.go(Rect2(buttons.position + bt.position, bt.size).grow(7.0), 26.0))
	# Up/Down move between the buttons as well as Left/Right
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var nxt_b := list[(i + 1) % list.size()]
		list[i].focus_neighbor_top = list[i].get_path_to(prev)
		list[i].focus_neighbor_bottom = list[i].get_path_to(nxt_b)
		list[i].focus_neighbor_left = list[i].get_path_to(prev)
		list[i].focus_neighbor_right = list[i].get_path_to(nxt_b)
	list[0].grab_focus()
	# the box lays its buttons out at the end of this frame: place the ring then
	_place_ring.call_deferred(cursor, buttons, list)


func _place_ring(cursor: MenuUI.Cursor, buttons: Control, list: Array[Button]) -> void:
	if not is_instance_valid(cursor):
		return
	for bt in list:
		if is_instance_valid(bt) and bt.has_focus():
			cursor.go(Rect2(buttons.position + bt.position, bt.size).grow(7.0), 26.0)


static var _portraits_small: Dictionary = {}


## The front end's racer portrait, downscaled once (smoothly) for the small results
## rows: drawing the full-size picture that small shimmers.
static func _small_portrait(ci: int) -> Texture2D:
	if ci < 0:
		return null
	if _portraits_small.has(ci):
		return _portraits_small[ci]
	var full: Texture2D = MenuUI.portraits.get(ci)
	if full == null:
		return null
	var img := full.get_image()
	if img == null or img.is_empty():
		return null
	img.resize(112, 112, Image.INTERPOLATE_LANCZOS)
	var t := ImageTexture.create_from_image(img)
	_portraits_small[ci] = t
	return t


## Which racer a results row belongs to (by name), or -1.
func _char_index(nm: String) -> int:
	for i in Game.CHARACTERS.size():
		if str(Game.CHARACTERS[i].get("name", "")) == nm:
			return i
	return -1


## A Time Trial row: label on the left, time on the right. best marks the best lap
## (a lime tag); total is the gold row.
func _result_row(panel: Control, y: float, left: String, right: String, best := false, total := false, idx := 0) -> float:
	var draw_row := func(c: CanvasItem, rr: Rect2) -> void:
		var ink: Color = MenuUI.DEEP if total else MenuUI.PAPER
		var by := rr.size.y * 0.5 + 14.0
		MenuUI.text(c, Vector2(30, by), left, 38, ink, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
		if best:
			var bw := MenuUI.text_width("BEST", 15, "caps") + 22.0
			MenuUI.pill(c, Rect2(200, rr.size.y * 0.5 - 14, bw, 28), MenuUI.LIME, MenuUI.LIME.darkened(0.5))
			MenuUI.text(c, Vector2(200, rr.size.y * 0.5 + 6), "BEST", 15, MenuUI.DEEP, HORIZONTAL_ALIGNMENT_CENTER, bw, "caps")
		MenuUI.text(c, Vector2(rr.size.x - 420, by), right, 38, ink if total else (MenuUI.LIME if best else Color("ffe9b8")), HORIZONTAL_ALIGNMENT_RIGHT, 390, "num")
	var row := MenuUI.Card.new()
	row.kind = "primary" if total else "panel"
	row.interactive = false
	row.radius = 14.0
	row.tab = 0.0 if total else 6.0
	row.accent = MenuUI.LIME if best else MenuUI.GOLD
	row.content = draw_row
	row.position = Vector2(150, y)
	row.size = Vector2(820, 64)
	panel.add_child(row)
	if not total:
		row.plate.param("top_col", Color(0.16, 0.16, 0.4, 0.75)).param("bot_col", Color(0.07, 0.07, 0.22, 0.75)).param("shadow", 0.5).param("pattern", 0.5)
	row.intro(0.25 + 0.07 * idx)
	row.queue_redraw()
	return y + 74.0


## A centred line under the table: a lime pill with a star for a new record, plain text otherwise.
func _record_line(panel: Control, y: float, text: String, good: bool) -> void:
	var p := MenuUI.Painter.new()
	p.position = Vector2(0, y)
	p.size = Vector2(1120, 52)
	p.fn = func(c: CanvasItem, r: Rect2, _t: float) -> void:
		var fs := 30
		var tw := MenuUI.text_width(text, fs, "strong")
		if good:
			var w := tw + 92.0
			var x := (r.size.x - w) * 0.5
			MenuUI.pill(c, Rect2(x, 4, w, 44), MenuUI.LIME, MenuUI.LIME.darkened(0.55))
			MenuUI.star(c, Vector2(x + 28, 26), 10.0, MenuUI.DEEP)
			MenuUI.text(c, Vector2(x + 46, 37), text, fs, MenuUI.DEEP, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
		else:
			MenuUI.text(c, Vector2(0, 36), text, fs - 2, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, "strong")
	panel.add_child(p)
	p.modulate.a = 0.0
	var tw2 := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw2.tween_property(p, "modulate:a", 1.0, 0.3).set_delay(0.8)


## A results button in the front-end style: a shader plate (gold for the main
## action), display type, and a springy pop when it takes focus.
func _result_button(text: String, parent: Control, primary := false) -> Button:
	var b := ResultButton.new()
	b.primary = primary
	b.text = text
	b.custom_minimum_size = Vector2(420, 80)
	parent.add_child(b)
	return b


# ------------------------------------------------------------------ widgets

class PosBadge extends Control:
	## Race position: a thick, forward-leaning number with a warm face, a dark
	## offset edge for weight and a smaller raised suffix. Original Manny Kart style.
	var place := 1
	const EDGE := Color(0.2, 0.05, 0.12)
	const INK := Color(0.05, 0.03, 0.1)
	const PALETTES := [
		[Color(1.0, 0.98, 0.66), Color(1.0, 0.78, 0.14), Color(1.0, 0.44, 0.08)],
		[Color(1.0, 0.97, 0.9), Color(1.0, 0.82, 0.62), Color(0.95, 0.52, 0.36)],
		[Color(1.0, 0.9, 0.62), Color(1.0, 0.6, 0.24), Color(0.9, 0.32, 0.12)],
		[Color(1.0, 0.86, 0.7), Color(1.0, 0.5, 0.34), Color(0.86, 0.22, 0.24)],
	]
	var _mat: ShaderMaterial

	func _ready() -> void:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/hud_pos.gdshader")
		material = _mat

	func _glyphs(font: Font, pos: Vector2, text: String, fs: int, sc: float, rot: float, depth: int) -> void:
		# one run of text, leaning forward and slightly rotated; always drawn at the
		# same font size and scaled, so the face gradient lines up for every run
		var x := Transform2D(rot, Vector2(sc, sc), 0.0, pos) * Transform2D(Vector2(1, 0), Vector2(-0.24, 1), Vector2.ZERO)
		draw_set_transform_matrix(x)
		var step := Vector2(1.6, 1.9) / sc
		var o := int(round(13.0 / sc))
		for k in range(depth, 0, -1):
			draw_string_outline(font, step * k, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o, EDGE)
			draw_string(font, step * k, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, EDGE)
		draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(round(11.0 / sc)), INK)
		draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

	func _draw() -> void:
		var font: Font = HUD.TITLE_FONT
		var txt := Game.ordinal(place)
		var num := str(place)
		var suf := txt.substr(num.length())
		var pal: Array = PALETTES[clampi(place - 1, 0, PALETTES.size() - 1)]
		var fs := 168
		var ssc := 0.4
		if _mat:
			_mat.set_shader_parameter("top_col", pal[0])
			_mat.set_shader_parameter("mid_col", pal[1])
			_mat.set_shader_parameter("bot_col", pal[2])
			# glyph space: the cap top sits ~0.72 of the size above the baseline
			_mat.set_shader_parameter("y_top", -fs * 0.72)
			_mat.set_shader_parameter("y_bot", 0.0)
		var nw := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sw := font.get_string_size(suf, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * ssc
		var base := size.y - 26.0
		var x0 := size.x - nw - sw - 18.0
		_glyphs(font, Vector2(x0, base), num, fs, 1.0, -0.035, 6)
		_glyphs(font, Vector2(x0 + nw + 2.0, base - fs * 0.36), suf, fs, ssc, 0.05, 4)
		draw_set_transform_matrix(Transform2D.IDENTITY)


class ItemIcon extends Control:
	## Item stickers. While the reel spins, two stacked icons scroll down with
	## faint ghost copies for motion blur; an empty slot shows a soft "?".
	var item := ""
	var item2 := ""
	var scroll := 0.0
	var ghost := 0.0
	var draw_scale := 1.0
	var draw_rot := 0.0
	var _a := 1.0
	const INK := Color(0.02, 0.02, 0.07)

	func _col(c: Color) -> Color:
		return Color(c, c.a * _a)

	# every shape gets a dark outline first, so the icons read like stickers
	func _poly(pts: PackedVector2Array, col: Color) -> void:
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, _col(INK), 7.0 * size.x / 112.0, true)
		draw_colored_polygon(pts, _col(col))

	func _circ(p: Vector2, r: float, col: Color) -> void:
		if col.a > 0.95 and r > 6.0 * size.x / 112.0:
			draw_circle(p, r + 3.5 * size.x / 112.0, _col(INK))
		draw_circle(p, r, _col(col))

	func _draw() -> void:
		if item == "" and item2 == "":
			# empty slot: a soft embossed question mark
			var f: Font = HUD.TITLE_FONT
			var fs := int(size.y * 0.62)
			var sz := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var at := Vector2((size.x - sz.x) * 0.5, size.y * 0.5 + fs * 0.36)
			draw_string(f, at + Vector2(0, 3), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0.1, 0.25))
			draw_string(f, at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.2))
			return
		var h := size.y
		var cc := size * 0.5
		draw_set_transform_matrix(Transform2D(draw_rot, Vector2(draw_scale, draw_scale), 0.0, cc) * Transform2D(0.0, -cc))
		var mm := material as ShaderMaterial
		if mm:
			mm.set_shader_parameter("draw_scale", draw_scale)
			mm.set_shader_parameter("draw_rot", draw_rot)
		if scroll <= 0.0 and ghost <= 0.0:
			_a = 1.0
			_icon(item, size * 0.5)
			return
		# reel: current icon moves down out of the well, the next drops in from above
		for g in [2, 1, 0]:
			if g > 0 and ghost < 0.05:
				continue
			_a = 1.0 if g == 0 else ghost * (0.35 if g == 1 else 0.15)
			var dy := -float(g) * 0.16 * h * ghost
			_icon(item, size * 0.5 + Vector2(0, scroll * h + dy))
			if item2 != "":
				_icon(item2, size * 0.5 + Vector2(0, (scroll - 1.0) * h + dy))
		_a = 1.0

	func _icon(it: String, c: Vector2) -> void:
		# icons are drawn on a 112-unit grid so they fill about 80% of the well
		var s := size.x / 112.0
		match it:
			"pulse":
				for side in [-1., 1.]:
					var a := 0. if side > 0. else PI
					for radius in [32, 44]:
						draw_arc(c, radius*s, a-.61, a+.61, 16, _col(INK), 11*s, true)
						draw_arc(c, radius*s, a-.61, a+.61, 16, _col(Color("ff9abb")), 5*s, true)
				_circ(c, 24*s, Color("ff397d"))
				var star := PackedVector2Array()
				for j in 8:
					star.append(c + Vector2.UP.rotated(j*PI/4.) * (19 if j%2 == 0 else 7)*s)
				draw_colored_polygon(star, _col(Color.WHITE))
			"magnet":
				# Horseshoe with chrome pole caps and a bolt in the air gap.
				var base := c + Vector2(0,8)*s
				for layer in 2:
					var width := (28 if layer == 0 else 21)*s
					var col := _col(INK if layer == 0 else Color("21e3c1"))
					draw_arc(base, 25*s, 0., PI, 28, col, width, true)
					for side in [-25, 25]:
						var pole := base + Vector2(side,0)*s
						draw_line(pole+Vector2.DOWN*s, pole+Vector2.UP*37*s, col, width, true)
				for x in [-25, 25]:
					draw_rect(Rect2(c+Vector2(x-10,-29)*s,Vector2(20,13)*s),_col(Color.WHITE))
				var spark := PackedVector2Array()
				for p in [Vector2(10,-46),Vector2(-11,-19),Vector2(-2,-19),Vector2(-9,2),Vector2(11,-25),Vector2(2,-25)]:
					spark.append(c+p*s)
				_poly(spark, Color("ffdf45"))
			"twin":
				for j in 2:
					var chevron := PackedVector2Array()
					var at := c + Vector2(0, 19-j*36)*s
					for p in [Vector2(-36,0),Vector2(0,-24),Vector2(36,0),Vector2(36,22),Vector2(0,0),Vector2(-36,22)]:
						chevron.append(at+p*s)
					_poly(chevron, Color("ff7933") if j == 0 else Color("ffdf48"))
					draw_polyline(PackedVector2Array([at+Vector2(-30,2)*s, at+Vector2(0,-17)*s, at+Vector2(29,2)*s]), _col(Color.WHITE), 4*s,true)
			"rocket":
				var body := PackedVector2Array([c + Vector2(-14, 30) * s, c + Vector2(-14, -20) * s, c + Vector2(0, -44) * s, c + Vector2(14, -20) * s, c + Vector2(14, 30) * s])
				_poly(PackedVector2Array([c + Vector2(-14, 18) * s, c + Vector2(-30, 40) * s, c + Vector2(-14, 32) * s]), Color(1, 0.85, 0.15))
				_poly(PackedVector2Array([c + Vector2(14, 18) * s, c + Vector2(30, 40) * s, c + Vector2(14, 32) * s]), Color(1, 0.85, 0.15))
				_poly(body, Color(0.15, 0.85, 0.95))
				_poly(PackedVector2Array([c + Vector2(-14, -20) * s, c + Vector2(0, -44) * s, c + Vector2(14, -20) * s]), Color(1, 1, 1))
				_circ(c + Vector2(0, -2) * s, 7 * s, Color(0.06, 0.1, 0.3))
				_circ(c + Vector2(0, -2) * s, 4 * s, Color(0.5, 0.9, 1.0))
				_circ(c + Vector2(0, 40) * s, 8 * s, Color(1.0, 0.6, 0.2))
			"goo":
				var g := Color(0.6, 0.25, 0.9)
				_circ(c + Vector2(0, 10) * s, 34 * s, g)
				_circ(c + Vector2(-26, 22) * s, 16 * s, g)
				_circ(c + Vector2(28, 24) * s, 13 * s, g)
				_circ(c + Vector2(-12, -2) * s, 9 * s, Color.WHITE)
				_circ(c + Vector2(12, -2) * s, 9 * s, Color.WHITE)
				_circ(c + Vector2(-11, -1) * s, 4 * s, Color.BLACK)
				_circ(c + Vector2(13, -1) * s, 4 * s, Color.BLACK)
				_circ(c + Vector2(-20, -8) * s, 5 * s, Color(1, 1, 1, 0.6))
			"jelly", "mega":
				var col := Color(0.3, 1.0, 0.6) if it == "jelly" else Color(1.0, 0.8, 0.15)
				var r := 34.0 if it == "jelly" else 42.0
				var pts := PackedVector2Array()
				for k in 21:
					var a := PI + PI * k / 20.0
					pts.append(c + Vector2(cos(a) * r, sin(a) * r + 14) * s)
				pts.append(c + Vector2(r, 26) * s)
				pts.append(c + Vector2(-r, 26) * s)
				_poly(pts, col)
				_circ(c + Vector2(-12, -6) * s, 7 * s, Color(1, 1, 1, 0.75))
				draw_line(c + Vector2(-8, 12) * s, c + Vector2(8, 12) * s, _col(Color(0.1, 0.3, 0.2)), 4 * s)
				if it == "mega":
					draw_line(c + Vector2(0, -2) * s, c + Vector2(0, 26) * s, _col(Color(1, 1, 1)), 6 * s)
					draw_line(c + Vector2(-14, 12) * s, c + Vector2(14, 12) * s, _col(Color(1, 1, 1)), 6 * s)
			"shield":
				for k in 6:
					var hue := float(k) / 6.0
					draw_arc(c, (40 - k * 2) * s, 0, TAU, 48, _col(Color.from_hsv(hue, 0.6, 1.0, 0.85)), 3 * s, true)
				_circ(c, 30 * s, Color(0.6, 0.9, 1.0, 0.25))
				_circ(c + Vector2(-14, -14) * s, 7 * s, Color(1, 1, 1, 0.8))


class DriftMeter extends Control:
	var hud
	var _back: StyleBoxFlat
	var _fill: StyleBoxFlat

	func _draw() -> void:
		var p: Kart = hud.race.player
		if p == null or not p.drifting:
			return
		var cols := Kart.SPARK_COLORS
		for k in 3:
			var filled := p.drift_tier > k
			var partial := 0.0
			var t0: float = 0.0 if k == 0 else Kart.TIER_TIMES[k - 1]
			var t1: float = Kart.TIER_TIMES[k]
			partial = clampf((p.drift_charge - t0) / (t1 - t0), 0.0, 1.0)
			# rounded pills on a dark backing with a fine edge in the tier colour
			var rect := Rect2(Vector2(k * 78, 0), Vector2(70, 20))
			if _back == null:
				_back = StyleBoxFlat.new()
				_back.bg_color = Color(0.03, 0.03, 0.09, 0.6)
				_back.set_corner_radius_all(10)
				_back.set_border_width_all(2)
				_back.anti_aliasing = true
				_fill = StyleBoxFlat.new()
				_fill.set_corner_radius_all(6)
				_fill.anti_aliasing = true
			_back.border_color = Color(cols[k], 0.9)
			draw_style_box(_back, rect)
			var w := 62.0 * (1.0 if filled else partial)
			if w > 2.0:
				_fill.bg_color = cols[k] if filled else Color(cols[k], 0.7)
				draw_style_box(_fill, Rect2(rect.position + Vector2(4, 4), Vector2(w, 12)))


class Minimap extends Control:
	## Track drawn once as a little road (dark keyline, cream verge, slate
	## surface, chequered start line); racer markers live on a child layer that
	## redraws every frame.
	var race
	var dots: MinimapDots
	var pts := PackedVector2Array()
	var mn := Vector2.ZERO
	var sc := 1.0
	var off := Vector2.ZERO
	var _built := false

	func _ready() -> void:
		dots = MinimapDots.new()
		dots.map = self
		dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dots)

	func _build() -> void:
		var td: TrackData = race.track
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for i in range(0, td.n, 4):
			var v := Vector2(td.pts[i].x, td.pts[i].z)
			lo = lo.min(v)
			hi = hi.max(v)
		var span := maxf(hi.x - lo.x, hi.y - lo.y)
		sc = (size.x - 40.0) / span
		off = (size - (hi - lo) * sc) * 0.5
		mn = lo
		pts.clear()
		for i in range(0, td.n, 4):
			pts.append(to_map(td.pts[i]))
		pts.append(pts[0])
		_built = true

	func to_map(p: Vector3) -> Vector2:
		return off + (Vector2(p.x, p.z) - mn) * sc

	func _draw() -> void:
		if race == null or race.track == null:
			return
		if not _built:
			_build()
		var shadow := PackedVector2Array()
		for q in pts:
			shadow.append(q + Vector2(2, 4))
		draw_polyline(shadow, Color(0.0, 0.0, 0.08, 0.22), 17.0, true)
		draw_polyline(pts, Color(0.04, 0.05, 0.16, 0.8), 16.0, true)
		draw_polyline(pts, Color(1.0, 0.95, 0.85, 0.95), 12.0, true)
		draw_polyline(pts, Color(0.2, 0.24, 0.4, 0.95), 7.5, true)
		if race.free_drive:
			# Free Drive's inner roads, from the hub out to the circuit
			var hub := to_map(Vector3.ZERO)
			for arm in StarwayRoute.SPOKES:
				var e: Vector2 = StarwayRoute.point(arm)
				var tip := to_map(Vector3(e.x, 0.0, e.y))
				draw_line(hub, tip, Color(0.04, 0.05, 0.16, 0.8), 9.0, true)
				draw_line(hub, tip, Color(1.0, 0.85, 0.5, 0.9), 5.0, true)
		# chequered start line across the road
		var s := to_map(race.track.pts[0])
		var sd := (to_map(race.track.pts[3]) - s).normalized()
		var sn := Vector2(-sd.y, sd.x)
		for i in 4:
			for j in 2:
				var c := Color.WHITE if (i + j) % 2 == 0 else Color(0.05, 0.05, 0.12)
				var a := s + sn * (-6.0 + i * 3.0) + sd * (j * 3.0 - 3.0)
				draw_colored_polygon(PackedVector2Array([a, a + sn * 3.0, a + sn * 3.0 + sd * 3.0, a + sd * 3.0]), c)


class MinimapDots extends Control:
	var map: Minimap

	func _draw() -> void:
		var race = map.race
		if race == null or not map._built:
			return
		var ink := Color(0.03, 0.03, 0.12, 0.9)
		# Free Drive: the stars still to find
		for m in race.markers:
			if m.visible:
				var sp: Vector2 = map.to_map(m.position)
				var star := PackedVector2Array()
				for j in 10:
					star.append(sp + Vector2.from_angle(-PI * 0.5 + j * TAU / 10.0) * (7.0 if j % 2 == 0 else 3.0))
				draw_colored_polygon(star, ink)
				var inner := PackedVector2Array()
				for j in 10:
					inner.append(sp + Vector2.from_angle(-PI * 0.5 + j * TAU / 10.0) * (5.2 if j % 2 == 0 else 2.2))
				draw_colored_polygon(inner, Color(1.0, 0.82, 0.3))
		# trailing racers first so the leaders sit on top
		var order: Array = race.karts.duplicate()
		order.sort_custom(func(a: Kart, b: Kart) -> bool: return a.place > b.place)
		for k in order:
			if k == race.player:
				continue
			var mp: Vector2 = map.to_map(k.position)
			draw_circle(mp, 7.5, ink)
			draw_circle(mp, 6.0, Color(1, 1, 1))
			draw_circle(mp, 4.3, k.char_data["kart"])
			if k.place == 1:
				draw_arc(mp, 10.0, 0, TAU, 20, Color(1.0, 0.82, 0.25), 2.5, true)
		var p: Kart = race.player
		if p:
			var pp: Vector2 = map.to_map(p.position)
			var fw := Vector2(p.heading.x, p.heading.z).normalized()
			if fw == Vector2.ZERO:
				fw = Vector2.UP
			var sd := Vector2(-fw.y, fw.x)
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
			draw_circle(pp, 15.0 + pulse * 3.0, Color(1, 1, 1, 0.16 + 0.1 * (1.0 - pulse)))
			var tri := PackedVector2Array([pp + fw * 13.0, pp - fw * 8.0 + sd * 9.5, pp - fw * 4.0, pp - fw * 8.0 - sd * 9.5])
			var outline := PackedVector2Array([pp + fw * 17.5, pp - fw * 11.0 + sd * 13.0, pp - fw * 6.0, pp - fw * 11.0 - sd * 13.0])
			draw_colored_polygon(outline, ink)
			draw_colored_polygon(tri, Color.WHITE)
			var inner := PackedVector2Array([pp + fw * 8.0, pp - fw * 5.0 + sd * 5.5, pp - fw * 2.5, pp - fw * 5.0 - sd * 5.5])
			draw_colored_polygon(inner, p.char_data["kart"])


class Ribbon extends Control:
	## A forward-leaning band: deep navy face, accent stripes top and bottom, a
	## bright leading tab and the text. `slide` moves it across (1 = off right,
	## 0 = in place, -1 = off left); the text trails the band slightly.
	var label: Label
	var sub_label: Label
	var color := Color.WHITE
	var slide := 0.0
	var urgent := false
	var tall := false

	func _ready() -> void:
		label = Label.new()
		label.label_settings = HUD.ls(64 if not tall else 84, Color.WHITE, 13)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if not tall else HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		if tall:
			sub_label = Label.new()
			sub_label.label_settings = HUD.ls(30, Color(0.85, 0.93, 1.0), 7, HUD.BODY_FONT)
			sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(sub_label)
		_layout()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and label:
			_layout()

	func _layout() -> void:
		if tall:
			label.position = Vector2(150, 4)
			label.size = Vector2(size.x - 170, 100)
			if sub_label:
				sub_label.position = Vector2(156, 96)
				sub_label.size = Vector2(size.x - 170, 40)
		else:
			label.position = Vector2.ZERO
			label.size = size
		label.pivot_offset = label.size * 0.5

	func set_text(t: String, c: Color, sub := "") -> void:
		if label == null:
			_ready()
		label.text = t
		label.label_settings.font_color = c
		color = c
		if sub_label:
			sub_label.text = sub

	var _ol := 0.0
	var _or := 0.0
	var _based := false

	func _process(_dt: float) -> void:
		if not visible:
			return
		if not _based:
			_based = true
			_ol = offset_left
			_or = offset_right
		var d := slide * (1920.0 + size.x) * 0.75
		offset_left = _ol + d
		offset_right = _or + d
		label.position.x = (150.0 if tall else 0.0) + slide * 160.0
		if urgent:
			var k := 1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.018)
			label.scale = Vector2(k, k)
		else:
			label.scale = Vector2.ONE

	func _draw() -> void:
		var h := size.y
		var lean := h * 0.32
		var x0 := 0.0
		var x1 := size.x
		var navy := Color(0.04, 0.06, 0.2, 0.86)
		var navy2 := Color(0.1, 0.14, 0.38, 0.86)
		# soft drop shadow
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + lean + 6, 10), Vector2(x1 + 6, 10), Vector2(x1 - lean + 6, h + 10), Vector2(x0 + 6, h + 10)]), Color(0, 0, 0.06, 0.25))
		# face with a vertical gradient
		draw_polygon(PackedVector2Array([Vector2(x0 + lean, 0), Vector2(x1, 0), Vector2(x1 - lean, h), Vector2(x0, h)]),
			PackedColorArray([navy2, navy2, navy, navy]))
		# accent stripes top and bottom
		var st := 7.0
		var ac := Color(color, 0.95)
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + lean, 0), Vector2(x1, 0), Vector2(x1 - lean * st / h, st), Vector2(x0 + lean - lean * st / h, st)]), ac)
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + lean * st / h, h - st), Vector2(x1 - lean + lean * st / h, h - st), Vector2(x1 - lean, h), Vector2(x0, h)]), ac)
		# leading tabs on the left: two bright slanted blocks
		var tab_w := h * (0.55 if tall else 0.32)
		for i in 2:
			var tx := x0 + 14.0 + i * (tab_w * 0.62)
			var col := Color(color.lightened(0.15), 1.0 if i == 0 else 0.55)
			draw_colored_polygon(PackedVector2Array([Vector2(tx + lean, 0), Vector2(tx + lean + tab_w * 0.42, 0), Vector2(tx + tab_w * 0.42, h), Vector2(tx, h)]), col)


class CountRing extends Control:
	## Burst behind the countdown numbers: an expanding ring and short rays.
	var t := 9.0
	var col := Color.WHITE
	var big := 1.0

	func fire(c: Color, b: float) -> void:
		t = 0.0
		col = c
		big = b
		visible = true

	func step(dt: float) -> void:
		if t > 0.7:
			if visible:
				visible = false
			return
		t += dt
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var k := clampf(t / 0.6, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		var a := 1.0 - k
		var r := lerpf(60.0, 230.0 * big, e)
		draw_arc(c, r, 0, TAU, 64, Color(col, 0.75 * a), lerpf(26.0, 3.0, e), true)
		draw_arc(c, r * 0.78, 0, TAU, 64, Color(1, 1, 1, 0.45 * a), lerpf(10.0, 1.5, e), true)
		var n := 12
		for i in n:
			var ang := TAU * i / n + 0.13
			var dir := Vector2(cos(ang), sin(ang) * 0.8)
			var r0 := r * 0.9
			var r1 := r * (1.05 + 0.25 * (i % 2))
			draw_line(c + dir * r0, c + dir * r1, Color(col.lightened(0.3), a * 0.9), lerpf(10.0, 2.0, e), true)


class FinishSplash extends Control:
	## Two chequered bands sweep in from opposite sides behind FINISH!, with a
	## warm glow band, then fade.
	var t := 9.0

	func fire() -> void:
		t = 0.0
		visible = true

	func step(dt: float) -> void:
		if t > 2.8:
			if visible:
				visible = false
			return
		t += dt
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var cy := 190.0
		var a := 1.0 - smoothstep(2.2, 2.8, t)
		var e := HUD.ease_out_back(t / 0.5)
		# glow band
		draw_rect(Rect2(0, cy - 66, w, 132), Color(1.0, 0.78, 0.25, 0.2 * a * clampf(t * 4.0, 0.0, 1.0)))
		var sq := 28.0
		var lean := 0.35
		for band in 2:
			var y0 := cy - 122.0 if band == 0 else cy + 66.0
			var dirx := 1.0 if band == 0 else -1.0
			var shift := (1.0 - e) * w * dirx + t * 40.0 * dirx
			var cols := int(w / sq) + 4
			for row in 2:
				for i in cols:
					var x := -sq * 2.0 + i * sq + shift
					var y := y0 + row * sq
					var cc := Color(1, 1, 1, 0.95 * a) if (i + row) % 2 == 0 else Color(0.05, 0.05, 0.12, 0.9 * a)
					var lx := -lean * sq * row
					draw_colored_polygon(PackedVector2Array([Vector2(x + lx, y), Vector2(x + sq + lx, y), Vector2(x + sq + lx - lean * sq, y + sq), Vector2(x + lx - lean * sq, y + sq)]), cc)


## Results-screen button (see _result_button): a raised shader plate behind display
## type. Focus floods the plate, runs its sheen and pops the button on a spring;
## processing stops once it settles.
class ResultButton extends Button:
	var primary := false
	var plate: MenuUI.Plate
	var _sel := 0.0
	var _sc := 1.0
	var _sv := 0.0

	func _ready() -> void:
		var empty := StyleBoxEmpty.new()
		for s in ["normal", "hover", "focus", "pressed", "disabled"]:
			add_theme_stylebox_override(s, empty)
		add_theme_font_override("font", MenuUI.style_font("display", 38))
		add_theme_font_size_override("font_size", 38)
		var ink: Color = MenuUI.DEEP if primary else MenuUI.PAPER
		for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(c, ink)
		add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.25) if primary else Color(MenuUI.DEEP, 0.9))
		add_theme_constant_override("outline_size", 0 if primary else 6)
		plate = MenuUI.Plate.new()
		plate.margin = 40.0
		add_child(plate)
		plate.param("radius", 20.0).param("accent", MenuUI.GOLD)
		if primary:
			plate.param("top_col", MenuUI.GOLD.lerp(Color.WHITE, 0.12)).param("bot_col", MenuUI.GOLD_DEEP).param("flood", 0.25).param("pattern", 0.6)
		else:
			plate.param("flood", 0.35)
		_fit()
		resized.connect(_fit)
		focus_entered.connect(func() -> void:
			Game.play_sfx("menu_move", -6.0)
			_sv += 1.6
			var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(plate, "sheen", 1.0, 0.55).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_callback(func() -> void: plate.sheen = -1.0)
			set_process(true))
		focus_exited.connect(func() -> void: set_process(true))
		# the mouse moves the keyboard focus too, so only one button is ever highlighted
		mouse_entered.connect(grab_focus)
		button_down.connect(func() -> void:
			_sv -= 1.8
			set_process(true))
		set_process(false)

	func _fit() -> void:
		pivot_offset = size * 0.5
		if plate:
			plate.size = size

	func _process(dt: float) -> void:
		var st := 1.0 if has_focus() else 0.0
		_sel = move_toward(lerpf(_sel, st, 1.0 - exp(-16.0 * dt)), st, dt * 0.5)
		plate.sel = _sel
		var tgt := 1.06 if has_focus() else 1.0
		var dt2 := minf(dt, 1.0 / 30.0)
		_sv += ((tgt - _sc) * 420.0 - _sv * 24.0) * dt2
		_sc += _sv * dt2
		scale = Vector2.ONE * _sc
		if absf(_sel - st) < 0.001 and absf(_sc - tgt) < 0.0005 and absf(_sv) < 0.002:
			_sel = st
			_sc = tgt
			_sv = 0.0
			plate.sel = _sel
			scale = Vector2.ONE * _sc
			set_process(false)
