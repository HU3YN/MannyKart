extends Node3D
## The menus: title -> main menu -> speed class -> racer -> kart -> track -> race,
## plus Options, Grand Prix standings and the trophy podium.
## Arrows / d-pad / stick move (held arrows repeat), Enter / Space / A select,
## Esc / Backspace / B / right-click go back, and the mouse can point and click.

const W := 1920.0
const H := 1080.0
const DIRS := ["ui_up", "ui_down", "ui_left", "ui_right"]
const MAIN_ITEMS := [
	["Grand Prix", "Four races, one trophy. Points decide the champ.", "trophy", Color(0.93, 0.33, 0.22)],
	["Single Race", "Pick any track and take on seven rivals.", "flag", Color(0.13, 0.42, 0.98)],
	["Time Trial", "Just you and the clock. Beat your best lap.", "watch", Color(0.07, 0.62, 0.58)],
	["Options", "Laps, graphics, sound and screen.", "gear", Color(0.5, 0.32, 0.9)],
	["Quit", "Leave the game.", "exit", Color(0.3, 0.34, 0.52)],
]
const CLASS_INFO := [
	["Relaxed pace and friendly rivals.", Color(0.16, 0.66, 0.38), "Rivals: easy"],
	["The classic arcade speed.", Color(0.95, 0.5, 0.12), "Rivals: tough"],
	["Top speed. Hold on tight!", Color(0.88, 0.2, 0.3), "Rivals: fierce"],
]
const OPT_ROWS := ["Laps", "Graphics", "Music", "Sound FX", "Fullscreen", "Back"]
const LOGO_COLS := [Color(1.0, 0.82, 0.2), Color(1.0, 0.55, 0.18), Color(1.0, 0.36, 0.5), Color(0.35, 0.85, 1.0), Color(0.55, 1.0, 0.4)]

static var _main_sel := 0
static var _booted := false

var stage: MenuStage
var layer: CanvasLayer
var frame: Control
var shade: MenuUI.Painter
var cur: Control
var help: MenuUI.HelpBar
var confetti: MenuUI.Confetti
var screen := ""
var items: Array = []
var cols := 1
var sel := 0
var on_accept: Callable
var on_back: Callable
var on_move: Callable
var on_side: Callable
var held := ""
var held_t := 0.0
var t := 0.0
var _lock := 0.0
var _screen_t := 0.0
var _anim: Dictionary = {}
var _shade_tgt := Vector3(0.0, 0.0, 0.0)   # x: left gradient, y: full dim, z: title gradients
var _shade := Vector3.ZERO
var cursor: MenuUI.Cursor
var _booting := false


func _ready() -> void:
	stage = MenuStage.new()
	add_child(stage)
	stage.build()
	stage.show_racer(Game.player_cdata(), false)
	_build_ui()
	var start := Game.menu_screen if Game.menu_screen != "" else "title"
	Game.menu_screen = ""
	if start in ["standings", "podium"] and Game.cup_points.size() != Game.CHARACTERS.size():
		start = "main"
	if not _booted and not Game.title_shot and not Game.autotest and DisplayServer.get_name() != "headless":
		_booted = true
		await _boot(start)
	else:
		_booted = true
		Game.play_music("music_title", -6.0)
		_goto(start, 1, true)
		MenuUI.ensure_portraits(self)
	if Game.menu_shots_dir != "":
		_run_menu_shots()
	elif Game.title_shot and Game.shots_dir != "":
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(Game.shots_dir.path_join("title.png"))
		get_tree().quit()


## First launch: the droplet logo and a loading bar while every racer's kart and
## portrait is built (so the racer screen never hitches), then an iris onto the title.
func _boot(start: String) -> void:
	_booting = true
	var bl := CanvasLayer.new()
	bl.layer = 110
	add_child(bl)
	var boot := MenuUI.Boot.new()
	bl.add_child(boot)
	var t0 := Time.get_ticks_msec()
	await get_tree().process_frame
	var n := Game.CHARACTERS.size()
	for i in n:
		boot.progress = 0.08 + 0.6 * float(i) / n
		stage.prebuild(Game.CHARACTERS[i])
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if not is_inside_tree():
			return
	boot.status = "Painting the racers"
	boot.progress = 0.72
	await MenuUI.ensure_portraits(self)
	if not is_inside_tree():
		return
	boot.status = "Ready"
	boot.progress = 1.0
	# hold on the logo long enough to read it (or less if the player presses a key)
	if Game.menu_shots_dir != "":
		boot.t = 2.2
		await get_tree().process_frame
		await _shot("00_boot")
	while (Time.get_ticks_msec() - t0) < 2700:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		if boot.t > 1.4 and (Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_cancel")):
			break
	Game.play_music("music_title", -6.0, 0.0)
	Game.play_sfx("whoosh", -6.0, 0.85)
	_goto(start, 1, true)
	var tw := create_tween()
	tw.tween_property(boot, "iris", 1.0, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tw.finished
	bl.queue_free()
	_booting = false


func _build_ui() -> void:
	layer = CanvasLayer.new()
	add_child(layer)
	shade = MenuUI.Painter.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.fn = _draw_shade
	layer.add_child(shade)
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size = Vector2(W, H)
	layer.add_child(frame)
	help = MenuUI.HelpBar.new()
	help.position = Vector2(W - 1250, H - 76)
	help.size = Vector2(1200, 60)
	help.back_pressed.connect(_back)
	frame.add_child(help)
	confetti = MenuUI.Confetti.new()
	confetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(confetti)


func _draw_shade(ci: CanvasItem, r: Rect2, _tt: float) -> void:
	var w := r.size.x
	var h := r.size.y
	var ink := Color(0.03, 0.04, 0.16)
	if _shade.x > 0.01:
		var a := 0.62 * _shade.x
		ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.58, 0), Vector2(w * 0.58, h), Vector2(0, h)]),
			PackedColorArray([Color(ink, a), Color(ink, 0.0), Color(ink, 0.0), Color(ink, a)]))
	if _shade.y > 0.01:
		var top := Color(0.06, 0.12, 0.42, 0.3 * _shade.y)
		var bot := Color(0.03, 0.05, 0.2, 0.62 * _shade.y)
		ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([top, top, bot, bot]))
	if _shade.z > 0.01:
		var a := 0.5 * _shade.z
		ci.draw_polygon(PackedVector2Array([Vector2(0, h * 0.7), Vector2(w, h * 0.7), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color(ink, 0.0), Color(ink, 0.0), Color(ink, a), Color(ink, a)]))


# ------------------------------------------------------------------ screen plumbing

func _goto(name: String, dir := 1, instant := false) -> void:
	var old := cur
	if old:
		old.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_disable_mouse(old)
		var tw := old.create_tween().set_parallel(true)
		tw.tween_property(old, "position:x", -dir * 320.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(old, "modulate:a", 0.0, 0.2)
		tw.chain().tween_callback(old.queue_free)
	cur = Control.new()
	cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cur.size = Vector2(W, H)
	frame.add_child(cur)
	frame.move_child(cur, 0)
	items = []
	cols = 1
	sel = 0
	on_accept = Callable()
	on_back = Callable()
	on_move = Callable()
	on_side = Callable()
	_anim = {}
	held = ""
	screen = name
	_screen_t = 0.0
	confetti.parts.clear()
	cursor = null
	call("_screen_" + name)
	for i in items.size():
		(items[i] as MenuUI.Card).intro(0.05 + i * 0.035)
	if not items.is_empty():
		cursor = MenuUI.Cursor.new()
		cursor.arrow = cols == 1
		cur.add_child(cursor)
	if not instant:
		Game.play_sfx("whoosh", -15.0, 1.25 if dir > 0 else 1.0)
	if not instant:
		cur.position.x = dir * 320.0
		cur.modulate.a = 0.0
		cur.pivot_offset = Vector2(W, H) * 0.5
		cur.scale = Vector2(0.96, 0.96)
		var tw := cur.create_tween().set_parallel(true)
		tw.tween_property(cur, "position:x", 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(cur, "modulate:a", 1.0, 0.25)
		tw.tween_property(cur, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_lock = 0.12
	if not items.is_empty():
		_select(clampi(sel, 0, items.size() - 1))


func _disable_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_disable_mouse(c)


func _add_card(pos: Vector2, sz: Vector2, base: Color, content := Callable(), interactive := true) -> MenuUI.Card:
	var c := MenuUI.Card.new()
	c.position = pos
	c.size = sz
	c.base = base
	c.content = content
	c.interactive = interactive
	cur.add_child(c)
	if interactive:
		items.append(c)
		c.hovered.connect(func() -> void:
			var i := items.find(c)
			if i >= 0 and i != sel and not Game.is_transitioning():
				_select(i)
				Game.play_sfx("menu_move", -8.0))
		c.clicked.connect(func(p: Vector2) -> void:
			var i := items.find(c)
			if i >= 0 and not Game.is_transitioning() and _lock <= 0.0:
				_select(i)
				_accept(p))
	return c


func _header(title: String, sub := "") -> void:
	var p := MenuUI.Painter.new()
	p.position = Vector2(60, 46)
	p.size = Vector2(860, 150)
	p.fn = func(ci: CanvasItem, r: Rect2, tt: float) -> void:
		var sl := 30.0
		var pts := PackedVector2Array([Vector2(sl, 0), Vector2(r.size.x * 0.78 + sl, 0), Vector2(r.size.x * 0.78, 104), Vector2(0, 104)])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(0, 8))
		ci.draw_colored_polygon(sh, Color(0, 0, 0, 0.3))
		ci.draw_polygon(pts, PackedColorArray([MenuUI.HOT, MenuUI.GOLD, MenuUI.GOLD.darkened(0.1), MenuUI.HOT.darkened(0.1)]))
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, Color.WHITE, 5.0, true)
		# moving shine
		var x := fmod(tt * 260.0, r.size.x * 1.6) - 200.0
		var shine := PackedVector2Array([Vector2(x + sl, 0), Vector2(x + 60 + sl, 0), Vector2(x + 60, 104), Vector2(x, 104)])
		var clipped := Geometry2D.intersect_polygons(shine, pts)
		for poly in clipped:
			ci.draw_colored_polygon(poly, Color(1, 1, 1, 0.22))
	cur.add_child(p)
	MenuUI.add_label(p, title, 70, Vector2(40, -4), Vector2(800, 110), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 14)
	var sl: Label = null
	if sub != "":
		sl = MenuUI.add_label(p, sub, 30, Vector2(36, 106), Vector2(900, 44), Color(0.85, 0.95, 1.0), HORIZONTAL_ALIGNMENT_LEFT, 7, true)
	# the banner swings in from the left and settles with a little overshoot
	p.position.x = -760.0
	p.rotation = deg_to_rad(-4.0)
	var tw := p.create_tween().set_parallel(true)
	tw.tween_property(p, "position:x", 60.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.04)
	tw.tween_property(p, "rotation", 0.0, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT).set_delay(0.04)
	if sl:
		sl.modulate.a = 0.0
		tw.tween_property(sl, "modulate:a", 1.0, 0.3).set_delay(0.35)


func _help(entries: Array) -> void:
	help.set_entries(entries)


func _select(i: int) -> void:
	sel = i
	for k in items.size():
		(items[k] as MenuUI.Card).set_selected(k == i)
	if cursor and i < items.size():
		var c: MenuUI.Card = items[i]
		var r := Rect2(c.position, c.size)
		r = r.grow_individual(c.size.x * (c.lift - 1.0) * 0.5, c.size.y * (c.lift - 1.0) * 0.5, c.size.x * (c.lift - 1.0) * 0.5, c.size.y * (c.lift - 1.0) * 0.5)
		cursor.go(r.grow(9.0), c.radius + 9.0)
	if on_move.is_valid():
		on_move.call(i)


func _move(d: String) -> void:
	if items.is_empty():
		return
	if cols == 1 and d in ["ui_left", "ui_right"]:
		if on_side.is_valid():
			on_side.call(-1 if d == "ui_left" else 1)
		return
	var n := items.size()
	var r := sel / cols
	var c := sel % cols
	var rows := ceili(float(n) / cols)
	var row_len := mini(cols, n - r * cols)
	match d:
		"ui_left": c = wrapi(c - 1, 0, row_len)
		"ui_right": c = wrapi(c + 1, 0, row_len)
		"ui_up": r = wrapi(r - 1, 0, rows)
		"ui_down": r = wrapi(r + 1, 0, rows)
	var ni := mini(r * cols + c, n - 1)
	if ni != sel:
		_select(ni)
		Game.play_sfx("menu_move", -6.0)


func _accept(pos := Vector2(-1, -1)) -> void:
	if on_accept.is_valid():
		if screen != "title":
			Game.play_sfx("menu_select", -2.0)
		on_accept.call(sel, pos)


func _back() -> void:
	if Game.is_transitioning() or _lock > 0.0:
		return
	if on_back.is_valid():
		Game.play_sfx("menu_back", -4.0)
		on_back.call()


func _input(e: InputEvent) -> void:
	# right-click anywhere goes back (cards would otherwise swallow the click)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT and not Game.is_transitioning() and not _booting:
		_back()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if Game.is_transitioning() or _booting:
		return
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT and screen == "title" and _lock <= 0.0:
			_accept()
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_BACKSPACE:
		_back()


func _poll_input(dt: float) -> void:
	if Game.is_transitioning() or _booting:
		held = ""
		return
	if _lock > 0.0:
		_lock -= dt
		return
	for d in DIRS:
		if Input.is_action_just_pressed(d):
			held = d
			held_t = 0.38
			_move(d)
			return
	if held != "":
		if Input.is_action_pressed(held):
			held_t -= dt
			if held_t <= 0.0:
				held_t = 0.085
				_move(held)
		else:
			held = ""
	if Input.is_action_just_pressed("ui_accept"):
		_accept()
	elif Input.is_action_just_pressed("ui_cancel"):
		_back()


func _process(dt: float) -> void:
	t += dt
	_screen_t += dt
	_poll_input(dt)
	var vs := get_viewport().get_visible_rect().size
	frame.position = ((vs - Vector2(W, H)) * 0.5).round()
	_shade = _shade.lerp(_shade_tgt, 1.0 - exp(-6.0 * dt))
	match screen:
		"title":
			_anim_title(dt)
		"standings":
			_anim_standings(dt)
		"podium":
			_anim_podium(dt)


# ------------------------------------------------------------------ title

func _screen_title() -> void:
	stage.set_view("title")
	stage.show_racer(Game.player_cdata())
	_shade_tgt = Vector3(0, 0, 1)
	_help([["Enter", "Start"]])
	var text := "STARLIGHT CIRCUIT"
	var fs := 190
	var fit := MenuUI.TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + text.length() * 6.0
	if fit > W * 0.9:
		fs = int(fs * W * 0.9 / fit)
	var widths: Array = []
	var total := 0.0
	for ch in text:
		var w := MenuUI.TITLE_FONT.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if ch == " ":
			w = fs * 0.32
		widths.append(w)
		total += w + 6.0
	var x := (W - total) * 0.5
	var letters: Array = []
	var k := 0
	for i in text.length():
		var ch := text[i]
		if ch != " ":
			var ls := HUD.ls(fs, LOGO_COLS[k % LOGO_COLS.size()], 30)
			ls.shadow_size = 1
			ls.shadow_color = MenuUI.INK
			ls.shadow_offset = Vector2(0, 14)
			var l := Label.new()
			l.text = ch
			l.label_settings = ls
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cur.add_child(l)
			var base := Vector2(x, 60)
			l.position = base + Vector2(0, -500)
			l.pivot_offset = Vector2(widths[i] * 0.5, fs * 0.6)
			letters.append({"l": l, "base": base, "delay": 0.1 + k * 0.06, "i": k})
			k += 1
		x += widths[i] + 6.0
	_anim["letters"] = letters
	var rib := MenuUI.Card.new()
	rib.interactive = false
	rib.base = MenuUI.HOT
	rib.radius = 22
	rib.position = Vector2(W * 0.5 - 300, 318)
	rib.size = Vector2(600, 70)
	rib.rotation = deg_to_rad(-2.0)
	cur.add_child(rib)
	MenuUI.add_label(rib, "ARCADE KART RACING", 44, Vector2.ZERO, rib.size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 10)
	rib.intro(0.9)
	_anim["ribbon"] = rib
	var prompt := MenuUI.Card.new()
	prompt.interactive = false
	prompt.base = MenuUI.BLUE
	prompt.radius = 40
	prompt.position = Vector2(W * 0.5 - 290, 890)
	prompt.size = Vector2(580, 100)
	cur.add_child(prompt)
	MenuUI.add_label(prompt, "PRESS ENTER", 58, Vector2(0, -2), prompt.size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 12)
	prompt.intro(1.2)
	_anim["prompt"] = prompt
	MenuUI.add_label(cur, "v1.1", 26, Vector2(40, H - 62), Vector2(200, 40), Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_LEFT, 6, true)
	on_accept = func(_i: int, _p: Vector2) -> void:
		Game.play_sfx("ui_start", -3.0)
		_goto("main")


func _anim_title(_dt: float) -> void:
	for d in _anim.get("letters", []):
		var l: Label = d["l"]
		var lt: float = _screen_t - d["delay"]
		var base: Vector2 = d["base"]
		if lt < 0.0:
			l.position = base + Vector2(0, -500)
			continue
		# drop in with a bounce, then a gentle wave
		var drop := 1.0 - clampf(lt / 0.55, 0.0, 1.0)
		if lt >= 0.5 and not d.get("landed", false):
			d["landed"] = true
			Game.play_sfx("pop", -15.0, 0.85 + float(d["i"]) * 0.05)
		var bounce := absf(sin(lt * 9.0)) * exp(-lt * 5.0) * 60.0
		var wave := sin(t * 2.6 - float(d["i"]) * 0.55) * 9.0
		l.position = base + Vector2(0, -500.0 * drop * drop - bounce + wave)
		l.rotation = sin(t * 1.8 - float(d["i"]) * 0.7) * 0.04
	var prompt: MenuUI.Card = _anim.get("prompt")
	if prompt and prompt.intro_delay <= 0.0:
		prompt.lift = 1.0
		var p := 0.5 + 0.5 * sin(t * 4.0)
		prompt.sel_t = p
		prompt.modulate.a = 0.7 + 0.3 * p
		prompt.scale = Vector2.ONE * (1.0 + 0.04 * p)


# ------------------------------------------------------------------ main menu

func _screen_main() -> void:
	stage.set_view("side")
	stage.show_racer(Game.player_cdata())
	_shade_tgt = Vector3(1, 0, 0)
	_header("MAIN MENU", "Choose how you want to play")
	_help([["arrows", "Move"], ["Enter", "Select"], ["Esc", "Back"]])
	for i in MAIN_ITEMS.size():
		var it: Array = MAIN_ITEMS[i]
		var kind: String = it[2]
		var c := _add_card(Vector2(90, 236 + i * 150), Vector2(780, 130), it[3], func(ci: CanvasItem, _r: Rect2) -> void:
			ci.draw_circle(Vector2(76, 65), 52, MenuUI.INK)
			ci.draw_circle(Vector2(76, 65), 47, Color(1, 1, 1, 0.95))
			MenuUI.icon(ci, kind, Vector2(76, 65), 33, MenuUI.GOLD if kind != "exit" else Color(0.85, 0.88, 0.95), t))
		MenuUI.add_label(c, it[0], 54, Vector2(150, 4), Vector2(600, 74), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 10)
		MenuUI.add_label(c, it[1], 27, Vector2(152, 70), Vector2(620, 44), Color(0.92, 0.96, 1.0), HORIZONTAL_ALIGNMENT_LEFT, 6, true)
	sel = clampi(_main_sel, 0, MAIN_ITEMS.size() - 1)
	on_back = func() -> void: _goto("title", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		_main_sel = i
		match i:
			0:
				Game.mode = "gp"
				_goto("class")
			1:
				Game.mode = "single"
				_goto("class")
			2:
				Game.mode = "time_trial"
				_goto("class")
			3:
				_goto("options")
			4:
				Game.save_settings()
				get_tree().quit()


# ------------------------------------------------------------------ options

func _opt_value(row: String) -> String:
	match row:
		"Laps": return str(Game.laps)
		"Graphics": return Game.GRAPHICS_NAMES[Game.graphics]
		"Music": return "%d%%" % roundi(Game.music_volume * 100)
		"Sound FX": return "%d%%" % roundi(Game.sfx_volume * 100)
		"Fullscreen": return "On" if Game.fullscreen else "Off"
	return ""


func _opt_change(row: String, d: int) -> void:
	match row:
		"Laps": Game.laps = clampi(Game.laps + d, 1, 9)
		"Graphics": Game.graphics = wrapi(Game.graphics + d, 0, 3)
		"Music": Game.set_volumes(Game.music_volume + d * 0.1, Game.sfx_volume)
		"Sound FX": Game.set_volumes(Game.music_volume, Game.sfx_volume + d * 0.1)
		"Fullscreen":
			Game.fullscreen = not Game.fullscreen
			Game.apply_window()
		_: return
	Game.play_sfx("ui_toggle", -3.0, 1.0 + 0.04 * d)
	Game.save_settings()
	for l in _anim.get("values", []):
		l[0].text = _opt_value(l[1])


func _screen_options() -> void:
	stage.set_view("side")
	_shade_tgt = Vector3(1, 0, 0)
	_header("OPTIONS", "Left / Right changes a setting")
	_help([["arrows", "Change"], ["Enter", "Select"], ["Esc", "Back"]])
	var values: Array = []
	for i in OPT_ROWS.size():
		var row: String = OPT_ROWS[i]
		var is_back := row == "Back"
		var c := _add_card(Vector2(90, 236 + i * 122), Vector2(860 if not is_back else 400, 104), MenuUI.NAVY.lightened(0.12) if not is_back else Color(0.3, 0.34, 0.52),
			func(ci: CanvasItem, r: Rect2) -> void:
				if is_back:
					return
				var card := ci as MenuUI.Card
				var a := 0.35 + 0.65 * card.sel_t
				for s: float in [-1.0, 1.0]:
					var cx := 505.0 if s < 0 else r.size.x - 40.0
					var nudge := sin(t * 8.0) * 4.0 * card.sel_t
					var p := Vector2(cx + s * nudge, r.size.y * 0.5)
					ci.draw_colored_polygon(PackedVector2Array([p + Vector2(s * 16, 0), p + Vector2(-s * 10, -16), p + Vector2(-s * 10, 16)]), Color(1, 0.85, 0.3, a))
				if row in ["Music", "Sound FX"]:
					var v := Game.music_volume if row == "Music" else Game.sfx_volume
					for k in 10:
						var on := k < roundi(v * 10.0)
						ci.draw_style_box(MenuUI.sbox(MenuUI.GOLD if on else Color(0, 0, 0, 0.35), 4), Rect2(560 + k * 22, 68, 16, 20))
				)
		MenuUI.add_label(c, row, 48, Vector2(36, 0), Vector2(440, 104), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 10)
		if not is_back:
			var v := MenuUI.add_label(c, _opt_value(row), 46, Vector2(530, -14 if row in ["Music", "Sound FX"] else 0), Vector2(270, 104), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 10)
			values.append([v, row])
	_anim["values"] = values
	on_side = func(d: int) -> void: _opt_change(OPT_ROWS[sel], d)
	on_back = func() -> void:
		Game.save_settings()
		_goto("main", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		if OPT_ROWS[i] == "Back":
			on_back.call()
		else:
			_opt_change(OPT_ROWS[i], 1)


# ------------------------------------------------------------------ speed class

func _screen_class() -> void:
	stage.set_view("sky")
	_shade_tgt = Vector3(0, 1, 0)
	_header("CHOOSE SPEED", Game.MODE_NAMES[Game.mode])
	_help([["arrows", "Move"], ["Enter", "Select"], ["Esc", "Back"]])
	cols = 3
	for i in Game.SPEED_CLASSES.size():
		var info: Array = CLASS_INFO[i]
		var spd: float = remap(Game.SPEED_CLASSES[i]["top"], 18.0, 33.0, 0.3, 1.0)
		var c := _add_card(Vector2(150 + i * 560, 250), Vector2(500, 620), info[1], func(ci: CanvasItem, r: Rect2) -> void:
			ci.draw_circle(Vector2(r.size.x * 0.5, 140), 92, Color(0, 0, 0, 0.18))
			MenuUI.icon(ci, "chev%d" % (i + 1), Vector2(r.size.x * 0.5, 140), 76.0 - i * 8.0, Color.WHITE)
			MenuUI.text(ci, Vector2(40, 470), "TOP SPEED", 28, Color.WHITE)
			for k in 10:
				var on := k < roundi(spd * 10.0)
				ci.draw_style_box(MenuUI.sbox(MenuUI.GOLD if on else Color(0, 0, 0, 0.3), 5), Rect2(40 + k * 42, 490, 34, 34)))
		MenuUI.add_label(c, Game.SPEED_CLASSES[i]["name"].to_upper(), 104, Vector2(0, 236), Vector2(500, 120), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 16)
		var d := MenuUI.add_label(c, info[0], 32, Vector2(30, 350), Vector2(440, 60), Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 6, true)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		MenuUI.add_label(c, info[2], 28, Vector2(40, 540), Vector2(420, 50), Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_LEFT, 6, true)
	sel = Game.speed_class
	on_back = func() -> void: _goto("main", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		Game.speed_class = i
		Game.save_settings()
		_goto("racer")


# ------------------------------------------------------------------ racer select

func _screen_racer() -> void:
	stage.set_view("side")
	_shade_tgt = Vector3(1, 0, 0)
	_header("CHOOSE YOUR RACER", Game.MODE_NAMES[Game.mode] + "  ·  " + Game.SPEED_CLASSES[Game.speed_class]["name"])
	_help([["arrows", "Move"], ["Enter", "Select"], ["Esc", "Back"]])
	cols = 4
	for i in Game.CHARACTERS.size():
		var ch: Dictionary = Game.CHARACTERS[i]
		var body: Color = ch["body"]
		var c := _add_card(Vector2(90 + (i % 4) * 214, 222 + (i / 4) * 254), Vector2(196, 236), body.darkened(0.42), func(ci: CanvasItem, r: Rect2) -> void:
			var card := ci as MenuUI.Card
			ci.draw_circle(Vector2(r.size.x * 0.5, 98), 76, Color(body.lightened(0.35), 0.35 + 0.25 * card.sel_t))
			var tex: Texture2D = MenuUI.portraits.get(i)
			if tex:
				ci.draw_texture_rect(tex, Rect2(4, -6, r.size.x - 8, r.size.x - 8), false)
			else:
				ci.draw_circle(Vector2(r.size.x * 0.5, 98), 58, body)
				MenuUI.text(ci, Vector2(0, 124), ch["name"].substr(0, 1), 80, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, false)
			var band := MenuUI.sbox(Color(0.02, 0.03, 0.12, 0.6), 0)
			band.corner_radius_bottom_left = 22
			band.corner_radius_bottom_right = 22
			ci.draw_style_box(band, Rect2(4, r.size.y - 60, r.size.x - 8, 56)))
		MenuUI.add_label(c, ch["name"], 40, Vector2(0, 176), Vector2(196, 56), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 8)
	var info := _add_card(Vector2(90, 748), Vector2(838, 240), MenuUI.NAVY, Callable(), false)
	var name_l := MenuUI.add_label(info, "", 72, Vector2(30, 14), Vector2(300, 100), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 12)
	var badge := MenuUI.Painter.new()
	badge.position = Vector2(34, 128)
	badge.size = Vector2(230, 56)
	info.add_child(badge)
	var bars := MenuUI.Bars.new()
	bars.position = Vector2(330, 22)
	bars.size = Vector2(480, 196)
	info.add_child(bars)
	_anim["info"] = [name_l, badge, bars]
	sel = Game.player_character
	on_move = func(i: int) -> void:
		var cd: Dictionary = Game.CHARACTERS[i]
		stage.show_racer(cd)
		name_l.text = cd["name"]
		var wname: String = cd["weight"]
		badge.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
			var wc := {"light": Color(0.3, 0.85, 1.0), "medium": Color(1.0, 0.75, 0.2), "heavy": Color(1.0, 0.4, 0.35)}[wname] as Color
			ci.draw_style_box(MenuUI.sbox(wc, 28), r)
			MenuUI.text(ci, Vector2(0, 40), wname.to_upper() + " WEIGHT", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6)
		bars.set_values(Game.stat_bars(cd))
	on_back = func() -> void: _goto("class", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		if i != Game.player_character:
			Game.kart_chassis = ""
			Game.kart_paint = -1
		Game.player_character = i
		Game.save_settings()
		Game.play_sfx("rev", -5.0)
		_goto("kart")


# ------------------------------------------------------------------ kart select

func _chassis_index() -> int:
	var ch := Game.kart_chassis if Game.kart_chassis != "" else str(Game.CHARACTERS[Game.player_character]["weight"])
	for i in Game.CHASSIS.size():
		if Game.CHASSIS[i]["id"] == ch:
			return i
	return 1


func _kart_changed(bars: MenuUI.Bars) -> void:
	var cd := Game.player_cdata()
	stage.show_racer(cd)
	bars.set_values(Game.stat_bars(cd))


func _screen_kart() -> void:
	stage.set_view("side")
	stage.show_racer(Game.player_cdata())
	_shade_tgt = Vector3(1, 0, 0)
	var own: Dictionary = Game.CHARACTERS[Game.player_character]
	_header("BUILD YOUR KART", own["name"] + "'s ride  ·  pick a body and a paint job")
	_help([["arrows", "Change"], ["Enter", "Next"], ["Esc", "Back"]])
	var bars := MenuUI.Bars.new()
	# body row
	var body_card := _add_card(Vector2(90, 222), Vector2(838, 236), MenuUI.NAVY.lightened(0.1), func(ci: CanvasItem, r: Rect2) -> void:
		var card := ci as MenuUI.Card
		var cur_i := _chassis_index()
		var paint: Color = Game.player_cdata()["kart"]
		for k in 3:
			var rr := Rect2(30 + k * 266, 64, 246, 152)
			var on := k == cur_i
			var box := MenuUI.sbox(Color(1, 1, 1, 0.16 if on else 0.06), 18)
			if on:
				box.border_color = MenuUI.GOLD.lerp(Color.WHITE, 0.5 - 0.5 * card.sel_t)
				box.set_border_width_all(5)
			ci.draw_style_box(box, rr)
			var bob := sin(t * 5.0) * 4.0 if on else 0.0
			MenuUI.chassis_icon(ci, Game.CHASSIS[k]["id"], rr.position + Vector2(123, 62 + bob), 62.0 if on else 54.0, paint if on else paint.darkened(0.3))
			MenuUI.text(ci, rr.position + Vector2(0, 140), Game.CHASSIS[k]["name"], 32, Color.WHITE if on else Color(1, 1, 1, 0.65), HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 6, false)
			if Game.CHASSIS[k]["id"] == own["weight"]:
				var br := Rect2(rr.position + Vector2(rr.size.x - 78, 8), Vector2(70, 30))
				ci.draw_style_box(MenuUI.sbox(MenuUI.GOLD, 15), br)
				ci.draw_string(MenuUI.BODY_FONT, br.position + Vector2(0, 22), "STOCK", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 18, MenuUI.INK)
		var dir_a := 0.4 + 0.6 * card.sel_t
		MenuUI.text(ci, Vector2(r.size.x - 330, 46), "< >  to change", 26, Color(1, 1, 1, dir_a * 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 300, 5))
	MenuUI.add_label(body_card, "BODY", 44, Vector2(32, 6), Vector2(300, 60), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 10)
	# paint row
	var paint_card := _add_card(Vector2(90, 478), Vector2(838, 176), MenuUI.NAVY.lightened(0.1), func(ci: CanvasItem, _r: Rect2) -> void:
		var card := ci as MenuUI.Card
		var cur_p := Game.kart_paint + 1
		for k in Game.PAINTS.size() + 1:
			var col: Color = own["kart"] if k == 0 else Game.PAINTS[k - 1]
			var p := Vector2(60 + k * 72, 112)
			var on := k == cur_p
			var rad := 30.0 if on else 24.0
			if on:
				rad += sin(t * 6.0) * 2.0 * card.sel_t
				ci.draw_circle(p, rad + 9, MenuUI.GOLD)
			ci.draw_circle(p, rad + 4, MenuUI.INK)
			ci.draw_circle(p, rad, col)
			ci.draw_circle(p + Vector2(-rad * 0.3, -rad * 0.35), rad * 0.3, Color(1, 1, 1, 0.45))
			if k == 0:
				ci.draw_colored_polygon(MenuUI._xf(KartModel.poly_star(5, 0.55, 0.24), p, rad), Color(1, 1, 1, 0.9) if col.get_luminance() < 0.7 else MenuUI.INK))
	MenuUI.add_label(paint_card, "PAINT", 44, Vector2(32, 4), Vector2(300, 60), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 10)
	var paint_name := MenuUI.add_label(paint_card, "", 28, Vector2(430, 10), Vector2(380, 50), Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_RIGHT, 6, true)
	# ready row
	var go := _add_card(Vector2(90, 674), Vector2(838, 96), Color(0.16, 0.7, 0.32))
	MenuUI.add_label(go, "READY!" if Game.mode != "gp" else "START THE CUP!", 56, Vector2.ZERO, go.size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 12)
	var stats := _add_card(Vector2(90, 790), Vector2(838, 200), MenuUI.NAVY, Callable(), false)
	bars.position = Vector2(30, 16)
	bars.size = Vector2(780, 168)
	stats.add_child(bars)
	var refresh := func() -> void:
		paint_name.text = (own["name"] + "'s colour") if Game.kart_paint < 0 else Game.PAINT_NAMES[Game.kart_paint]
		_kart_changed(bars)
	refresh.call()
	on_side = func(d: int) -> void:
		if sel == 0:
			Game.kart_chassis = Game.CHASSIS[wrapi(_chassis_index() + d, 0, 3)]["id"]
		elif sel == 1:
			Game.kart_paint = wrapi(Game.kart_paint + 1 + d, 0, Game.PAINTS.size() + 1) - 1
		else:
			return
		Game.play_sfx("ui_toggle", -3.0, 1.0 + 0.04 * d)
		Game.play_sfx("pop", -12.0, 1.3)
		refresh.call()
	on_back = func() -> void:
		Game.save_settings()
		_goto("racer", -1)
	on_accept = func(i: int, p: Vector2) -> void:
		if i == 0 and p.x >= 0.0:
			var k := clampi(int((p.x - 30.0) / 266.0), 0, 2)
			Game.kart_chassis = Game.CHASSIS[k]["id"]
			refresh.call()
		elif i == 1 and p.x >= 0.0:
			Game.kart_paint = clampi(int(round((p.x - 60.0) / 72.0)), 0, Game.PAINTS.size()) - 1
			refresh.call()
		elif i < 2:
			_select(i + 1)
		else:
			Game.save_settings()
			Game.play_sfx("rev", -4.0, 1.1)
			if Game.mode == "gp":
				Game.start_cup()
				Game.start_race()
			else:
				_goto("track")


# ------------------------------------------------------------------ track select

func _screen_track() -> void:
	stage.set_view("sky")
	_shade_tgt = Vector3(0, 1, 0)
	_header("CHOOSE A TRACK", Game.MODE_NAMES[Game.mode] + "  ·  " + Game.SPEED_CLASSES[Game.speed_class]["name"] + "  ·  %d laps" % Game.laps)
	_help([["arrows", "Move"], ["Enter", "Race!"], ["Esc", "Back"]])
	cols = 2
	for i in Game.TRACK_NAMES.size():
		var c := _add_card(Vector2(150 + (i % 2) * 830, 222 + (i / 2) * 384), Vector2(790, 356), MenuUI.NAVY.lightened(0.1))
		var clip := MenuUI.Clip.new()
		clip.position = Vector2(12, 12)
		clip.size = Vector2(766, 238)
		c.add_child(clip)
		var art := MenuUI.Painter.new()
		art.size = clip.size
		art.fn = func(ci: CanvasItem, r: Rect2, tt: float) -> void:
			MenuUI.draw_track_art(ci, r, i, tt)
			var mr := Rect2(r.size.x - 214, 16, 198, 198)
			ci.draw_style_box(MenuUI.sbox(Color(0.02, 0.03, 0.12, 0.5), 22), mr)
			MenuUI.draw_minimap(ci, mr.grow(-22), i, Color.WHITE, 5.0)
		clip.add_child(art)
		var num := MenuUI.Painter.new()
		num.position = Vector2(26, 24)
		num.size = Vector2(64, 64)
		num.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
			ci.draw_circle(r.size * 0.5, 31, MenuUI.INK)
			ci.draw_circle(r.size * 0.5, 27, MenuUI.GOLD)
			MenuUI.text(ci, Vector2(0, 46), str(i + 1), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 6, false)
		c.add_child(num)
		MenuUI.add_label(c, Game.TRACK_NAMES[i], 50, Vector2(28, 252), Vector2(470, 96), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 10)
		var best := Game.get_best_time(i)
		var bt := "Best  " + (Game.format_time(best) if best > 0.0 else "--:--.---")
		if Game.mode == "time_trial":
			var bl := Game.get_best_lap(i)
			bt += "\nLap  " + (Game.format_time(bl) if bl > 0.0 else "--:--.---")
		MenuUI.add_label(c, bt, 28, Vector2(440, 254), Vector2(326, 92), Color(1.0, 0.92, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, 6, true)
	sel = Game.track_index
	on_back = func() -> void: _goto("kart", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		Game.track_index = i
		Game.save_settings()
		Game.start_race()


# ------------------------------------------------------------------ Grand Prix standings

func _screen_standings() -> void:
	stage.set_view("sky")
	_shade_tgt = Vector3(0, 1, 0)
	var last := Game.cup_is_last_race()
	_header("GRAND PRIX", "Standings after race %d of %d  ·  %s" % [Game.cup_race + 1, Game.TRACK_NAMES.size(), Game.TRACK_NAMES[Game.cup_race]])
	_help([["arrows", "Move"], ["Enter", "Select"]])
	var panel := _add_card(Vector2(330, 214), Vector2(1260, 690), MenuUI.NAVY, Callable(), false)
	var order: Array = Game.cup_order(Game.cup_prev)
	var rows: Array = []
	for slot in order.size():
		var ci: int = order[slot]
		var ch: Dictionary = Game.CHARACTERS[ci]
		var is_p := ci == Game.player_character
		var row := MenuUI.Painter.new()
		row.position = Vector2(24, 20 + slot * 82)
		row.size = Vector2(1212, 72)
		var rd := {"ci": ci, "node": row, "slot": slot, "player": is_p}
		row.fn = func(c: CanvasItem, r: Rect2, _tt: float) -> void:
			var s: int = rd["slot"]
			c.draw_style_box(MenuUI.sbox(Color(1.0, 0.56, 0.14, 0.95) if rd["player"] else Color(1, 1, 1, 0.08), 18), r)
			var pc: Color = MenuUI.PLACE_COLS[s] if s < 3 else Color(0.3, 0.36, 0.6)
			c.draw_circle(Vector2(46, 36), 28, MenuUI.INK)
			c.draw_circle(Vector2(46, 36), 24, pc)
			MenuUI.text(c, Vector2(0, 50), str(s + 1), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 92, 6, false)
			c.draw_circle(Vector2(140, 36), 32, Color(ch["body"], 0.5))
			var tex: Texture2D = MenuUI.portraits.get(ci)
			if tex:
				c.draw_texture_rect(tex, Rect2(102, -4, 78, 78), false)
			else:
				c.draw_circle(Vector2(140, 36), 24, ch["body"])
		panel.add_child(row)
		MenuUI.add_label(row, ch["name"] + ("  (you)" if is_p else ""), 44, Vector2(200, 0), Vector2(500, 72), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 8)
		var pts := MenuUI.add_label(row, "+%d" % Game.cup_last[ci], 40, Vector2(720, 0), Vector2(140, 72), Color(0.55, 1.0, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 8)
		pts.pivot_offset = Vector2(70, 36)
		pts.scale = Vector2.ZERO
		var total := MenuUI.add_label(row, str(Game.cup_prev[ci]), 54, Vector2(920, 0), Vector2(240, 72), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 10)
		rd["pts"] = pts
		rd["total"] = total
		rows.append(rd)
	_anim["rows"] = rows
	_anim["phase"] = 0
	_anim["tick"] = 0.0
	cols = 2 if not last else 1
	var labels := ["NEXT RACE", "QUIT CUP"] if not last else ["TROPHY CEREMONY"]
	var bw := 440.0
	var x0 := W * 0.5 - (labels.size() * bw + (labels.size() - 1) * 40.0) * 0.5
	for i in labels.size():
		var b := _add_card(Vector2(x0 + i * (bw + 40.0), 920), Vector2(bw, 84), Color(0.16, 0.7, 0.32) if i == 0 else Color(0.3, 0.34, 0.52))
		MenuUI.add_label(b, labels[i], 46, Vector2.ZERO, b.size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 10)
	on_accept = func(i: int, _p: Vector2) -> void:
		if last:
			_goto("podium")
		elif i == 0:
			Game.cup_next()
		else:
			Game.mode = "single"
			_goto("main", -1)


func _anim_standings(dt: float) -> void:
	var rows: Array = _anim.get("rows", [])
	var st := _screen_t
	if st > 0.7:
		for rd in rows:
			var pl: Label = rd["pts"]
			pl.scale = pl.scale.lerp(Vector2.ONE, 1.0 - exp(-12.0 * dt))
	var k := clampf((st - 1.0) / 1.3, 0.0, 1.0)
	for rd in rows:
		var ci: int = rd["ci"]
		var v := lerpf(Game.cup_prev[ci], Game.cup_points[ci], k)
		(rd["total"] as Label).text = str(roundi(v))
	if k > 0.0 and k < 1.0:
		_anim["tick"] = float(_anim["tick"]) - dt
		if _anim["tick"] <= 0.0:
			_anim["tick"] = 0.08
			Game.play_sfx("tick", -10.0, 1.4)
	if st > 2.5 and int(_anim["phase"]) == 0:
		_anim["phase"] = 1
		var order: Array = Game.cup_order(Game.cup_points)
		var moved := false
		for rd in rows:
			var ns := order.find(rd["ci"])
			if ns != rd["slot"]:
				moved = true
			rd["slot"] = ns
			var node: Control = rd["node"]
			var tw := node.create_tween()
			tw.tween_property(node, "position:y", 20.0 + ns * 82.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Game.play_sfx("item_get" if moved else "menu_select", -6.0)


# ------------------------------------------------------------------ trophy podium

func _screen_podium() -> void:
	stage.set_view("podium")
	_shade_tgt = Vector3(0, 0, 1)
	var order: Array = Game.cup_order(Game.cup_points)
	var cds: Array = []
	for i in 3:
		var ci: int = order[i]
		cds.append(Game.player_cdata() if ci == Game.player_character else Game.CHARACTERS[ci])
	stage.show_podium(cds)
	_help([["Enter", "Continue"]])
	var title := MenuUI.add_label(cur, "CUP CHAMPIONS!", 104, Vector2(0, 14), Vector2(W, 140), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 22)
	title.pivot_offset = Vector2(W * 0.5, 70)
	_anim["title"] = title
	var tags: Array = []
	for i in 3:
		var ci: int = order[i]
		var tag := MenuUI.Card.new()
		tag.interactive = false
		tag.base = MenuUI.NAVY
		tag.radius = 20
		tag.size = Vector2(300, 96)
		cur.add_child(tag)
		tag.intro(0.8 + i * 0.35)
		MenuUI.add_label(tag, Game.CHARACTERS[ci]["name"], 42, Vector2(0, -2), Vector2(300, 60), MenuUI.PLACE_COLS[i], HORIZONTAL_ALIGNMENT_CENTER, 8)
		MenuUI.add_label(tag, "%d pts" % Game.cup_points[ci], 28, Vector2(0, 50), Vector2(300, 40), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 6, true)
		tags.append(tag)
	_anim["tags"] = tags
	var place := order.find(Game.player_character) + 1
	var msg := "You won the cup!" if place == 1 else ("You finished %s overall" % Game.ordinal(place))
	var tcol: Color = MenuUI.PLACE_COLS[place - 1] if place <= 3 else Color(0.6, 0.7, 0.9)
	var res := _add_card(Vector2(W * 0.5 - 660, 900), Vector2(880, 96), MenuUI.NAVY.lightened(0.05), Callable(), false)
	res.content = func(ci: CanvasItem, _r: Rect2) -> void:
		MenuUI.icon(ci, "trophy", Vector2(70, 50), 36, tcol, t)
	MenuUI.add_label(res, msg + "  ·  %d pts" % Game.cup_points[Game.player_character], 44, Vector2(130, 0), Vector2(730, 96), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 10)
	res.intro(1.8)
	var cont := _add_card(Vector2(W * 0.5 + 250, 904), Vector2(400, 88), Color(0.16, 0.7, 0.32))
	MenuUI.add_label(cont, "CONTINUE", 46, Vector2.ZERO, cont.size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 10)
	confetti.burst(200)
	Game.play_sfx("finish", -2.0)
	on_accept = func(_i: int, _p: Vector2) -> void:
		Game.mode = "single"
		_goto("main", -1)


func _anim_podium(_dt: float) -> void:
	var title: Label = _anim.get("title")
	if title:
		var k := clampf(_screen_t / 0.6, 0.0, 1.0)
		title.scale = Vector2.ONE * (0.3 + 0.7 * k + sin(k * PI) * 0.25 + sin(t * 3.0) * 0.02)
		title.modulate.a = k
	var tags: Array = _anim.get("tags", [])
	for i in tags.size():
		var tag: Control = tags[i]
		var p := stage.camera.unproject_position(stage.step_top(i))
		tag.position = p - Vector2(150, 110) - frame.position


# ------------------------------------------------------------------ automated screenshots

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := Game.menu_shots_dir.path_join(name + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("[menu-shots] saved ", path)


## Steps through every screen (with a made-up cup for standings and podium) and saves PNGs.
func _run_menu_shots() -> void:
	DirAccess.make_dir_recursive_absolute(Game.menu_shots_dir)
	await get_tree().create_timer(0.5).timeout
	var seq := [["title", "01_title", 2.6], ["main", "02_main", 1.4], ["options", "03_options", 1.2],
		["class", "04_class", 1.4], ["racer", "05_racer", 1.6], ["kart", "06_kart", 1.6], ["track", "07_track", 1.6]]
	for s in seq:
		if s[0] == "class":
			Game.mode = "single"
		if s[0] == "racer":
			Game.player_character = 1
		if s[0] == "kart":
			Game.kart_chassis = "light"
			Game.kart_paint = 5
		if s[0] != "title":
			_goto(s[0])
		await _snap_and_settle(s[2])
		await _shot(s[1])
	Game.preview_card(true)
	await _snap_and_settle(1.0)
	await _shot("08_loading")
	Game.preview_card(false)
	# a made-up cup: two races in for the standings, all four for the podium
	Game.start_cup()
	var fake := [[3, 1, 0, 5, 2, 7, 6, 4], [1, 3, 5, 0, 2, 4, 7, 6], [0, 1, 3, 2, 6, 5, 4, 7], [1, 0, 2, 3, 5, 7, 6, 4]]
	for r in 2:
		_fake_cup_race(fake[r])
	Game.cup_race = 1
	_goto("standings")
	await _snap_and_settle(5.0)
	await _shot("09_standings")
	for r in range(2, 4):
		Game.cup_race = r
		_fake_cup_race(fake[r])
	_goto("standings")
	await _snap_and_settle(5.0)
	await _shot("10_standings_final")
	_goto("podium")
	await _snap_and_settle(5.5)
	await _shot("11_podium")
	# the in-race results screens (single race and Grand Prix), over the podium set
	confetti.parts.clear()
	cur.visible = false
	for m in ["single", "gp"]:
		Game.mode = m
		Game.cup_applied = true
		var hud := HUD.new()
		add_child(hud)
		var rows: Array = []
		for p in 8:
			var ci: int = fake[3][p]
			rows.append({"place": p + 1, "name": Game.CHARACTERS[ci]["name"], "time": 92.5 + p * 1.7, "player": ci == Game.player_character,
				"done": p < 6, "color": Game.player_cdata()["kart"] if ci == Game.player_character else Game.CHARACTERS[ci]["kart"]})
		hud.show_results(rows, fake[3].find(Game.player_character) + 1, m == "single")
		await _snap_and_settle(1.2)
		await _shot("12_results_" + m)
		hud.queue_free()
	print("[menu-shots] done")
	get_tree().quit()


func _fake_cup_race(finish: Array) -> void:
	Game.cup_applied = false
	var rows: Array = []
	for p in finish.size():
		rows.append({"place": p + 1, "name": Game.CHARACTERS[finish[p]]["name"]})
	Game.cup_apply_results(rows)


func _snap_and_settle(secs: float) -> void:
	await get_tree().process_frame
	var v: Dictionary = {"title": "title", "main": "side", "options": "side", "class": "sky", "racer": "side", "kart": "side", "track": "sky", "standings": "sky", "podium": "podium"}
	stage.set_view(v.get(screen, "side"), true)
	var t0 := Time.get_ticks_msec()
	var frames := 0
	while frames < 6 or (Time.get_ticks_msec() - t0) < secs * 1000.0:
		await get_tree().process_frame
		frames += 1
