class_name MenuTransition
extends Control
## Scene changes (menu <-> race): an ink fade, and for a race the loading screen:
## a full-screen still of the real track (assets/ui/tracks, rendered in-engine by
## tools/fe_track_stills.gd) on a slow Ken Burns move, the track name in display
## type, a small mode / laps line, one tip and a thin gold progress line.
## Lives in a CanvasLayer owned by the Game autoload.

var cover := 0.0   # 0 = open, 1 = fully covered
var leave := 0.0   # 0..1 the whole cover fades away
var card_a := 0.0
var card: Dictionary = {}
var busy := false
var progress := 0.0
var _t := 0.0
var _card_t := 0.0
var _tip := ""
var _loading := false

const TIPS := [
	"Press the accelerator just as the last light shows for a rocket start.",
	"Hold a drift through a corner. The sparks change colour as your mini-turbo charges.",
	"Item boxes hold Zap Rockets, Goo Blobs, Turbo Jellies and Bubble Shields.",
	"Grass and sand slow you down, so cut corners with care.",
	"Light racers get going quickly. Heavy racers have the highest top speed.",
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_busy() -> bool:
	return busy


## Fade the cover in. card: {} for a plain fade, or {"track", "title", "mode"} for the loading screen.
func play_cover(c: Dictionary = {}) -> void:
	busy = true
	_set_card(c)
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	progress = 0.0
	_loading = true
	MenuUI.ui_sfx("ui_whoosh", -14.0, 0.95)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "cover", 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not card.is_empty():
		tw.tween_callback(func() -> void: _card_t = 0.0)
		tw.tween_property(self, "card_a", 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished


func play_uncover() -> void:
	_loading = false
	var tw := create_tween().set_ignore_time_scale(true)
	if not card.is_empty():
		tw.tween_property(self, "progress", 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.12)
	tw.tween_callback(MenuUI.ui_sfx.bind("ui_whoosh", -16.0, 1.1))
	tw.tween_property(self, "leave", 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	busy = false


## Show the loading screen instantly (screenshots).
func show_now(c: Dictionary) -> void:
	_set_card(c)
	visible = true
	cover = 1.0
	leave = 0.0
	card_a = 1.0
	_card_t = 0.0
	progress = 0.0
	_loading = true


func hide_now() -> void:
	visible = false
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	busy = false
	_loading = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _set_card(c: Dictionary) -> void:
	card = c
	_tip = TIPS[(int(card.get("track", 0)) + Time.get_ticks_msec() / 1000) % TIPS.size()] if card.has("track") else ""


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_card_t += dt
	if _loading and not card.is_empty():
		# an honest-looking crawl that never claims to be done until the race is ready
		progress = lerpf(progress, 0.86, 1.0 - exp(-dt / 1.3))
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var fade := 1.0 - MenuUI.ease_io(leave)
	draw_rect(Rect2(0, 0, w, h), Color(MenuUI.BLACK, cover * fade))
	if card.is_empty() or card_a <= 0.001:
		return
	var a := card_a * fade
	var sc := minf(w / 1920.0, h / 1080.0)
	var ti := int(card.get("track", 0))
	# the still, drifting slowly in (Ken Burns), easing to rest over the whole load
	var k := MenuUI.ease_out(_card_t / 7.0)
	var zoom := lerpf(1.1, 1.02, k)
	var pan := Vector2(lerpf(-0.6, 0.3, k), lerpf(0.3, -0.1, k))
	MenuUI.draw_cover(self, MenuUI.track_still(ti), Rect2(0, 0, w, h), zoom, pan, Color(1, 1, 1, a))
	# ink pooled at the bottom-left for the type, a light veil at the top
	var ink := MenuUI.INK
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.38), Vector2(w, h * 0.38), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.66 * a), Color(ink, 0.92 * a)]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.7, 0), Vector2(w * 0.7, h), Vector2(0, h)]),
		PackedColorArray([Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.35 * a)]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.16), Vector2(0, h * 0.16)]),
		PackedColorArray([Color(ink, 0.35 * a), Color(ink, 0.35 * a), Color(ink, 0.0), Color(ink, 0.0)]))
	# type, rising into place one line after another
	var x := 120.0 * sc
	var base := h - 236.0 * sc
	var e1 := MenuUI.ease_out((_card_t - 0.15) / 0.5)
	var e2 := MenuUI.ease_out((_card_t - 0.25) / 0.55)
	var e3 := MenuUI.ease_out((_card_t - 0.45) / 0.55)
	var fs_o := int(19 * sc)
	MenuUI.text(self, Vector2(x + 3 * sc, base - 118 * sc + 10 * sc * (1.0 - e1)), str(card.get("mode", "")).to_upper(), fs_o, Color(MenuUI.GOLD, a * e1), HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
	var fs_t := int(112 * sc)
	var tf := MenuUI.style_font("display", fs_t)
	var name_pos := Vector2(x - 4 * sc, base + 14 * sc * (1.0 - e2))
	draw_string(tf, name_pos + Vector2(0, 3 * sc), str(card.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs_t, Color(0, 0, 0.03, 0.3 * a * e2))
	draw_string(tf, name_pos, str(card.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs_t, Color(MenuUI.PAPER, a * e2))
	draw_rect(Rect2(x, base + 38 * sc, 640 * sc * e3, 1), Color(1, 1, 1, 0.16 * a))
	draw_rect(Rect2(x, base + 37 * sc, 44 * sc * e3, 2), Color(MenuUI.GOLD, a))
	if _tip != "":
		var fs_c := int(15 * sc)
		MenuUI.text(self, Vector2(x + 2 * sc, base + 86 * sc), "TIP", fs_c, Color(MenuUI.MUTED, a * e3), HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
		MenuUI.text(self, Vector2(x + 58 * sc, base + 87 * sc), _tip, int(21 * sc), Color(MenuUI.PAPER2, a * e3), HORIZONTAL_ALIGNMENT_LEFT, -1, "body")
	# course outline, quiet, bottom right
	var mr := Rect2(w - 290 * sc, h - 330 * sc, 170 * sc, 170 * sc)
	var ma := a * e3
	if ma > 0.01:
		MenuUI.draw_minimap(self, mr, ti, Color(MenuUI.PAPER, 0.7 * ma), maxf(1.5, 2.0 * sc))
	# the progress line
	var py := h - 64 * sc
	var pw := w - 240 * sc
	draw_rect(Rect2(x, py, pw, maxf(1.0, 2.0 * sc)), Color(1, 1, 1, 0.12 * a))
	draw_rect(Rect2(x, py, pw * progress, maxf(1.0, 2.0 * sc)), Color(MenuUI.GOLD, a))
	var gx := x + pw * progress
	draw_circle(Vector2(gx, py + sc), 3.0 * sc, Color(MenuUI.GOLD, a))
	draw_circle(Vector2(gx, py + sc), 9.0 * sc, Color(MenuUI.GOLD, 0.15 * a))
