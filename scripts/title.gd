extends Node3D
## The front end: launch (ident -> logo -> title), main menu, speed class, racer,
## kart, track, plus Options, Grand Prix standings and the trophy podium.
## Arrows / d-pad / stick move (held arrows repeat), Enter / Space / A select,
## Esc / Backspace / B / right-click go back, and the mouse can point and click.
## Look: MenuUI's palette with Changa One display
## type over Saira, an accent per screen / item / racer / track, spring pops and sheens.

const W := 1920.0
const H := 1080.0
const DIRS := ["ui_up", "ui_down", "ui_left", "ui_right"]
const MAIN_GROUPS := ["Classic", "Arcade"]
## [destination, title, description, badge, colour]
const MAIN_MODES := [
	[
		["gp", "Grand Prix", "Four races. Win the cup on points.", "gp", Color("ffca46")],
		["single", "Single Race", "Any course, eight karts.", "race", Color("51d6ff")],
		["time_trial", "Time Trial", "Chase your fastest lap.", "clock", Color("63e5bb")],
	],
	[
		["elimination", "Elimination", "24 karts, 3 laps, 2 cuts.", "elim", Color("ffb347")],
		["free_drive", "Free Drive", "Explore and find 12 stars.", "star", Color("5fe3c0")],
		["duel", "Duel", "You against one rival.", "duel", Color("ff7266")],
		["pure", "Pure Race", "Eight karts, no items.", "speed", Color("c2a1ff")],
		["sprint", "Last Dash", "Start last. One lap.", "dash", Color("ffa36b")],
		["turbo", "Turbo Rush", "Every box is a boost.", "turbo", Color("70eee6")],
	],
]
## Arcade's six modes sit in two columns.
const MAIN_GRID_MIN := 5
const MAIN_UTILITIES := [
	["options", "Options", "", "gear", Color("bbcae1")],
	["quit", "Quit", "", "exit", Color("bbcae1")],
]
const CLASS_INFO := [
	["Relaxed pace. Room to learn every line."],
	["The classic arcade speed."],
	["Flat out. Hold on tight."],
]
const OPT_ROWS := ["Laps", "Graphics", "3D resolution cap", "Sun shadows", "Music", "Sound FX", "Fullscreen", "Back"]
const VERSION := "v1.2"
const LEFT := 112.0
## The title wordmark: lower-left, at up to this scale of its 168 px design size,
## no wider than TITLE_WM_MAX_W, its bottom edge on TITLE_WM_BOTTOM.
const TITLE_WM_SCALE := 1.18
const TITLE_WM_MAX_W := 776.0
const TITLE_WM_LEFT := LEFT + 54.0
const TITLE_WM_BOTTOM := 874.0

static var _main_page := 0
static var _main_sel := 0
static var _booted := false

var stage: MenuStage
var layer: CanvasLayer
var frame: Control
var backdrop: MenuUI.Backdrop
var cur: Control
var help: MenuUI.HelpBar
var confetti: MenuUI.Confetti
var screen := ""
var items: Array = []
var main_entries: Array = []
var cols := 1
var sel := 0
var on_accept: Callable
var on_back: Callable
var on_move: Callable
var on_side: Callable
var on_page: Callable    # track select: left/right off the edge of the grid turns the page
var held := ""
var held_t := 0.0
var t := 0.0
var _lock := 0.0
var _screen_t := 0.0
var _anim: Dictionary = {}
var cursor: MenuUI.Cursor
var _booting := false
var _wm_handoff := false
const PhotoMode := preload("res://scripts/garage/photo_mode.gd")
var _photo: PhotoMode
var _studio_return := "kart"
var _studio_row := 0
const CoursePoster := preload("res://scripts/ui/course_poster.gd")
var _poster: CoursePoster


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
		_goto(start, 1, true)
		MenuUI.ensure_portraits(self)
		_prefetch_tracks()
	if Game.menu_shots_dir != "":
		_run_menu_shots()
	elif Game.title_shot and Game.shots_dir != "":
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(Game.shots_dir.path_join("title.png"))
		Game.request_quit()


# ------------------------------------------------------------------ launch

## Warm the current cup first. Loading every cover here would stretch the
## boot animation and evict the first page from the bounded texture cache.
func _prefetch_tracks() -> void:
	for i in Game.cup_tracks(Game.cup_of(Game.track_index)):
		MenuUI.track_still(i)
		MenuUI.track_outline(i)
		await get_tree().process_frame
		if not is_inside_tree():
			return


## Waits secs (or until a skip when skippable). Returns true if skipped.
## Waits secs of game time (the clock the tweens run on, so the reveal stays in step
## with them even through a hitch or a fixed-fps capture).
func _hold(secs: float, ov: LaunchOverlay, skippable := true) -> bool:
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		if not is_inside_tree():
			return true
		if skippable and ov.take_skip():
			return true
	return false


## Seconds into boot_sting where its low impact lands, so the logo can arrive on it:
## the biggest rise in low-frequency level (a 4 ms running mean as a low-pass, 10 ms
## RMS windows) between 0.3 and 1.6 s. 0.95 s (the sting as delivered) if unreadable.
func _sting_hit_time() -> float:
	var s := Game.get_sfx("boot_sting") as AudioStreamWAV
	if s == null or s.format != AudioStreamWAV.FORMAT_16_BITS or s.data.is_empty():
		return 0.95
	var ch := 2 if s.stereo else 1
	var data := s.data
	var frames := mini(data.size() / (2 * ch), int(s.mix_rate * 1.8))
	var k := maxi(1, int(s.mix_rate * 0.004))
	var win := maxi(1, int(s.mix_rate * 0.01))
	var env := PackedFloat32Array()
	var run := 0.0
	var acc := 0.0
	var cnt := 0
	for i in frames:
		run += data.decode_s16(i * 2 * ch)
		if i >= k:
			run -= data.decode_s16((i - k) * 2 * ch)
		var lp := run / k
		acc += lp * lp
		cnt += 1
		if cnt == win:
			env.append(sqrt(acc / win))
			acc = 0.0
			cnt = 0
	var best := 0.0
	var best_t := 0.95
	for j in range(30, mini(160, env.size())):
		var rise := env[j] - env[maxi(j - 8, 0)]
		if rise > best:
			best = rise
			best_t = j * 0.01
	return best_t


## First launch: a beat of black, the studio ident (the racers' karts and portraits
## are built while it holds), the wordmark revealed with one light sweep on the
## sting, then the backdrop lifts off the title flyover and the mark settles into
## its place. Any key, button or click moves on.
func _boot(start: String) -> void:
	_booting = true
	var bl := CanvasLayer.new()
	bl.layer = 110
	add_child(bl)
	var ov := LaunchOverlay.new()
	bl.add_child(ov)
	var shots := Game.menu_shots_dir != ""
	await get_tree().process_frame
	await _hold(0.45, ov, false)
	# the ident
	Game.play_sfx("ident", -6.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ov, "ident_a", 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(ov, "ident_s", 1.025, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	if not is_inside_tree():
		return
	var t_hold := Time.get_ticks_msec()
	for c in Game.CHARACTERS:
		stage.prebuild(c)
		await get_tree().process_frame
		if not is_inside_tree():
			return
	await MenuUI.ensure_portraits(self)
	if not is_inside_tree():
		return
	await _prefetch_tracks()
	if not is_inside_tree():
		return
	var hit := _sting_hit_time()
	if shots:
		await _shot("00a_ident")
	var skipped := false
	var left := 0.7 - (Time.get_ticks_msec() - t_hold) / 1000.0
	if left > 0.0:
		skipped = await _hold(left, ov)
	tw = create_tween()
	tw.tween_property(ov, "ident_a", 0.0, 0.25 if skipped else 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if not skipped:
		await _hold(0.2, ov, false)
	# the logo, on the sting
	var wm := ov.wordmark
	wm.position = ov.centre() - wm.size * 0.5 + Vector2(0, -10)
	wm.scale = Vector2.ONE * 0.955
	wm.rotation = -.055
	wm.tagline_a = 0.0
	Game.play_sfx("boot_sting", -3.0)
	var t_logo := 0.0
	tw = create_tween().set_parallel(true)
	# black through the swell, the mark arriving on the impact, the sweep riding the shimmer
	tw.tween_property(wm, "modulate:a", 1.0, minf(hit, 0.75)).set_delay(maxf(hit - 0.75, 0.0)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(wm, "scale", Vector2.ONE, 3.2).set_delay(maxf(hit - 0.75, 0.0)).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(ov, "glow_a", 1.0, 1.2).set_delay(maxf(hit - 0.4, 0.0)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(wm, "sweep", 1.0, 1.2).from(0.0).set_delay(hit).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(wm, "tagline_a", 1.0, 0.7).set_delay(hit + 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if shots:
		while t_logo < hit + 0.5:
			await get_tree().process_frame
			t_logo += get_process_delta_time()
		await _shot("00b_logo")
	while t_logo < hit + 2.3:
		await get_tree().process_frame
		t_logo += get_process_delta_time()
		if not is_inside_tree():
			return
		if t_logo > 0.5 and ov.take_skip():
			break
	if tw.is_valid():
		tw.kill()
	wm.sweep = -1.0
	wm.modulate.a = 1.0
	wm.tagline_a = 1.0
	# into the title
	_wm_handoff = start == "title"
	_goto(start, 1, true)
	MenuUI.ui_sfx("ui_whoosh", -14.0)
	tw = create_tween().set_parallel(true)
	tw.tween_property(ov, "bg_a", 0.0, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(ov, "glow_a", 0.0, 0.8)
	var twm: Wordmark = _anim.get("wordmark")
	if _wm_handoff and twm:
		var c := frame.position + cur.position + twm.position + twm.size * 0.5
		tw.tween_property(wm, "position", c - wm.size * 0.5, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(wm, "scale", twm.scale, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	else:
		tw.tween_property(wm, "modulate:a", 0.0, 0.6)
	await tw.finished
	if twm and is_instance_valid(twm):
		twm.modulate.a = 1.0
	_wm_handoff = false
	_screen_t = 0.0
	bl.queue_free()
	_booting = false


# ------------------------------------------------------------------ frame

func _build_ui() -> void:
	layer = CanvasLayer.new()
	add_child(layer)
	backdrop = MenuUI.Backdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(backdrop)
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size = Vector2(W, H)
	layer.add_child(frame)
	help = MenuUI.HelpBar.new()
	help.position = Vector2(W - 1272, H - 92)
	help.size = Vector2(1200, 52)
	help.back_pressed.connect(_back)
	frame.add_child(help)
	confetti = MenuUI.Confetti.new()
	confetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(confetti)


# ------------------------------------------------------------------ screen plumbing

func _goto(name: String, dir := 1, instant := false) -> void:
	if _poster:
		_close_preview()
	var old := cur
	if old:
		old.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_disable_mouse(old)
		var tw := old.create_tween().set_parallel(true)
		tw.tween_property(old, "position:x", -dir * 60.0, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(old, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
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
	on_page = Callable()
	_anim = {}
	held = ""
	screen = name
	_screen_t = 0.0
	confetti.clear()
	cursor = null
	stage.spin_mode = "face"
	if name == "title":
		Game.play_music("music_title", -6.0, 1.8)
	else:
		Game.play_music("music_menu", -6.0, 1.2)
	call("_screen_" + name)
	for i in items.size():
		(items[i] as MenuUI.Card).intro(0.08 + (i / cols if name in ["racer", "rival", "kart"] else i) * 0.045)
	if not items.is_empty():
		cursor = MenuUI.Cursor.new()
		cursor.arrow = cols == 1
		cur.add_child(cursor)
	if not instant:
		cur.position.x = dir * 60.0
		cur.modulate.a = 0.0
		var tw := cur.create_tween().set_parallel(true)
		tw.tween_property(cur, "position:x", 0.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.06)
		tw.tween_property(cur, "modulate:a", 1.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(0.06)
		_lock = 0.15
	if not items.is_empty():
		_select(clampi(sel, 0, items.size() - 1))


func _disable_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_disable_mouse(c)


func _add_card(pos: Vector2, sz: Vector2, kind := "panel", content := Callable(), interactive := true, accent := MenuUI.GOLD) -> MenuUI.Card:
	var c := MenuUI.Card.new()
	c.position = pos
	c.home = pos
	c.size = sz
	c.kind = kind
	c.accent = accent
	c.content = content
	c.interactive = interactive
	cur.add_child(c)
	if interactive:
		items.append(c)
		c.hovered.connect(func() -> void:
			var i := items.find(c)
			if i >= 0 and i != sel and not Game.is_transitioning():
				_select(i)
				Game.play_sfx("menu_move", -10.0))
		c.clicked.connect(func(p: Vector2) -> void:
			var i := items.find(c)
			if i >= 0 and not Game.is_transitioning() and _lock <= 0.0:
				_select(i)
				_accept(p))
	return c


## Stagger the three speed stripes, display title and expanding underline.
func _header(overline: String, title: String, accent := MenuUI.GOLD) -> void:
	var p := MenuUI.Painter.new()
	p.position = Vector2(LEFT, 52)
	p.size = Vector2(1100, 170)
	var ov := overline.to_upper()
	p.fn = func(ci: CanvasItem, _r: Rect2, _tt: float) -> void:
		for j in 3:
			var at := Vector2(6+12*j,30)
			ci.draw_line(at, at+Vector2(6,-19), accent, 7., true)
		MenuUI.text(ci, Vector2(55,28), ov, 19, accent, HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
		MenuUI.pop_text(ci, Vector2(0,119), title.to_upper(), 78, MenuUI.PAPER)
		var width := minf(MenuUI.text_width(title.to_upper(),78,"display"), 718.)
		var u := MenuUI.ease_out((_tt-.08)/.42)
		if u > .01:
			ci.draw_line(Vector2(2,140),Vector2(2+width*u,140), Color(accent,.36), 2., true)
			ci.draw_line(Vector2(2,140),Vector2(2+width*.25*u,140), accent, 7., true)
	p.animate(.55)
	cur.add_child(p)
	p.modulate.a = 0.0
	p.position.x -= 40.0
	var tw := p.create_tween().set_parallel(true)
	tw.tween_property(p, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(0.03)
	tw.tween_property(p, "position:x", LEFT, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.03)


func _help(entries: Array) -> void:
	help.set_entries(entries)


func _select(i: int) -> void:
	sel = i
	for k in items.size():
		(items[k] as MenuUI.Card).set_selected(k == i)
	if cursor and i < items.size():
		var c: MenuUI.Card = items[i]
		cursor.go(c.focus_rect().grow(6.0), c.radius + 6.0)
	if on_move.is_valid():
		on_move.call(i)


func _move(d: String) -> void:
	if items.is_empty():
		return
	if _poster:
		_browse_preview(-1 if d in ["ui_left", "ui_up"] else 1)
		return
	if cols == 1 and d in ["ui_left", "ui_right"]:
		if on_side.is_valid():
			on_side.call(-1 if d == "ui_left" else 1)
		return
	var n := items.size()
	# Options and Quit share one row. Enter that row on Options, never Quit.
	if screen == "main":
		var modes: int = MAIN_MODES[_main_page].size()
		var gc := _main_cols(_main_page)
		var rows := ceili(float(modes) / gc)
		var down := d == "ui_down"
		var ni := 0
		if sel >= modes:
			# from the Options / Quit row: back into the grid, same side
			var c := mini(sel - modes, gc - 1)
			ni = c if down else mini((rows - 1) * gc + c, modes - 1)
		else:
			var r := sel / gc
			var c := sel % gc
			if (down and r == rows - 1) or (not down and r == 0):
				ni = modes + (c if gc > 1 else 0)   # Options sits under the left column, Quit under the right
			else:
				ni = mini(sel + (gc if down else -gc), modes - 1)
		_select(ni)
		Game.play_sfx("menu_move", -8.)
		return
	var r := sel / cols
	var c := sel % cols
	var rows := ceili(float(n) / cols)
	var row_len := mini(cols, n - r * cols)
	if on_page.is_valid() and ((d == "ui_left" and c == 0) or (d == "ui_right" and c == row_len - 1)):
		on_page.call(-1 if d == "ui_left" else 1)
		return
	match d:
		"ui_left": c = wrapi(c - 1, 0, row_len)
		"ui_right": c = wrapi(c + 1, 0, row_len)
		"ui_up": r = wrapi(r - 1, 0, rows)
		"ui_down": r = wrapi(r + 1, 0, rows)
	var ni := mini(r * cols + c, n - 1)
	if ni != sel:
		_select(ni)
		Game.play_sfx("menu_move", -8.0)


# A short spray of enamel flecks. It lives on the frame so a departing card can
# finish its animation after the next screen mounts. No simulation or global RNG.
func _flecks(at: Vector2, tint: Color) -> void:
	var fx := MenuUI.Painter.new()
	fx.position = at
	fx.z_index = 5
	fx.fn = func(ci: CanvasItem, _rect: Rect2, elapsed: float) -> void:
		var u := clampf(elapsed / .36, 0., 1.)
		for i in 9:
			var dir := Vector2.RIGHT.rotated(i * 2.4)
			var start := dir * (15. + MenuUI.ease_out(u) * (42. + 11.*(i%4)))
			var col := [tint, MenuUI.PAPER, MenuUI.GOLD][i%3] as Color
			ci.draw_line(start, start + dir * (1. - u) * 23., Color(col,1.-u*u), 4., true)
	frame.add_child(fx)
	fx.animate(.36)
	fx.create_tween().tween_interval(.38).finished.connect(fx.queue_free)


func _accept(pos := Vector2(-1, -1)) -> void:
	if _poster and Game.is_transitioning():
		return
	if on_accept.is_valid():
		match screen:
			"track": Game.play_sfx("ui_grid", -4.)
			"kart", "racer", "rival": Game.play_sfx("ui_lock", -4.)
			"title": pass
			_:
				if screen != "paint" or pos.x < 0 or sel == SHOP_ROWS.size():
					Game.play_sfx("menu_select", -6.)
		if sel < items.size():
			var c := items[sel] as MenuUI.Card
			c.punch()
			if not _poster and screen in ["main","kart","racer","rival","track"]:
				_flecks(c.home + Vector2(c.size.x-12,14),c.accent)
		on_accept.call(sel, pos)


func _back() -> void:
	if Game.is_transitioning() or _lock > 0.0:
		return
	if _poster:
		_toggle_preview()
		return
	if on_back.is_valid():
		Game.play_sfx("menu_back", -6.0)
		on_back.call()


func _input(e: InputEvent) -> void:
	if screen == "track" and ((e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_V)
			or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_RIGHT_STICK)):
		_toggle_preview()
		get_viewport().set_input_as_handled()
		return
	if screen == "studio" and _lock <= 0.0 and not Game.is_transitioning():
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			_back()
		else:
			var pos: Vector2 = e.position - frame.position if e is InputEventMouse else Vector2.ZERO
			_photo.handle(e, pos)
		return
	if screen in ["kart", "paint"] and _lock <= 0.0 and not Game.is_transitioning():
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if Rect2(1060, 165, 860, 570).has_point(e.position - frame.position):
				if screen == "kart" and _anim.angle_id >= 0:
					_choose_view(-1)
				stage.spin += e.relative.x * 0.009
		var key := -1
		var button := -1
		if e is InputEventKey and e.pressed and not e.echo:
			key = e.physical_keycode
		if e is InputEventJoypadButton and e.pressed:
			button = e.button_index
		if key == KEY_V or button == JOY_BUTTON_RIGHT_STICK:
			_open_studio()
			get_viewport().set_input_as_handled()
		elif screen == "kart" and (key == KEY_C or button == JOY_BUTTON_X):
			_choose_view((_anim.angle_id + 1) % VIEW_ANGLES.size())
			get_viewport().set_input_as_handled()
		elif screen == "paint":
			if key == KEY_R or button == JOY_BUTTON_X:
				_anim.cycle_set.call()
				get_viewport().set_input_as_handled()
			elif key in [KEY_F, KEY_L] or button in [JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER]:
				_anim.favorite_action.call(key == KEY_F or button == JOY_BUTTON_Y)
				get_viewport().set_input_as_handled()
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
	if screen in ["kart", "paint"] and not Game.is_transitioning():
		var turn := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		for device in Input.get_connected_joypads():
			var axis := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
			if absf(axis) > 0.2:
				turn = axis
				break
		if screen == "kart" and _anim.angle_id >= 0:
			if turn != 0.0:
				_choose_view(-1)
			else:
				stage.spin = lerp_angle(stage.spin, VIEW_ANGLES[_anim.angle_id], 1.0 - exp(-9.0 * dt))
		stage.spin += turn * dt * 2.4
	var vs := get_viewport().get_visible_rect().size
	var fp := ((vs - Vector2(W, H)) * 0.5).round()
	if frame.position != fp:
		frame.position = fp
	if _poster:
		_poster.position = -fp
		_poster.size = vs
	backdrop.dip = stage.dip
	match screen:
		"title":
			_anim_title(dt)
		"standings":
			_anim_standings(dt)
		"podium":
			_anim_podium(dt)


## The look behind a screen: side band, full dim or title pool, and its accent.
func _ground(mode: String, accent := MenuUI.GOLD, floor_glow := 0.0) -> void:
	match mode:
		"side": backdrop.set_mode(1.0, 0.0, 0.0, accent, floor_glow)
		"full": backdrop.set_mode(0.0, 1.0, 0.0, accent)
		"title": backdrop.set_mode(0.0, 0.0, 1.0, accent)
		"podium": backdrop.set_mode(0.0, 0.0, 0.6, accent)


# ------------------------------------------------------------------ title

func _screen_title() -> void:
	stage.start_grid()
	stage.set_view("title", _wm_handoff)
	stage.show_racer(Game.player_cdata(), false)
	_ground("title")
	_help([])
	var wm := Wordmark.new(168)
	var ws := minf(TITLE_WM_SCALE, TITLE_WM_MAX_W / wm.size.x)
	wm.scale = Vector2.ONE * ws
	wm.rotation = -.055
	# placed by its top-left at scale (the pivot is its centre), bottom edge fixed
	wm.position = Vector2(TITLE_WM_LEFT, TITLE_WM_BOTTOM - wm.size.y * ws) - wm.size * (1.0 - ws) * 0.5
	cur.add_child(wm)
	_anim["wordmark"] = wm
	if _wm_handoff:
		wm.modulate.a = 0.0
	else:
		wm.modulate.a = 0.0
		wm.tagline_a = 0.0
		var tw := wm.create_tween().set_parallel(true)
		tw.tween_property(wm, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(0.15)
		tw.tween_property(wm, "tagline_a", 1.0, 0.8).set_delay(0.5)
		tw.tween_property(wm, "sweep", 1.0, 1.3).from(0.0).set_delay(0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.chain().tween_callback(func() -> void: wm.sweep = -1.0)
	# sparkles around the mark: drawn once, twinkled by transform only
	var cap := wm.cap_rect()
	var sparks: Array = []
	var spots := [Vector2(-0.04, 0.05), Vector2(1.02, -0.1), Vector2(0.62, -0.22), Vector2(1.07, 0.78), Vector2(0.28, -0.16)]
	for k in spots.size():
		var sp := MenuUI.Painter.new()
		sp.size = Vector2(40, 40)
		sp.pivot_offset = Vector2(20, 20)
		var big := k % 2 == 0
		sp.fn = func(ci: CanvasItem, _r: Rect2, _tt: float) -> void:
			ci.draw_circle(Vector2(20, 20), 9.0 if big else 6.0, Color(MenuUI.GOLD, 0.16))
			MenuUI.star(ci, Vector2(20, 20), 17.0 if big else 11.0, Color(1.0, 0.95, 0.82), 0.2)
		var lp: Vector2 = wm.position + wm.pivot_offset + (cap.position + cap.size * spots[k] - wm.pivot_offset).rotated(wm.rotation) * ws
		sp.position = lp - Vector2(20, 20)
		sp.scale = Vector2.ZERO
		cur.add_child(sp)
		sparks.append(sp)
	_anim["sparks"] = sparks
	var y := TITLE_WM_BOTTOM + 31.0
	var prompt := MenuUI.Painter.new()
	prompt.size = Vector2(336, 64)
	prompt.pivot_offset = prompt.size * .5
	prompt.position = Vector2(TITLE_WM_LEFT + wm.size.x * ws * .5 - prompt.pivot_offset.x, y)
	prompt.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
		var ink := Color("0b1a35")
		var gold := Color("ffcf42")
		var poly := PackedVector2Array([Vector2(18,0),Vector2(336,0),Vector2(318,64),Vector2(0,64)])
		ci.draw_colored_polygon(poly, gold)
		ci.draw_polyline(PackedVector2Array([poly[3],poly[2],poly[1]]), Color("de8525"), 4., true)
		MenuUI.icon(ci, "race", Vector2(47,32), 17., ink)
		var label := "PRESS ENTER" if Input.get_connected_joypads().is_empty() else "PRESS A"
		ci.draw_string(MenuUI.display(900,.7), Vector2(74,42), label, HORIZONTAL_ALIGNMENT_CENTER, 190, 23, ink)
		for i in 2:
			MenuUI.chevron(ci, Vector2(278 + 13*i,32), 10, 1, ink, 4.)
	prompt.modulate.a = 0.0
	cur.add_child(prompt)
	Input.joy_connection_changed.connect(prompt.queue_redraw.unbind(2))
	_anim["prompt"] = prompt
	MenuUI.add_label(cur, VERSION, 15, Vector2(W - 260, H - 70), Vector2(200, 30), Color(MenuUI.MUTED, 0.85), HORIZONTAL_ALIGNMENT_RIGHT, "caps")
	on_accept = func(_i: int, _p: Vector2) -> void:
		_flecks(_anim.prompt.position + Vector2(300,32), MenuUI.GOLD)
		Game.play_sfx("ui_start", -5.0)
		MenuUI.ui_sfx("ui_whoosh", -16.0)
		var pt: Control = _anim.get("prompt")
		if pt:
			var tw := pt.create_tween()
			tw.tween_property(pt, "scale", Vector2.ONE * 1.18, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(pt, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_goto("main")


func _anim_title(_dt: float) -> void:
	# transforms and alpha only (no redraws): the prompt breathes, sparkles twinkle
	var pt: Control = _anim.get("prompt")
	if pt:
		var k := clampf((_screen_t - .38) / .42, 0.0, 1.0)
		var br := 0.5 + 0.5 * sin((_screen_t - 1.0) * TAU / 2.4 - PI * 0.5)
		pt.modulate.a = k * (.90 + .10 * br)
		var s := 1.10 + 0.018 * br * k
		pt.scale = Vector2(s, s)
	var sparks: Array = _anim.get("sparks", [])
	for k in sparks.size():
		var sp: Control = sparks[k]
		var ph := _screen_t * (0.9 + k * 0.17) + k * 1.9
		var on := clampf((_screen_t - 1.2 - k * 0.15) / 0.4, 0.0, 1.0)
		var tw := pow(maxf(sin(ph), 0.0), 3.0)
		sp.scale = Vector2.ONE * on * (0.25 + 0.75 * tw)
		sp.rotation = ph * 0.35


# ------------------------------------------------------------------ main menu

func _screen_main() -> void:
	stage.set_view("side")
	stage.show_racer(Game.player_cdata())
	_ground("side", MenuUI.GOLD, 0.5)
	_header(Branding.title_case(), "Let’s race!")
	_help([["arrows", "Move"], ["Enter", "Select"], ["Esc", "Back"]])
	# Keep the stage, heading and utility buttons alive when changing tabs.
	var pages := []
	for page in MAIN_GROUPS.size():
		var tab := MenuUI.Painter.new()
		tab.name = MAIN_GROUPS[page]
		tab.position = Vector2(LEFT + page * 345, 224)
		tab.size = Vector2(345, 72)
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.fn = func(ci: CanvasItem, r: Rect2, _t: float) -> void:
			var active := page == _main_page
			var ink := MenuUI.GOLD if active else MenuUI.PAPER2
			MenuUI.text(ci, Vector2(0, 45), MAIN_GROUPS[page].to_upper(), 33, ink, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, "caps")
			MenuUI.chevron(ci, Vector2(22 if page == 0 else r.size.x - 22, 33), 9., -1. if page == 0 else 1., ink, 4.)
			ci.draw_rect(Rect2(0, 68, r.size.x, 5), MenuUI.GOLD if active else MenuUI.HAIR)
		tab.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _lock <= 0.0 and not Game.is_transitioning():
				on_page.call(page - _main_page))
		cur.add_child(tab)
		var modes: Array = MAIN_MODES[page]
		var cards := []
		var gc := _main_cols(page)
		var rows := ceili(float(modes.size()) / gc)
		var pitch := 528. / rows
		var cw := (690. - 22. * (gc - 1)) / gc
		for i in modes.size():
			var at := Vector2(LEFT + (i % gc) * (cw + 22.), 338 + (i / gc) * pitch)
			var card := _mode_card(modes[i], at, Vector2(cw, pitch - 24), false, gc > 1)
			cards.append(card)
		pages.append({"tab": tab, "cards": cards})
	var utilities := []
	for i in MAIN_UTILITIES.size():
		utilities.append(_mode_card(MAIN_UTILITIES[i], Vector2(LEFT + i * 357, 892), Vector2(333, 76), true))

	var show_page := func() -> void:
		for i in pages.size():
			pages[i].tab.queue_redraw()
			for card in pages[i].cards:
				card.visible = i == _main_page
				if not card.visible:
					card.set_selected(false)
		items = pages[_main_page].cards + utilities
		main_entries = MAIN_MODES[_main_page] + MAIN_UTILITIES
	show_page.call()
	sel = _main_sel
	on_page = func(step: int) -> void:
		if step == 0:
			return
		_main_page = wrapi(_main_page + step, 0, MAIN_GROUPS.size())
		show_page.call()
		for i in MAIN_MODES[_main_page].size():
			items[i].intro(.025 * i)
		_select(0)
		Game.play_sfx("menu_move", -8.)
	on_side = func(step: int) -> void:
		held = ""  # One tab per press, even on a held stick.
		var mode_count: int = MAIN_MODES[_main_page].size()
		if sel < mode_count:
			# two columns: step across first, change tab off the outer edge
			var gc := _main_cols(_main_page)
			var c := sel % gc
			if gc > 1 and c + step >= 0 and c + step < gc and sel + step < mode_count:
				_select(sel + step)
				Game.play_sfx("menu_move", -8.)
				return
			on_page.call(step)
			return
		var target := mode_count if step < 0 else mode_count + 1
		if sel != target:
			_select(target)
			Game.play_sfx("menu_move", -8.)
	on_move = func(i: int) -> void:
		if main_entries[i][0] != "quit":
			_main_sel = i
		backdrop.set_accent(main_entries[i][4])
	on_back = func() -> void: _goto("title", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		var action: String = main_entries[i][0]
		match action:
			"options": _goto("options")
			"quit":
				Game.save_settings()
				Game.request_quit()
			_:
				Game.mode = action
				_goto("class")


func _main_cols(page: int) -> int:
	return 2 if (MAIN_MODES[page] as Array).size() >= MAIN_GRID_MIN else 1


func _mode_card(it: Array, pos: Vector2, sz: Vector2, small := false, compact := false) -> MenuUI.Card:
	var acc: Color = it[4]
	var draw_mode := func(ci: CanvasItem, r: Rect2) -> void:
		var u := (ci as MenuUI.Card).sel_t
		var ink := MenuUI.NIGHT if u > .47 else MenuUI.PAPER
		var mid := r.size.y * .5
		var icon_col := acc.lerp(MenuUI.NIGHT, u)
		if small:
			MenuUI.icon(ci, it[3], Vector2(62, mid), 20, icon_col, 2)
			MenuUI.text(ci, Vector2(109, mid + 11), it[1], 31, ink, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
			return
		if compact:
			# half-width tile: icon over the name, one short line under it
			MenuUI.icon(ci, it[3], Vector2(48, 50), 22, icon_col, 2)
			MenuUI.text(ci, Vector2(86 + 6. * u, 62), it[1], 34, ink, HORIZONTAL_ALIGNMENT_LEFT, -1, "display")
			MenuUI.text(ci, Vector2(30, r.size.y - 26), it[2], 21, MenuUI.NIGHT if u > .47 else MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 50, "strong")
			return
		MenuUI.icon(ci, it[3], Vector2(68, mid), 33, icon_col, 2)
		var tx := 134. + 10. * u
		MenuUI.text(ci, Vector2(tx, mid - 1), it[1], 46, ink, HORIZONTAL_ALIGNMENT_LEFT, -1, "display")
		MenuUI.text(ci, Vector2(tx, mid + 34), it[2], 24, MenuUI.NIGHT if u > .47 else MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
		if u > 0.:
			MenuUI.chevron(ci, Vector2(r.size.x - 54 + u * 10, mid), 13., 1., Color(ink, u), 5.)
	var c := _add_card(pos, sz, "ghost" if small else "panel", draw_mode, true, acc)
	c.radius = 16.
	c.plate.param("sparkle", 0.).param("pattern", 0.).param("glow", .2).param("radius", c.radius)
	c.pop = 1.025
	return c


# ------------------------------------------------------------------ options

func _opt_value(row: String) -> String:
	match row:
		"Laps": return str(Game.laps)
		"Graphics": return Game.GRAPHICS_NAMES[Game.graphics]
		"3D resolution cap": return "%dp" % Game.HEIGHT_LIMITS[Game.height_limit] if Game.height_limit else "Auto"
		"Sun shadows": return "On" if Game.sun_shadows else "Off"
		"Music": return "%d%%" % roundi(Game.music_volume * 100)
		"Sound FX": return "%d%%" % roundi(Game.sfx_volume * 100)
		"Fullscreen": return "On" if Game.fullscreen else "Off"
	return ""


func _opt_change(row: String, d: int) -> void:
	match row:
		"Laps": Game.laps = clampi(Game.laps + d, 1, 9)
		"Graphics": Game.graphics = wrapi(Game.graphics + d, 0, 3)
		"3D resolution cap":
			Game.height_limit = wrapi(Game.height_limit + d, 0, Game.HEIGHT_LIMITS.size())
			get_viewport().scaling_3d_scale = Game.base_3d_scale()
		"Sun shadows":
			Game.sun_shadows = not Game.sun_shadows
			stage.sun.shadow_enabled = Game.sun_shadows
		"Music": Game.set_volumes(Game.music_volume + d * 0.1, Game.sfx_volume)
		"Sound FX": Game.set_volumes(Game.music_volume, Game.sfx_volume + d * 0.1)
		"Fullscreen":
			Game.fullscreen = not Game.fullscreen
			Game.apply_window()
		_: return
	Game.play_sfx("ui_toggle", -5.0, 1.0 + 0.04 * d)
	Game.save_settings()
	for l in _anim.get("values", []):
		l[0].text = _opt_value(l[1])
		var vl: Label = l[0]
		if l[1] == row:
			# the value pops as it changes
			vl.pivot_offset = vl.size * 0.5
			var tw := vl.create_tween()
			tw.tween_property(vl, "scale", Vector2.ONE * 1.18, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(vl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if sel < items.size():
		(items[sel] as MenuUI.Card).queue_redraw()


func _screen_options() -> void:
	stage.set_view("side")
	_ground("side", MenuUI.CYAN)
	_header("Settings", "Options", MenuUI.CYAN)
	_help([["arrows", "Change"], ["Enter", "Select"], ["Esc", "Back"]])
	var values: Array = []
	for i in OPT_ROWS.size():
		var row: String = OPT_ROWS[i]
		var is_back := row == "Back"
		var y := 218.0 + i * 89.0 + (16.0 if is_back else 0.0)
		var _draw2 := func(ci: CanvasItem, r: Rect2) -> void:
			var card := ci as MenuUI.Card
			if is_back:
				MenuUI.icon(ci, "back", Vector2(44, r.size.y * 0.5), 18.0, MenuUI.PAPER)
				return
			var a := 0.3 + 0.7 * card.sel_t
			MenuUI.chevron(ci, Vector2(462, r.size.y * 0.5), 9.0, -1.0, Color(MenuUI.PAPER, a), 4.0)
			MenuUI.chevron(ci, Vector2(r.size.x - 38, r.size.y * 0.5), 9.0, 1.0, Color(MenuUI.PAPER, a), 4.0)
			if row in ["Music", "Sound FX"]:
				var v := clampf(Game.music_volume if row == "Music" else Game.sfx_volume, 0.0, 1.0)
				var x0 := 490.0
				var bw := r.size.x - 38 - 30 - x0
				var n := 10
				var sw := (bw - 3.0 * (n - 1)) / n
				for k in n:
					var on := k < roundi(v * n)
					ci.draw_style_box(MenuUI.box(Color(1, 1, 1, 0.9) if on and card.sel_t > 0.5 else (MenuUI.CYAN if on else Color(1, 1, 1, 0.1)), 2), Rect2(x0 + k * (sw + 3.0), r.size.y - 20, sw, 6))
		var c := _add_card(Vector2(LEFT, y), Vector2(800 if not is_back else 260, 80), "ghost" if is_back else "panel", _draw2, true, MenuUI.CYAN)
		if is_back:
			MenuUI.add_label(c, row, 26, Vector2(70, 0), Vector2(170, 80), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
		else:
			MenuUI.add_label(c, row, 30, Vector2(34, 0), Vector2(400, 80), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
			var v := MenuUI.add_label(c, _opt_value(row), 30, Vector2(480, -8 if row in ["Music", "Sound FX"] else 0), Vector2(270, 80), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, "display", true)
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
	_ground("full", MenuUI.CLASS_COLS[clampi(Game.speed_class, 0, 2)])
	_header(Game.MODE_NAMES[Game.mode], "Choose your speed" if Game.mode == "time_trial" else "Race setup")
	_help([["arrows", "Move"], ["Enter", "Select"], ["Esc", "Back"]])
	# two rows of three: the speed class on top, how hard the bots are underneath.
	# Enter on a speed drops to the rivals row; Enter on rivals goes on to the racers.
	cols = 3
	var cw := 500.0
	var gap := 40.0
	var x0 := (W - (cw * 3 + gap * 2)) * 0.5
	var picked_box := func(ci: CanvasItem, r: Rect2, col: Color) -> void:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_border_width_all(4)
		sb.border_color = col
		sb.set_corner_radius_all(int(MenuUI.RADIUS))
		ci.draw_style_box(sb, Rect2(Vector2(-2, -2), r.size + Vector2(4, 4)))
	for i in Game.SPEED_CLASSES.size():
		var info: Array = CLASS_INFO[i]
		var acc: Color = MenuUI.CLASS_COLS[i]
		var top: float = Game.SPEED_CLASSES[i]["top"]
		var spd: float = remap(top, 18.0, 33.0, 0.3, 1.0)
		var _draw3 := func(ci: CanvasItem, r: Rect2) -> void:
			var card := ci as MenuUI.Card
			MenuUI.badge(ci, "speed", Vector2(76, 72), 38.0, acc, card.sel_t, i + 1)
			var bw := r.size.x - 88.0
			var n := 12
			var sw := (bw - 4.0 * (n - 1)) / n
			for k in n:
				var on := float(k) < spd * n
				var col := acc.lerp(Color.WHITE, 0.3 * float(k) / n) if on else Color(1, 1, 1, 0.1)
				if on and card.sel_t > 0.5:
					col = Color.WHITE.lerp(acc, 0.15)
				ci.draw_style_box(MenuUI.box(col, 3), Rect2(44 + k * (sw + 4.0), 196 - k * 1.2, sw, 14 + k * 1.2))
			if Game.speed_class == i:
				picked_box.call(ci, r, acc)
		var c := _add_card(Vector2(x0 + i * (cw + gap), 230), Vector2(cw, 290), "panel", _draw3, true, acc)
		c.plate.param("flood", .16)
		c.pop = 1.04
		MenuUI.add_label(c, Game.SPEED_CLASSES[i]["name"], 66, Vector2(134, 26), Vector2(340, 90), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
		var d := MenuUI.add_label(c, info[0], 21, Vector2(46, 128), Vector2(410, 56), MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, "strong", true)
		d.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		MenuUI.add_label(c, "%d KM/H" % roundi(top * 3.6), 16, Vector2(44, 228), Vector2(300, 30), Color(MenuUI.PAPER, .8), HORIZONTAL_ALIGNMENT_LEFT, "caps", true)
	var solo: bool = Game.mode in ["time_trial", "free_drive"]     # no one to race: speed only
	var levels: Array = [] if solo else Game.BOT_LEVELS
	var cap := MenuUI.add_label(cur, "" if solo else "RIVALS", 18, Vector2(x0 + 4, 566), Vector2(800, 34), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "caps", true)
	cap.modulate.a = 0.85
	for j in levels.size():
		var lv: Dictionary = levels[j]
		var acc: Color = MenuUI.CLASS_COLS[j]
		var _drawb := func(ci: CanvasItem, r: Rect2) -> void:
			var card := ci as MenuUI.Card
			# a three-step meter for the level
			for k in Game.BOT_LEVELS.size():
				var on := k <= j
				ci.draw_style_box(MenuUI.box(acc if on else Color(1, 1, 1, 0.1), 3), Rect2(r.size.x - 132 + k * 34, 64 - k * 10, 26, 18 + k * 10))
			if Game.bot_level == j:
				picked_box.call(ci, r, acc)
		var c := _add_card(Vector2(x0 + j * (cw + gap), 610), Vector2(cw, 180), "panel", _drawb, true, acc)
		c.plate.param("flood", .16)
		c.pop = 1.04
		MenuUI.add_label(c, str(lv["name"]), 52, Vector2(40, 22), Vector2(300, 76), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
		var d := MenuUI.add_label(c, str(lv["info"]), 21, Vector2(42, 108), Vector2(420, 56), MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, "strong", true)
		d.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sel = Game.speed_class
	on_move = func(i: int) -> void:
		backdrop.set_accent(MenuUI.CLASS_COLS[i % 3])
	on_back = func() -> void: _goto("main", -1)
	on_accept = func(i: int, _p: Vector2) -> void:
		if i < 3:
			Game.speed_class = i
			Game.save_settings()
			if solo:
				_goto("racer")
				return
			for it in items:
				(it as CanvasItem).queue_redraw()
			_select(3 + Game.bot_level)
			return
		Game.bot_level = i - 3
		Game.save_settings()
		_goto("racer")


# ------------------------------------------------------------------ racer select

func _screen_rival() -> void:
	_screen_racer(true)


func _screen_racer(rival := false) -> void:
	stage.set_view("side")
	stage.spin_mode = "spin"
	var pc := MenuUI.racer_color(Game.CHARACTERS[Game.player_character])
	_ground("side", pc, 1.0)
	var context: String = Game.MODE_NAMES[Game.mode] + "  ·  " + Game.SPEED_CLASSES[Game.speed_class]["name"]
	if rival:
		context += "  ·  " + str(Game.CHARACTERS[Game.player_character].name) + " vs"
	elif Game.mode not in ["time_trial", "free_drive"]:
		context += "  ·  %s %s" % [Game.BOT_LEVELS[Game.bot_level]["name"], "bot" if Game.mode == "duel" else "bots"]
	_header(context, "Choose your rival" if rival else "Choose your racer")
	_help([["arrows", "Move"], ["Enter", "Select"], ["Esc", "Back"]])
	# All Stars, Grand Tour, guests, then the original eight.
	# Menu slots are independent of the stable IDs used for settings and results.
	var guests := Game.BASE_RACERS.size()
	var stars := guests + Game.GUESTS.size()
	var order := range(stars, Game.CHARACTERS.size()) + range(guests, stars) + range(guests)
	if rival:
		order.erase(Game.player_character)
	cols = 8
	var gap := 10.0
	var tw := 109.0
	var th := 140.0
	var width := cols * tw + (cols - 1) * gap
	var count := MenuUI.add_label(cur, "", 28, Vector2(LEFT + width - 192, 104), Vector2(190, 64), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, "num", true)
	for slot in order.size():
		var i: int = order[slot]
		var ch: Dictionary = Game.CHARACTERS[i]
		var rc := MenuUI.racer_color(ch)
		var portrait := func(ci: CanvasItem, r: Rect2) -> void:
			var card := ci as MenuUI.Card
			var center := Vector2(r.size.x * 0.5, 59.0)
			ci.draw_circle(center, 52, Color(rc, .20 + .28 * card.sel_t), true, -1, true)
			ci.draw_arc(center,52,PI*.93,PI*1.88,30,Color(rc,.78),3.,true)
			var tex: Texture2D = MenuUI.portraits.get(i)
			if tex:
				var ps := 108.0 + 7.0 * card.sel_t
				ci.draw_texture_rect(tex, Rect2((r.size.x - ps) * 0.5, 110 - ps, ps, ps), false)
			else:
				MenuUI.pop_text(ci, Vector2(0, 78), ch.name.left(1), 56, rc, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			ci.draw_rect(Rect2(12, 109, r.size.x - 24, 2), rc)
		var pos := Vector2(LEFT + (slot % cols) * (tw + gap), 222 + (slot / cols) * (th + gap))
		var c := _add_card(pos, Vector2(tw, th), "panel", portrait, true, rc)
		c.plate.param("flood",.36).param("radius",12.)
		c.radius = 12
		c.pop = 1.055
		MenuUI.add_label(c, str(ch.name).get_slice(" ", 0), 21, Vector2(0, 110), Vector2(tw, 29), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, "name", true)
	var stats := _add_card(Vector2(LEFT, 834), Vector2(width, 144), "panel", Callable(), false)
	var bars := MenuUI.Bars.new()
	bars.position = Vector2(30, 10)
	bars.size = Vector2(width - 60, 124)
	stats.add_child(bars)
	# the name plate, big, under the kart
	var plate := MenuUI.Painter.new()
	plate.position = Vector2(1060, 760)
	plate.size = Vector2(760, 210)
	cur.add_child(plate)
	var name_l := MenuUI.add_label(plate, "", 104, Vector2(0, -10), Vector2(760, 130), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
	name_l.pivot_offset = Vector2(60, 70)
	var tag_l := MenuUI.add_label(plate, "", 22, Vector2(4, 150), Vector2(740, 40), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "strong", true)
	_anim["info"] = [name_l, plate, bars]
	sel = order.find(Game.valid_opponent() if rival else Game.player_character)
	on_move = func(slot: int) -> void:
		count.text = "%02d   /   %02d" % [slot + 1, order.size()]
		var cd: Dictionary = Game.CHARACTERS[order[slot]]
		# Every selection enters facing the camera, then slowly rotates for inspection.
		stage.spin = MenuStage.FACE_YAW - 0.32
		var col := MenuUI.racer_color(cd)
		stage.show_racer(cd)
		backdrop.set_accent(col, 1.0)
		var full_name := str(cd.name)
		var fs := 96
		while fs > 36 and MenuUI.text_width(full_name, fs, "display") > 730:
			fs -= 2
		name_l.label_settings = MenuUI.settings(fs, MenuUI.PAPER, "display", true)
		name_l.text = full_name
		tag_l.text = MenuUI.racer_tagline(cd)
		var wname := str(cd.get("weight", "medium"))
		plate.fn = func(ci: CanvasItem, _r: Rect2, _tt: float) -> void:
			# racer-colour slash under the name, and the weight chip
			var nw := MenuUI.text_width(name_l.text, fs, "display")
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-6, 112), Vector2(nw + 40, 112), Vector2(nw + 28, 128), Vector2(-18, 128)]), Color(MenuUI.DEEP, 0.7))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-2, 106), Vector2(nw + 44, 106), Vector2(nw + 32, 122), Vector2(-14, 122)]), col)
			ci.draw_rect(Rect2(4, 108, nw + 30, 2), Color(1, 1, 1, 0.45))
			var s := wname.to_upper() + " WEIGHT"
			var w := MenuUI.text_width(s, 14, "caps") + 30.0
			var bx := Rect2(0, -30, w, 30)
			MenuUI.pill(ci, bx, Color(MenuUI.DEEP, 0.85), Color(0, 0, 0, 0.6))
			MenuUI.text(ci, Vector2(bx.position.x, bx.position.y + 20), s, 14, col.lerp(Color.WHITE, 0.4), HORIZONTAL_ALIGNMENT_CENTER, w, "caps")
		plate.queue_redraw()
		# the name punches in
		name_l.scale = Vector2.ONE * 0.86
		name_l.modulate.a = 0.4
		var tw2 := name_l.create_tween().set_parallel(true)
		tw2.tween_property(name_l, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw2.tween_property(name_l, "modulate:a", 1.0, 0.15)
		bars.set_values(Game.stat_bars(cd), col)
	on_back = func() -> void: _goto("racer" if rival else "class", -1)
	on_accept = func(slot: int, _p: Vector2) -> void:
		var i: int = order[slot]
		if rival:
			Game.duel_opponent = i
			_goto("kart")
			return
		if i != Game.player_character:
			Game.reset_vehicle()
		Game.player_character = i
		Game.save_settings()
		Game.play_sfx("rev", -11.0)
		_goto("rival" if Game.mode == "duel" else "kart")


# ------------------------------------------------------------------ garage

# Display colours in hue order while keeping saved paint IDs stable.
const SWATCHES := [-1, 10, 0, 11, 1, 12, 2, 13, 3, 14, 15, 4, 16, 17, 18, 5, 19, 6, 20, 7, 21, 8, 22, 9, 23]
const SHOP_ROWS := ["Body", "Trim", "Rim colour", "Finish", "Wheel design"]


# Secondary controls don't participate in the main grid's directional focus.
func _garage_control(pos: Vector2, size_px: Vector2, draw: Callable, action: Callable) -> MenuUI.Card:
	var card := _add_card(pos, size_px, "panel", draw, false)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.clicked.connect(func(p: Vector2) -> void:
		if _lock <= 0.0 and not Game.is_transitioning():
			action.call(p))
	return card


const VIEW_ANGLES := [PI - 1.02, PI * .5 - .31, -.31]


func _view_buttons() -> void:
	var draw := func(ci: CanvasItem, _r: Rect2) -> void:
		MenuUI.panel(ci, Rect2(524,20,177,58), MenuUI.TEAL, MenuUI.HAIR, 12)
		MenuUI.text(ci, Vector2(524,57), "V   Studio", 24, MenuUI.INK, HORIZONTAL_ALIGNMENT_CENTER, 177, "strong")
		for j in 3:
			var rect := Rect2(17 + j * 169, 20, 158, 58)
			var on: bool = _anim.get("angle_id", -1) == j
			MenuUI.panel(ci, rect, MenuUI.GOLD if on else MenuUI.INK, MenuUI.HAIR, 12)
			MenuUI.text(ci, rect.position + Vector2(0, 37), ["Front", "Side", "Rear"][j], 24, MenuUI.INK if on else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, "strong")
	_anim.angle_id = 0
	_anim.view_buttons = _garage_control(Vector2(1090, 64), Vector2(718, 98), draw, func(p: Vector2) -> void:
		if p.x >= 518:
			_open_studio()
		else:
			_choose_view(clampi(int((p.x - 11) / 169), 0, 2)))


func _open_studio() -> void:
	_studio_return = screen
	_studio_row = sel
	Game.play_sfx("whoosh", -8.)
	_goto("studio")


func _screen_studio() -> void:
	stage.set_view("studio")
	backdrop.visible = false
	help.visible = false
	_photo = PhotoMode.new()
	cur.add_child(_photo)
	_photo.setup(stage)
	on_accept = func(_i: int, _p: Vector2) -> void:
		if not _photo.capturing:
			_photo.toggle_spin()
	on_back = func() -> void:
		if _photo.capturing:
			return
		_photo.set_process(false)
		stage.zoom = 0.
		stage.camera_lift = 0.
		stage.studio.set_lighting(0)
		help.visible = true
		backdrop.visible = true
		_goto(_studio_return, -1)
		_select(_studio_row)
	_photo.closed.connect(_back)


func _choose_view(index: int) -> void:
	_anim.angle_id = index
	_anim.view_buttons.queue_redraw()
	if index >= 0:
		Game.play_sfx("ui_toggle", -5.0)


func _favorite_controls(refresh: Callable, strip: MenuUI.Card) -> void:
	var id: String = Game.player_cdata().chassis
	var draw := func(ci: CanvasItem, _r: Rect2) -> void:
		var stored: bool = Game.favorites.has(id)
		var matches: bool = stored and Game.favorites[id] == Game.current_look()
		var save_label := "Remove favorite" if matches else ("Update favorite" if stored else "Save favorite")
		var load_label := "Load favorite" if stored and not matches else "Reset to stock"
		var caption := "Saved for this ride" if matches else ("Unsaved changes" if stored else "Save this setup for any driver")
		MenuUI.star(ci, Vector2(25, 26), 13, MenuUI.GOLD if stored else MenuUI.MUTED)
		MenuUI.text(ci, Vector2(50, 34), caption, 21, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
		for j in 2:
			var rect := Rect2(7 + j * 323, 56, 310, 62)
			var active := j == 0 and not matches
			MenuUI.panel(ci, rect, MenuUI.GOLD if active else MenuUI.INK, MenuUI.HAIR, 12)
			MenuUI.panel(ci, Rect2(rect.position + Vector2(14, 13), Vector2(38, 36)), MenuUI.PAPER, MenuUI.HAIR, 7)
			MenuUI.text(ci, rect.position + Vector2(14, 39), "F" if j == 0 else "L", 20, MenuUI.INK, HORIZONTAL_ALIGNMENT_CENTER, 38, "caps")
			MenuUI.text(ci, rect.position + Vector2(54, 40), save_label if j == 0 else load_label, 23, MenuUI.INK if active else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, 250, "strong")
	_anim.favorite_action = func(save: bool) -> void:
		if save:
			Game.toggle_favorite()
		else:
			var saved: Array = Game.favorites.get(id, Game.SIGNATURE)
			Game.apply_look(Game.SIGNATURE if saved == Game.current_look() else saved)
			for row in SHOP_ROWS.size():
				items[row].queue_redraw()
			strip.queue_redraw()
		refresh.call()
		Game.play_sfx("ui_lock", -4.0)
	_anim.favorite_panel = _garage_control(Vector2(1125, 811), Vector2(648, 132), draw, func(p: Vector2) -> void:
		if p.y >= 53:
			_anim.favorite_action.call(p.x < 324))


func _showroom(title: String) -> Callable:
	var cd := Game.player_cdata()
	stage.set_view("garage")
	stage.spin_mode = "inspect"
	_ground("side", MenuUI.racer_color(cd), 1.0)
	_header(str(cd.name) + "   /   Garage", title, MenuUI.GOLD)
	var panel := _add_card(Vector2(1090, 735), Vector2(718, 230), "panel", Callable(), false)
	var model := MenuUI.add_label(panel, "", 42, Vector2(30, 10), Vector2(650, 60), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
	var category := MenuUI.add_label(panel, "", 18, Vector2(300, 15), Vector2(386, 52), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, "caps")
	var bars := MenuUI.Bars.new()
	bars.size = Vector2(656, 139)
	bars.position = Vector2(30, 75)
	panel.add_child(bars)
	bars.visible = screen == "kart"
	return func() -> void:
		var data := Game.player_cdata()
		var ride: Dictionary = Game.CHASSIS[Game.Fleet.index(data.chassis)]
		model.text = ride.name
		category.text = ("%s   /   %s" % [ride.type, ride.weight]).to_upper()
		stage.show_racer(data, screen == "kart")
		var col := MenuUI.racer_color(data)
		backdrop.set_accent(col, 1.0)
		if bars.visible:
			bars.set_values(Game.stat_bars(data), col)
		else:
			_anim.favorite_panel.queue_redraw()


func _screen_kart() -> void:
	var refresh := _showroom("Choose your ride")
	stage.spin = VIEW_ANGLES[0]
	_view_buttons()
	_help([["arrows", "Browse"], ["C", "View"], ["Q / E", "Rotate"], ["Enter", "Paint shop"], ["Esc", "Back"]])
	cols = 5
	sel = Game.Fleet.index(Game.player_cdata().chassis)
	for i in Game.CHASSIS.size():
		var ride: Dictionary = Game.CHASSIS[i]
		var photo: Texture2D = load("res://assets/ui/vehicles/%s.webp" % ride.id)
		var favorite: Array = Game.favorites.get(ride.id, [])
		var tint: Color = {"light":MenuUI.TEAL, "medium":MenuUI.CYAN, "heavy":MenuUI.ORANGE}[ride.weight]
		var draw := func(ci: CanvasItem, r: Rect2) -> void:
			var w := r.size.x
			MenuUI.pill(ci, Rect2(18, 113, w - 36, 7), Color(MenuUI.BLACK, 0.42), Color.TRANSPARENT)
			var reveal := (ci as MenuUI.Card).sel_t
			ci.draw_texture_rect(photo, Rect2(3, 12 - reveal*4., w - 6, 102).grow(reveal*5.), false)
			if not favorite.is_empty():
				ci.draw_circle(Vector2(21, 21), 17, MenuUI.INK, true, -1, true)
				MenuUI.star(ci, Vector2(21, 21), 13, MenuUI.GOLD)
				for channel in 3:
					var idx: int = favorite[channel]
					var p := Vector2(w * .5 + (channel - 1) * 18, 116)
					ci.draw_circle(p, 9, MenuUI.BLACK, true, -1, true)
					if idx >= 0:
						ci.draw_circle(p, 7, Game.PAINTS[idx], true, -1, true)
					else:
						MenuUI.star(ci, p, 6, MenuUI.PAPER)
			MenuUI.text(ci, Vector2(0, 152), ride.name, 23, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, w, "name")
			MenuUI.text(ci, Vector2(0, 179), str(ride.type).to_upper(), 14, tint, HORIZONTAL_ALIGNMENT_CENTER, w, "caps")
		var card := _add_card(Vector2(LEFT + (i % cols) * 190, 230 + (i / cols) * 215), Vector2(174, 197), "panel", draw)
		card.set_accent(tint)
		card.plate.param("flood", 0.19)
		card.pop = 1.035
	var hint := func(ci: CanvasItem, r: Rect2) -> void:
		MenuUI.text(ci, Vector2(28, 52), "WEIGHT", 17, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
		for i in 3:
			var x := 160.0 + i * 148
			ci.draw_circle(Vector2(x, 45), 8, [MenuUI.TEAL, MenuUI.CYAN, MenuUI.ORANGE][i])
			MenuUI.text(ci, Vector2(x + 17, 53), ["Light", "Medium", "Heavy"][i], 22, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
		MenuUI.text(ci, Vector2(0, 53), "Drag to rotate", 21, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 28)
	_add_card(Vector2(LEFT, 878), Vector2(934, 87), "ghost", hint, false)
	# A starred look is local to its vehicle. Keep the previous unsaved
	# combination for unstarred models when browsing across a favorite.
	var draft := Game.current_look()
	if Game.favorites.get(Game.kart_chassis, []) == draft:
		draft = Game.SIGNATURE
	on_move = func(i: int) -> void:
		var id: String = Game.CHASSIS[i].id
		if id != Game.kart_chassis:
			Game.kart_chassis = id
			Game.apply_look(Game.favorites.get(id, draft))
		refresh.call()
	on_back = func() -> void:
		Game.save_settings()
		_goto("rival" if Game.mode == "duel" else "racer", -1)
	on_accept = func(_i: int, _p: Vector2) -> void:
		_goto("paint")


func _shop_index(row: int) -> int:
	match row:
		0: return SWATCHES.find(Game.kart_paint)
		1: return SWATCHES.find(Game.kart_trim)
		2: return SWATCHES.find(Game.kart_rim_color)
		3: return Game.kart_finish
	return Game.kart_rim


func _shop_options(row: int) -> Array:
	if row < 3:
		return SWATCHES
	return Game.Fleet.FINISHES if row == 3 else Game.Fleet.RIM_NAMES


func _draw_shop_row(ci: CanvasItem, r: Rect2, row: int, stock: Array) -> void:
	var index := _shop_index(row)
	var options := _shop_options(row)
	var step := (r.size.x - 34.0) / options.size()
	MenuUI.text(ci, Vector2(26, 42), SHOP_ROWS[row], 29, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, -1, "name")
	if row < 3:
		var label: String = "Signature" if index == 0 else Game.PAINT_NAMES[SWATCHES[index]]
		MenuUI.text(ci, Vector2(0, 41), label, 22, MenuUI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 26, "strong")
	for j in options.size():
		var x := 17.0 + step * (j + 0.5)
		var active := j == index
		if row < 3:
			var col: Color = stock[row] if j == 0 else Game.PAINTS[SWATCHES[j]]
			var p := Vector2(x, 84)
			ci.draw_circle(p, 15, MenuUI.MUTED, true, -1, true)
			ci.draw_circle(p, 14, col, true, -1, true)
			if active:
				ci.draw_circle(p, 17, MenuUI.PAPER, false, 3.0, true)
			if j == 0:
				MenuUI.star(ci, p, 10, MenuUI.INK if col.get_luminance() > 0.45 else MenuUI.PAPER)
		else:
			var rect := Rect2(x - step * 0.5 + 4, 59, step - 8, 46)
			MenuUI.panel(ci, rect, MenuUI.GOLD if active else MenuUI.INK, MenuUI.HAIR, 10)
			MenuUI.text(ci, Vector2(rect.position.x, 90), options[j], 22 if row == 3 else 20, MenuUI.INK if active else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, "strong")


# IDs index the saved palette, in body / trim / rim order.
const PAINT_SETS := [
	["Signature", -1, -1, -1], ["Afterburn", 0, 23, 2], ["Tidal", 4, 8, 19],
	["Sundae", 7, 13, 20], ["Eclipse", 23, 6, 17], ["Daybreak", 2, 19, 8],
	["Icecap", 18, 11, 2], ["Orchard", 15, 13, 22],
]


func _paint_set_index() -> int:
	for i in PAINT_SETS.size():
		var scheme: Array = PAINT_SETS[i]
		if scheme[1] == Game.kart_paint and scheme[2] == Game.kart_trim and scheme[3] == Game.kart_rim_color:
			return i
	return -1


func _paint_sets(stock: Array, refresh: Callable) -> MenuUI.Card:
	var draw := func(ci: CanvasItem, _rect: Rect2) -> void:
		var current := _paint_set_index()
		var label: String = PAINT_SETS[current][0] if current >= 0 else "Custom"
		MenuUI.text(ci, Vector2(23, 35), "PAINT SET", 15, MenuUI.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
		MenuUI.text(ci, Vector2(23, 69), label, 25, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, -1, "name")
		for j in PAINT_SETS.size():
			var center := Vector2(210 + j * 65, 49)
			var edge := MenuUI.GOLD if j == current else MenuUI.MUTED
			ci.draw_circle(center, 26, edge, false, 3.0 if j == current else 1.0, true)
			ci.draw_circle(center, 24, MenuUI.INK, true, -1, true)
			for k in 3:
				var col: Color = stock[k] if j == 0 else Game.PAINTS[PAINT_SETS[j][k + 1]]
				ci.draw_arc(center, 12, TAU * k / 3 - PI * 0.5, TAU * (k + 1) / 3 - PI * 0.5, 20, col, 21, true)
			if j == 0:
				MenuUI.star(ci, center, 12, MenuUI.PAPER)
	var strip := _add_card(Vector2(1090, 64), Vector2(718, 98), "panel", draw, false)
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	strip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var apply_set := func(i: int) -> void:
		var scheme: Array = PAINT_SETS[i]
		Game.kart_paint = scheme[1]
		Game.kart_trim = scheme[2]
		Game.kart_rim_color = scheme[3]
		for row in 3:
			items[row].queue_redraw()
		strip.queue_redraw()
		refresh.call()
		Game.play_sfx("ui_paint", -4.0)
		_flecks(strip.position + Vector2(210 + i * 65,49), Game.player_cdata().kart)
	_anim["cycle_set"] = func() -> void:
		apply_set.call((_paint_set_index() + 1) % PAINT_SETS.size())
	strip.clicked.connect(func(p: Vector2) -> void:
		if screen == "paint" and _lock <= 0.0 and not Game.is_transitioning():
			if p.x < 178:
				_anim.cycle_set.call()
			else:
				apply_set.call(clampi(int((p.x - 178) / 65), 0, PAINT_SETS.size() - 1)))
	return strip


func _screen_paint() -> void:
	var refresh := _showroom("Paint shop")
	var studio_label := func(ci: CanvasItem, r: Rect2) -> void:
		MenuUI.text(ci, Vector2(0,43), "V   Studio", 24, MenuUI.TEAL, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, "strong")
	_garage_control(Vector2(836,104), Vector2(210,68), studio_label, func(_p: Vector2) -> void: _open_studio())
	_help([["arrows", "Customize"], ["R", "Paint set"], ["Q / E", "Rotate"], ["Enter", "Next"], ["Esc", "Garage"]])
	var own: Dictionary = Game.CHARACTERS[Game.player_character]
	var design := KartModel.design(own.name)
	var stock := [own.kart, design.second, design.rim_col]
	var strip := _paint_sets(stock, refresh)
	_favorite_controls(refresh, strip)
	for row in SHOP_ROWS.size():
		var card := _add_card(Vector2(LEFT, 226 + row * 133), Vector2(934, 118), "panel", _draw_shop_row.bind(row, stock))
		card.plate.param("flood", 0.08)
		card.pop = 1.012
	var fixed := Game.fixed_course() >= 0
	var confirm := func(ci: CanvasItem, r: Rect2) -> void:
		MenuUI.text(ci, Vector2(0, 51), ("Start   ›" if fixed else "Choose course   ›"), 32, MenuUI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, "display")
	_add_card(Vector2(LEFT, 893), Vector2(934, 72), "primary", confirm).pop = 1.012
	refresh.call()
	var choose := func(row: int, index: int) -> void:
		match row:
			0: Game.kart_paint = SWATCHES[index]
			1: Game.kart_trim = SWATCHES[index]
			2: Game.kart_rim_color = SWATCHES[index]
			3: Game.kart_finish = index
			4: Game.kart_rim = index
		items[row].queue_redraw()
		strip.queue_redraw()
		refresh.call()
		var step: float = (items[row].size.x - 34.) / _shop_options(row).size()
		var tint: Color = Game.player_cdata().kart
		if row < 3:
			tint = stock[row] if index == 0 else Game.PAINTS[SWATCHES[index]]
		_flecks(items[row].home + Vector2(17 + step * (index+.5),84),tint)
		Game.play_sfx("ui_paint" if row < 3 else "ui_lock", -7., .96 + .02 * (index % 5))
	on_side = func(d: int) -> void:
		if sel < SHOP_ROWS.size():
			choose.call(sel, wrapi(_shop_index(sel) + d, 0, _shop_options(sel).size()))
	on_back = func() -> void:
		Game.save_settings()
		_goto("kart", -1)
	on_accept = func(row: int, p: Vector2) -> void:
		if row == SHOP_ROWS.size():
			Game.save_settings()
			Game.play_sfx("rev", -6.0, 1.1)
			if fixed:
				# Elimination and Free Drive have one course each: straight to the start
				Game.track_index = Game.fixed_course()
				Game.start_race()
			else:
				_goto("track")
		elif p.x < 0:
			_select(row + 1)
		elif p.y >= 54:
			var n := _shop_options(row).size()
			choose.call(row, clampi(int((p.x - 17) * n / (items[row].size.x - 34)), 0, n - 1))


# ------------------------------------------------------------------ track select

func _course_help() -> void:
	var action := "Start the cup" if Game.mode == "gp" else "Race"
	if _poster:
		_help([["arrows", "Browse"], ["Enter", action, _accept], ["Esc", "Back"]])
	else:
		_help([["arrows", "Move"], ["V", "Preview", _toggle_preview], ["Enter", action], ["Esc", "Back"]])


func _toggle_preview() -> void:
	if screen != "track" or _lock > 0. or Game.is_transitioning():
		return
	if _poster:
		_close_preview()
		Game.play_sfx("menu_back", -6.)
		return
	_poster = CoursePoster.new()
	_poster.browse.connect(_browse_preview)
	frame.add_child(_poster)
	frame.move_child(_poster, help.get_index())
	cur.hide()
	_refresh_preview()
	_course_help()
	MenuUI.ui_sfx("ui_whoosh", -15.)
	_poster.modulate.a = 0.
	_poster.create_tween().tween_property(_poster, "modulate:a", 1., .2)


func _close_preview() -> void:
	_poster.hide()
	_poster.queue_free()
	_poster = null
	cur.show()
	_course_help()


func _browse_preview(step: int) -> void:
	if not _poster or Game.is_transitioning():
		return
	_select(wrapi(sel + step, 0, items.size()))
	_refresh_preview()
	Game.play_sfx("menu_move", -8.)


func _refresh_preview() -> void:
	var data := Game.race_card()
	if Game.mode == "gp":
		# Inspect any round without changing the cup's starting track or standings.
		var tracks := Game.cup_tracks(Game.cup_of(Game.track_index))
		data.track = tracks[sel]
		data.title = Game.TRACK_NAMES[data.track]
		data.mode = "Grand Prix   /   Race %d of %d" % [sel + 1, tracks.size()]
	_poster.setup(data, true)


func _course_line(i: int) -> String:
	if i == Game.FREE_DRIVE_TRACK:
		return "Free exploration   /   12 stars"
	if i == Game.STARWAY_TRACK and Game.mode == "single":
		return "1 lap   /   24 racers   →   16   →   8"
	var details := PackedStringArray([MenuUI.track_km(i)])
	var labels := {"jump":"Jump", "dive":"Dive", "glide":"Glide", "cannon":"Cannon"}
	for span in Game.track_def(i).get("crossings", []):
		var label: String = labels[span[0]]
		if label not in details:
			details.append(label)
	if details.size() == 1:
		details.append("Classic circuit")
	return "   /   ".join(details)


func _screen_track() -> void:
	var gp := Game.mode == "gp"
	var page := Game.cup_of(Game.track_index)
	var ids: Array = Game.cup_tracks(page)
	if Game.track_index not in ids:
		Game.track_index = ids[0]
	stage.set_view("sky")
	_ground("full", MenuUI.track_color(Game.track_index))
	var context: String = Game.MODE_NAMES[Game.mode] + "  ·  " + Game.SPEED_CLASSES[Game.speed_class]["name"]
	if Game.mode == "duel":
		context += "  ·  vs " + str(Game.CHARACTERS[Game.valid_opponent()].name)
	if gp:
		context += "  ·  %d races" % ids.size()
	else:
		var display_laps := 1 if Game.mode == "sprint" else Game.laps
		context += "  ·  %d lap%s" % [display_laps, "" if display_laps == 1 else "s"]
	_header(context, "Choose a cup" if gp else "Choose a track")
	_course_help()
	# Fill the page with two or three full-height covers for the shorter cups.
	var tall := ids.size() <= 3
	cols = ids.size() if tall else 2
	_cup_pager(page)
	var gap := 32.0
	var cw := (1688.0 - gap * (cols - 1)) / cols
	var ch := 748.0 if tall else 358.0
	var x0 := (W - 1688.0) * 0.5
	var arts: Array = []
	for slot in ids.size():
		var i: int = ids[slot]
		var acc := MenuUI.track_color(i)
		var c := _add_card(Vector2(x0 + (slot % cols) * (cw + gap), 224 + (slot / cols) * (ch + gap)), Vector2(cw, ch), "art", Callable(), true, acc)
		c.pop = 1.035
		var clip := MenuUI.Clip.new()
		clip.size = c.size
		c.add_child(clip)
		var art := MenuUI.Painter.new()
		art.size = clip.size
		var still := MenuUI.track_still(i)
		art.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
			var zoom := 1.0 + 0.05 * c.sel_t
			if still:
				# Keep the palace and the ringed planet in frame on portrait cards.
				var pan := 0.15 * c.sel_t
				if tall:
					if i == Game.STARWAY_TRACK:
						pan -= 0.65
					elif i == 31:
						pan += 0.51
				MenuUI.draw_cover(ci, still, r, zoom, Vector2(pan, 0.0), Color.WHITE.darkened(0.17 * (1.0 - c.sel_t)))
			else:
				# no still rendered for this course yet: a wash of its colour behind a large course map
				var lit := 0.55 + 0.25 * c.sel_t
				ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(r.size.x, 0), r.size, Vector2(0, r.size.y)]),
					PackedColorArray([acc.darkened(1.0 - lit * 0.6), acc.darkened(1.0 - lit * 0.35), MenuUI.NIGHT, MenuUI.NIGHT.lerp(acc, 0.2)]))
				var big := Rect2(r.size.x * 0.3, -r.size.y * 0.05, r.size.y * 1.05, r.size.y * 1.05)
				MenuUI.draw_minimap(ci, big, i, Color(acc.lerp(Color.WHITE, 0.3), 0.28 + 0.2 * c.sel_t), 9.0)
			# night rising from the bottom for the name, then a slanted band of the track's colour
			ci.draw_polygon(PackedVector2Array([Vector2(0, r.size.y - 172.0), Vector2(r.size.x, r.size.y - 172.0), Vector2(r.size.x, r.size.y), Vector2(0, r.size.y)]),
				PackedColorArray([Color(MenuUI.NIGHT, 0.0), Color(MenuUI.NIGHT, 0.0), Color(MenuUI.NIGHT, 0.9), Color(MenuUI.NIGHT, 0.9)]))
			var by := r.size.y - 9.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, by), Vector2(r.size.x * (0.45 + 0.55 * c.sel_t), by), Vector2(r.size.x * (0.45 + 0.55 * c.sel_t) - 14, r.size.y), Vector2(0, r.size.y)]), acc)
			ci.draw_rect(Rect2(0, by, r.size.x * (0.45 + 0.55 * c.sel_t) - 4, 2), Color(1, 1, 1, 0.5))
			# a small course map on the dark band, beside the name, brighter when chosen
			var m := 84.0
			MenuUI.draw_minimap(ci, Rect2(Vector2(r.size.x - m - 30, r.size.y - m - 30), Vector2.ONE * m), i, Color(acc.lerp(Color.WHITE, .5), .55 + .45 * c.sel_t), 3.)
		clip.add_child(art)
		arts.append(art)
		var title: String = Game.TRACK_NAMES[i]
		var fs := 52
		while fs > 32 and MenuUI.text_width(title, fs, "display") > cw - 180:
			fs -= 2
		MenuUI.add_label(c, title, fs, Vector2(28, ch - 127), Vector2(cw-170, 70), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "display", true)
		var details := _course_line(i)
		MenuUI.add_label(c, details, 22, Vector2(30, ch - 63), Vector2(cw-170, 42), Color(MenuUI.PAPER, .72), HORIZONTAL_ALIGNMENT_LEFT, "strong", true)
		var best := Game.get_best_time(i)
		var lap := Game.get_best_lap(i) if Game.mode == "time_trial" else 0.
		if not gp and (best > 0. or lap > 0.):
			var records := PackedStringArray()
			if best > 0.: records.append("BEST  " + Game.format_time(best))
			if lap > 0.: records.append("LAP  " + Game.format_time(lap))
			MenuUI.add_label(c, "\n".join(records), 19, Vector2(cw-246,24),Vector2(214,65),MenuUI.PAPER,HORIZONTAL_ALIGNMENT_RIGHT,"num",true)
	sel = maxi(0, ids.find(Game.track_index))
	on_move = func(slot: int) -> void:
		backdrop.set_accent(MenuUI.track_color(ids[slot]))
		if not gp:
			Game.track_index = ids[slot]
		for a in arts:
			(a as MenuUI.Painter).animate(0.5)
	on_page = func(d: int) -> void:
		var np := wrapi(page + d, 0, Game.CUPS.size())
		var nids: Array = Game.cup_tracks(np)
		# keep the row, come in from the side the player moved toward
		var next_cols := 3 if nids.size() == 3 else 2
		var row := mini(sel / cols, (nids.size() - 1) / next_cols)
		Game.track_index = nids[row * next_cols + (0 if d > 0 else next_cols - 1)]
		Game.play_sfx("menu_move", -8.0)
		_goto("track", signi(d))
	on_back = func() -> void: _goto("paint", -1)
	on_accept = func(slot: int, _p: Vector2) -> void:
		Game.save_settings()
		if gp:
			Game.start_cup(page)
		else:
			Game.track_index = ids[slot]
		# A cup always starts on its first round, even when inspecting a later one.
		var same_course := _poster != null and _poster.course == Game.track_index
		Game.start_race(_poster.elapsed if same_course else -1.)


## Cup name and numbered tabs above the track grid, and arrows at its sides that turn the page.
func _cup_pager(page: int) -> void:
	var n := Game.CUPS.size()
	var acc := MenuUI.track_color(int(Game.CUPS[page]["tracks"][0]))
	var lab := Game.cup_name(page).to_upper()
	var p := MenuUI.Painter.new()
	p.position = Vector2(W - LEFT - 520, 102)
	p.size = Vector2(520, 60)
	p.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
		MenuUI.text(ci, Vector2(0, 30), lab, 32, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, "caps")
		# one dot per cup, the current one a longer gold pill
		var x := r.size.x
		for k in range(n - 1, -1, -1):
			var on := k == page
			var w := 34.0 if on else 12.0
			x -= w
			MenuUI.pill(ci, Rect2(x, 58, w, 12), MenuUI.GOLD if on else Color(MenuUI.PAPER, .3))
			x -= 10.0
	p.size.y = 92.
	cur.add_child(p)
	var dot_x := p.size.x
	var dot_at := {}
	for k in range(n - 1, -1, -1):
		var w := 34.0 if k == page else 12.0
		dot_x -= w
		dot_at[k] = dot_x + w * 0.5
		dot_x -= 10.0
	for k in n:
		if k == page: continue
		var hit := Control.new()
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.position = p.position + Vector2(float(dot_at[k]) - 11., 48)
		hit.size = Vector2(22,32)
		var page_step := k - page
		hit.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _lock <= 0.0:
				on_page.call(page_step))
		cur.add_child(hit)
	for d in [-1, 1]:
		var b := MenuUI.Painter.new()
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.size = Vector2(72, 140)
		b.position = Vector2(22.0 if d < 0 else W - 94.0, 234 + 384 - 70)
		var dd: int = d
		b.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
			var c := r.get_center()
			MenuUI.chevron(ci, c, 16.0, float(dd), Color(MenuUI.PAPER, 0.55), 5.0)
		b.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and on_page.is_valid() and _lock <= 0.0:
				on_page.call(dd))
		cur.add_child(b)


# ------------------------------------------------------------------ Grand Prix standings

func _screen_standings() -> void:
	stage.set_view("sky")
	_ground("full", MenuUI.GOLD)
	var last := Game.cup_is_last_race()
	_header("%s  ·  after race %d of %d  ·  %s" % [Game.cup_name(), Game.cup_race + 1, Game.cup_size(), Game.TRACK_NAMES[Game.track_index]], "Standings")
	_help([["arrows", "Move"], ["Enter", "Select"]])
	var n := Game.cup_order(Game.cup_prev).size()
	var rh := minf(76.0, 620.0 / n)
	var pw := 1160.0
	var panel := _add_card(Vector2((W - pw) * 0.5, 226), Vector2(pw, rh * n + 28), "panel", Callable(), false)
	var order: Array = Game.cup_order(Game.cup_prev)
	var rows: Array = []
	for slot in order.size():
		var ci: int = order[slot]
		var ch: Dictionary = Game.CHARACTERS[ci]
		var is_p := ci == Game.player_character
		var rc := MenuUI.racer_color(ch)
		var row := MenuUI.Painter.new()
		row.position = Vector2(14, 14 + slot * rh)
		row.size = Vector2(pw - 28, rh)
		var rd := {"ci": ci, "node": row, "slot": slot, "player": is_p, "drawn": -1}
		row.fn = func(c: CanvasItem, r: Rect2, _tt: float) -> void:
			var s: int = rd["slot"]
			rd["drawn"] = s
			if rd["player"]:
				c.draw_style_box(MenuUI.box(Color(MenuUI.GOLD, 0.2), 12, Color(MenuUI.GOLD, 0.8), 2), r.grow(-3))
			elif s % 2 == 0:
				c.draw_style_box(MenuUI.box(Color(1, 1, 1, 0.035), 10), r.grow(-3))
			var pc: Color = MenuUI.PLACE_COLS[s] if s < 3 else Color(0.36, 0.38, 0.62)
			var bc := Vector2(52, r.size.y * 0.5)
			var br := r.size.y * 0.38
			c.draw_circle(bc + Vector2(0, 3), br, Color(MenuUI.DEEP, 0.6))
			c.draw_circle(bc, br, pc)
			c.draw_arc(bc, br - 2.5, PI * 1.1, PI * 1.9, 14, Color(1, 1, 1, 0.5), 2.0, true)
			MenuUI.text(c, bc + Vector2(-br, br * 0.48), str(s + 1), int(br * 1.25), MenuUI.DEEP if s < 3 else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, br * 2.0, "place")
			var tex: Texture2D = MenuUI.portraits.get(ci)
			var ps := r.size.y - 8.0
			c.draw_circle(Vector2(118 + ps * 0.5, r.size.y * 0.5), ps * 0.44, Color(rc, 0.35))
			if tex:
				c.draw_texture_rect(tex, Rect2(118, 2, ps, ps), false)
			else:
				c.draw_circle(Vector2(118 + ps * 0.5, r.size.y * 0.5), ps * 0.3, rc)
			c.draw_rect(Rect2(118 + ps + 14, r.size.y * 0.5 - 14, 5, 28), rc)
		panel.add_child(row)
		MenuUI.add_label(row, str(ch.get("name", "")) + ("  ·  YOU" if is_p else ""), 30, Vector2(220, 0), Vector2(500, rh), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "name", true)
		var pts := MenuUI.add_label(row, "+%d" % Game.cup_last[ci], 24, Vector2(720, 0), Vector2(150, rh), MenuUI.POSITIVE, HORIZONTAL_ALIGNMENT_RIGHT, "place", true)
		pts.modulate.a = 0.0
		var total := MenuUI.add_label(row, str(Game.cup_prev[ci]), 38, Vector2(890, 0), Vector2(200, rh), MenuUI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, "place", true)
		total.pivot_offset = Vector2(200, rh * 0.5)
		rd["pts"] = pts
		rd["total"] = total
		rd["shown"] = Game.cup_prev[ci]
		rows.append(rd)
	_anim["rows"] = rows
	_anim["rh"] = rh
	_anim["phase"] = 0
	_anim["tick"] = 0.0
	cols = 2 if not last else 1
	var labels := ["Next race", "Quit cup"] if not last else ["Trophy ceremony"]
	var bw := 380.0
	var x0 := W * 0.5 - (labels.size() * bw + (labels.size() - 1) * 28.0) * 0.5
	for i in labels.size():
		var b := _add_card(Vector2(x0 + i * (bw + 28.0), 930), Vector2(bw, 76), "primary" if i == 0 else "ghost", Callable(), true, MenuUI.GOLD if i == 0 else MenuUI.CYAN)
		MenuUI.add_label(b, labels[i], 30, Vector2.ZERO, b.size, MenuUI.DEEP if i == 0 else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, "display", i != 0)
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
			pl.modulate.a = move_toward(pl.modulate.a, 1.0, dt * 3.0)
	var k := MenuUI.ease_io((st - 1.0) / 1.3)
	for rd in rows:
		var ci: int = rd["ci"]
		var v := roundi(lerpf(Game.cup_prev[ci], Game.cup_points[ci], k))
		if v != int(rd["shown"]):
			rd["shown"] = v
			var tl: Label = rd["total"]
			tl.text = str(v)
			tl.scale = Vector2.ONE * 1.12
		var tl2: Label = rd["total"]
		if tl2.scale.x > 1.0:
			tl2.scale = Vector2.ONE * move_toward(tl2.scale.x, 1.0, dt * 1.2)
	if k > 0.0 and k < 1.0:
		_anim["tick"] = float(_anim["tick"]) - dt
		if _anim["tick"] <= 0.0:
			_anim["tick"] = 0.1
			Game.play_sfx("tick", -16.0, 1.3)
	if st > 2.5 and int(_anim["phase"]) == 0:
		_anim["phase"] = 1
		var order: Array = Game.cup_order(Game.cup_points)
		var moved := false
		var rh: float = _anim.get("rh", 76.0)
		for rd in rows:
			var ns := order.find(rd["ci"])
			if ns != rd["slot"]:
				moved = true
			rd["slot"] = ns
			var node: MenuUI.Painter = rd["node"]
			node.queue_redraw()
			var tw := node.create_tween()
			tw.tween_property(node, "position:y", 14.0 + ns * rh, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if moved:
			Game.play_sfx("menu_move", -8.0, 0.9)


# ------------------------------------------------------------------ trophy podium

func _screen_podium() -> void:
	stage.set_view("podium")
	_ground("podium", MenuUI.GOLD)
	var order: Array = Game.cup_order(Game.cup_points)
	var cds: Array = []
	for i in 3:
		var ci: int = order[i]
		cds.append(Game.player_cdata() if ci == Game.player_character else Game.CHARACTERS[ci])
	stage.show_podium(cds)
	_help([["Enter", "Continue"]])
	var head := MenuUI.Painter.new()
	head.size = Vector2(W, 220)
	head.fn = func(ci: CanvasItem, _r: Rect2, _tt: float) -> void:
		var cw := MenuUI.text_width("GRAND PRIX", 18, "caps") + 40.0
		MenuUI.pill(ci, Rect2((W - cw) * 0.5, 26, cw, 36), MenuUI.GOLD, MenuUI.GOLD_DEEP.darkened(0.3))
		MenuUI.text(ci, Vector2((W - cw) * 0.5, 51), "GRAND PRIX", 18, MenuUI.DEEP, HORIZONTAL_ALIGNMENT_CENTER, cw, "caps")
		MenuUI.pop_text(ci, Vector2(0, 146), "Cup champions!", 78, MenuUI.GOLD.lerp(Color.WHITE, 0.35), HORIZONTAL_ALIGNMENT_CENTER, W)
		MenuUI.star(ci, Vector2(W * 0.5 - 350, 112), 18.0, MenuUI.GOLD)
		MenuUI.star(ci, Vector2(W * 0.5 + 350, 112), 18.0, MenuUI.GOLD)
	head.pivot_offset = Vector2(W * 0.5, 110)
	cur.add_child(head)
	_anim["title"] = head
	var tags: Array = []
	for i in 3:
		var ci: int = order[i]
		var tag := MenuUI.Card.new()
		tag.interactive = false
		tag.size = Vector2(270, 90)
		tag.tab = 8.0
		tag.accent = MenuUI.PLACE_COLS[i]
		cur.add_child(tag)
		tag.intro(0.9 + i * 0.3)
		MenuUI.add_label(tag, str(Game.CHARACTERS[ci].name).get_slice(" ", 0), 30, Vector2(10, 4), Vector2(260, 48), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, "name", true)
		MenuUI.add_label(tag, "%s  ·  %d PTS" % [Game.ordinal(i + 1).to_upper(), Game.cup_points[ci]], 15, Vector2(10, 50), Vector2(260, 28), MenuUI.PLACE_COLS[i], HORIZONTAL_ALIGNMENT_CENTER, "caps", true)
		tags.append(tag)
	_anim["tags"] = tags
	var place := order.find(Game.player_character) + 1
	var msg := "You won the cup!" if place == 1 else ("You finished %s overall" % Game.ordinal(place))
	var pc: Color = MenuUI.PLACE_COLS[place - 1] if place <= 3 else MenuUI.CYAN
	var res_draw := func(c: CanvasItem, r: Rect2) -> void:
		MenuUI.badge(c, "gp", Vector2(46, r.size.y * 0.5), 26.0, pc, 1.0)
	var res := _add_card(Vector2(W * 0.5 - 580, 922), Vector2(720, 84), "panel", res_draw, false, pc)
	res.tab = 0.0
	MenuUI.add_label(res, msg + "  ·  %d pts" % Game.cup_points[Game.player_character], 28, Vector2(88, 0), Vector2(620, 84), MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, "name", true)
	res.intro(1.8)
	var cont := _add_card(Vector2(W * 0.5 + 168, 922), Vector2(412, 84), "primary")
	MenuUI.add_label(cont, "Continue", 34, Vector2.ZERO, cont.size, MenuUI.DEEP, HORIZONTAL_ALIGNMENT_CENTER, "display")
	confetti.burst(110)
	Game.play_sfx("finish", -4.0)
	on_accept = func(_i: int, _p: Vector2) -> void:
		Game.mode = "single"
		_goto("main", -1)


func _anim_podium(_dt: float) -> void:
	var head: Control = _anim.get("title")
	if head:
		var k := MenuUI.ease_back((_screen_t - 0.2) / 0.7, 1.6)
		head.modulate.a = clampf((_screen_t - 0.2) / 0.3, 0.0, 1.0)
		head.scale = Vector2.ONE * lerpf(0.7, 1.0, k)
	var tags: Array = _anim.get("tags", [])
	for i in tags.size():
		var tag: Control = tags[i]
		var p := stage.camera.unproject_position(stage.step_top(i))
		var np := p - Vector2(135, 85) - frame.position
		(tag as MenuUI.Card).home = np
		if (tag as MenuUI.Card)._intro >= 1.0:
			tag.position = np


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
	var seq := [["title", "01_title", 3.2], ["main", "02_main", 1.6], ["options", "03_options", 1.4],
		["class", "04_class", 1.6], ["racer", "05_racer", 1.8], ["kart", "06_kart", 1.8], ["track", "07_track", 1.8]]
	var only: PackedStringArray = OS.get_environment("MENU_SHOTS_ONLY").split(",", false)
	for s in seq:
		if not only.is_empty() and not only.has(s[0]):
			continue
		if s[0] == "class":
			Game.mode = "single"
		if s[0] == "racer":
			Game.player_character = 3
		if s[0] == "kart":
			Game.kart_chassis = "light"
			Game.kart_paint = 5
		if s[0] != "title":
			_goto(s[0])
		await _snap_and_settle(s[2])
		await _shot(s[1])
		if s[0] == "main":
			# the Arcade tab
			_main_page = 1
			_main_sel = 0
			_goto("main")
			await _snap_and_settle(1.6)
			await _shot("02b_main_arcade")
			_main_page = 0
		if s[0] == "title":
			# the same title a minute on, once the light has turned to twilight
			stage.dusk = 0.9
			await _snap_and_settle(1.0)
			await _shot("01b_title_dusk")
			stage.dusk = 0.2
		if s[0] == "track":
			# a page of the Horizons courses, and the cup choice in Grand Prix
			Game.track_index = 9
			_goto("track")
			await _snap_and_settle(1.8)
			await _shot("07b_track_page")
			Game.mode = "gp"
			_goto("track")
			await _snap_and_settle(1.8)
			await _shot("07c_track_gp")
			Game.mode = "single"
			Game.track_index = 0
	if not only.is_empty():
		Game.request_quit()
		return
	Game.preview_card(true)
	await _snap_and_settle(1.2)
	await _shot("08_loading")
	Game.preview_card(false)
	# a made-up cup: two races in for the standings, all four for the podium
	Game.start_cup()
	var fake := _fake_orders()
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
	confetti.clear()
	cur.visible = false
	for m in ["single", "gp"]:
		Game.mode = m
		Game.cup_applied = true
		var hud := HUD.new()
		add_child(hud)
		var rows: Array = []
		for p in fake[3].size():
			var ci: int = fake[3][p]
			rows.append({"place": p + 1, "name": Game.CHARACTERS[ci]["name"], "time": 92.5 + p * 1.7, "player": ci == Game.player_character,
				"done": p < 6, "color": Game.player_cdata()["kart"] if ci == Game.player_character else Game.CHARACTERS[ci]["kart"]})
		hud.show_results(rows, fake[3].find(Game.player_character) + 1, m == "single")
		await _snap_and_settle(1.2)
		await _shot("12_results_" + m)
		hud.queue_free()
	print("[menu-shots] done")
	Game.request_quit()


## Four made-up finishing orders that work for any number of racers.
func _fake_orders() -> Array:
	var base := [[3, 1, 0, 5, 2, 7, 6, 4], [1, 3, 5, 0, 2, 4, 7, 6], [0, 1, 3, 2, 6, 5, 4, 7], [1, 0, 2, 3, 5, 7, 6, 4]]
	var n := Game.CHARACTERS.size()
	var out: Array = []
	for b in base:
		var o: Array = []
		for v in b:
			if v < n:
				o.append(v)
		for v in n:
			if not o.has(v):
				o.append(v)
		out.append(o)
	return out


func _fake_cup_race(finish: Array) -> void:
	Game.cup_applied = false
	var rows: Array = []
	for p in finish.size():
		rows.append({"place": p + 1, "name": Game.CHARACTERS[finish[p]]["name"]})
	Game.cup_apply_results(rows)


func _snap_and_settle(secs: float) -> void:
	await get_tree().process_frame
	var v: Dictionary = {"title": "title", "main": "side", "options": "side", "class": "sky", "racer": "side", "kart": "garage", "paint": "garage", "studio": "studio", "track": "sky", "standings": "sky", "podium": "podium"}
	stage.set_view(v.get(screen, "side"), true)
	# both clocks: on a slow software renderer the engine caps each frame's step, so
	# game time (what the tweens run on) can lag far behind the wall clock
	var t0 := Time.get_ticks_msec()
	var gt := 0.0
	var frames := 0
	while frames < 6 or gt < secs or (Time.get_ticks_msec() - t0) < secs * 1000.0:
		await get_tree().process_frame
		gt += get_process_delta_time()
		frames += 1
