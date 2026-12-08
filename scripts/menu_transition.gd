class_name MenuTransition
extends Control
## Full-screen "swoosh" wipe used between scenes (menu <-> race), plus the
## "get ready" track card shown while a race is being built behind it.
## Lives in a CanvasLayer owned by the Game autoload.

const SLANT := 380.0
const LEADS := [170.0, 90.0, 0.0]   # gold, orange and navy bands

var cover := 0.0   # 0 = open, 1 = fully covered (bands sweep in from the right)
var leave := 0.0   # 0..1 bands sweep out to the left
var card_a := 0.0
var card: Dictionary = {}
var busy := false
var _t := 0.0
var _card_root: Control
var _art: MenuUI.Painter
var _mode_l: Label
var _title_l: Label
var _ready_l: Label
var _map: MenuUI.Painter
var _tip_l: Label
var _spin: MenuUI.Painter

const TIPS := [
	"Hit the gas just as the 1 appears for a rocket start!",
	"Hold a drift through a corner: the sparks change colour as your mini-turbo charges.",
	"Item boxes hold Zap Rockets, Goo Blobs, Turbo Jellies and Bubble Shields.",
	"Grass and sand slow you down, so cut corners with care.",
	"Light racers get going quickly. Heavy racers have the highest top speed.",
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_card_root = Control.new()
	_card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_root.size = Vector2(1240, 600)
	add_child(_card_root)
	var frame := MenuUI.Painter.new()
	frame.size = _card_root.size
	frame.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
		MenuUI.draw_gloss(ci, r, MenuUI.NAVY, 34.0, Color.WHITE, 6.0, 0.6)
	_card_root.add_child(frame)
	var clip := MenuUI.Clip.new()
	clip.radius = 26.0
	clip.position = Vector2(12, 12)
	clip.size = _card_root.size - Vector2(24, 24)
	_card_root.add_child(clip)
	_art = MenuUI.Painter.new()
	_art.size = clip.size
	_art.fn = func(ci: CanvasItem, r: Rect2, tt: float) -> void:
		if card.has("track"):
			MenuUI.draw_track_art(ci, r, int(card["track"]), tt)
		# dark band for the text
		ci.draw_polygon(PackedVector2Array([Vector2(0, r.size.y - 236), Vector2(r.size.x, r.size.y - 236), Vector2(r.size.x, r.size.y), Vector2(0, r.size.y)]),
			PackedColorArray([Color(0.05, 0.09, 0.3, 0.9), Color(0.05, 0.09, 0.3, 0.75), Color(0.02, 0.03, 0.12, 0.85), Color(0.02, 0.03, 0.12, 0.95)]))
		ci.draw_rect(Rect2(0, r.size.y - 236, r.size.x, 6), MenuUI.GOLD)
	clip.add_child(_art)
	_map = MenuUI.Painter.new()
	_map.position = Vector2(_card_root.size.x - 300, 36)
	_map.size = Vector2(250, 250)
	_map.fn = func(ci: CanvasItem, r: Rect2, _tt: float) -> void:
		if not card.has("track"):
			return
		ci.draw_style_box(MenuUI.sbox(Color(0.02, 0.03, 0.12, 0.55), 24), r)
		MenuUI.draw_minimap(ci, r.grow(-26), int(card["track"]), Color.WHITE, 6.0)
	_card_root.add_child(_map)
	_mode_l = MenuUI.add_label(_card_root, "", 38, Vector2(56, 360), Vector2(1100, 54), MenuUI.GOLD)
	_title_l = MenuUI.add_label(_card_root, "", 104, Vector2(50, 400), Vector2(1100, 130), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 16)
	_ready_l = MenuUI.add_label(_card_root, "GET READY!", 46, Vector2(56, 520), Vector2(600, 60), Color(0.6, 1.0, 0.75))
	_ready_l.pivot_offset = Vector2(0, 30)
	_tip_l = MenuUI.add_label(_card_root, "", 24, Vector2(440, 518), Vector2(744, 68), Color(0.85, 0.92, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 6, true)
	_tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# a spinning tyre while the track builds
	_spin = MenuUI.Painter.new()
	_spin.position = Vector2.ZERO
	_spin.size = Vector2(1, 1)
	_spin.fn = func(ci: CanvasItem, _r: Rect2, tt: float) -> void:
		var c := Vector2(392, 551)
		var a := tt * 7.0
		ci.draw_circle(c, 26, MenuUI.INK)
		ci.draw_circle(c, 21, Color(0.16, 0.17, 0.24))
		for k in 8:
			var d := Vector2(cos(a + k * TAU / 8.0), sin(a + k * TAU / 8.0))
			ci.draw_line(c + d * 13.0, c + d * 22.0, Color(0.36, 0.38, 0.5), 5.0, true)
		ci.draw_circle(c, 10, MenuUI.GOLD)
		ci.draw_circle(c, 4, MenuUI.INK)
	_card_root.add_child(_spin)
	_card_root.modulate.a = 0.0


func is_busy() -> bool:
	return busy


## Sweep the bands in. card: {} for a plain wipe, or {"track", "title", "mode"} for the race card.
func play_cover(c: Dictionary = {}) -> void:
	busy = true
	card = c
	_set_card_text()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	Game.play_sfx("whoosh", -5.0, 0.9)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "cover", 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if not card.is_empty():
		tw.tween_callback(Game.play_sfx.bind("menu_select", -8.0, 0.8))
		tw.tween_property(self, "card_a", 1.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await tw.finished


func play_uncover() -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	if card_a > 0.0:
		tw.tween_property(self, "card_a", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(Game.play_sfx.bind("whoosh", -7.0, 1.15))
	tw.tween_property(self, "leave", 1.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover = 0.0
	leave = 0.0
	busy = false


## Show the race card instantly (screenshots).
func show_now(c: Dictionary) -> void:
	card = c
	_set_card_text()
	visible = true
	cover = 1.0
	leave = 0.0
	card_a = 1.0


func hide_now() -> void:
	visible = false
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	busy = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _set_card_text() -> void:
	_mode_l.text = str(card.get("mode", ""))
	_title_l.text = str(card.get("title", ""))
	_tip_l.text = "TIP  ·  " + TIPS[(int(card.get("track", 0)) + Time.get_ticks_msec() / 1000) % TIPS.size()] if card.has("track") else ""


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	var sz := size
	_card_root.position = (sz - _card_root.size) * 0.5
	_card_root.pivot_offset = _card_root.size * 0.5
	_card_root.modulate.a = clampf(card_a, 0.0, 1.0)
	_card_root.scale = Vector2.ONE * lerpf(0.8, 1.0, card_a)
	_card_root.rotation = deg_to_rad(-1.5) * card_a
	_ready_l.modulate.a = 0.6 + 0.4 * sin(_t * 6.0)
	_ready_l.scale = Vector2.ONE * (1.0 + 0.04 * sin(_t * 6.0))
	queue_redraw()


func _band(xl: float, xr: float, h: float, c_top: Color, c_bot: Color) -> void:
	if xr <= xl:
		return
	var s := SLANT * 0.5
	draw_polygon(PackedVector2Array([Vector2(xl + s, 0), Vector2(xr + s, 0), Vector2(xr - s, h), Vector2(xl - s, h)]),
		PackedColorArray([c_top, c_top, c_bot, c_bot]))


func _draw() -> void:
	var w := size.x
	var h := size.y
	var s := SLANT * 0.5
	var start_l := w + s + LEADS[0] + 10.0
	var travel_l := start_l + s
	var e_in := cover
	var start_r := w + s
	var travel_r := start_r + s + LEADS[0] + 10.0
	var e_out := leave
	var cols := [[MenuUI.GOLD, Color(1.0, 0.65, 0.15)], [MenuUI.HOT, Color(0.95, 0.3, 0.25)], [Color(0.1, 0.18, 0.5), Color(0.04, 0.06, 0.2)]]
	for i in 3:
		var xl: float = start_l - travel_l * e_in - LEADS[i]
		# when leaving, the navy band goes first and the stripes trail behind it
		var xr: float = start_r - travel_r * e_out + (LEADS[0] - LEADS[i])
		_band(xl, xr, h, cols[i][0], cols[i][1])
	# subtle diagonal pinstripes on the navy band
	var navy_l: float = start_l - travel_l * e_in
	var navy_r: float = start_r - travel_r * e_out
	if navy_r > navy_l:
		var x := -h
		while x < w + h:
			var a := Vector2(x + s, 0)
			var b := Vector2(x - s, h)
			if x > navy_l + s and x < navy_r - s:
				draw_line(a, b, Color(1, 1, 1, 0.035), 26.0)
			x += 90.0
