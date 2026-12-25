class_name MenuTransition
extends Control
## Scene changes (menu <-> race): an ink fade, and for a race the loading screen:
## a full-screen still of the real track (assets/ui/tracks, rendered in-engine by
## tools/fe_track_stills.gd) on a slow Ken Burns move, the track name in display
## type on a slanted band of the course's own colour, a mode / laps chip, one tip and
## a chunky progress bar with a glowing star at its head.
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
	"Use Pulse Pop in a crowd to spin nearby rivals. A Bubble Shield blocks it.",
	"Fire the Flux Magnet near rockets or goo to turn them into extra boost.",
	"Twin Turbo gives you two boosts. Save the second for the next straight.",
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
	_tip = ""
	if card.has("track"):
		var tips := TIPS.duplicate()
		if Game.mode in ["pure","time_trial"]:
			tips[2] = "Cut close to the inside curb and straighten up early for the exit."
		elif Game.mode == "turbo":
			tips[2] = "Save the second Twin Turbo charge for the next corner exit."
		elif Game.mode == "duel":
			tips[2] = "Look back before dropping goo. A tight corner gives your rival less room to dodge."
		_tip = tips[(int(card.track) + Time.get_ticks_msec() / 1000) % tips.size()]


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
	var acc := MenuUI.track_color(ti)
	# the still, drifting slowly in (Ken Burns), easing to rest over the whole load
	var k := MenuUI.ease_out(_card_t / 7.0)
	var zoom := lerpf(1.1, 1.02, k)
	var pan := Vector2(lerpf(-0.6, 0.3, k), lerpf(0.3, -0.1, k))
	MenuUI.draw_cover(self, MenuUI.track_still(ti), Rect2(0, 0, w, h), zoom, pan, Color(1, 1, 1, a))
	# night pooled at the bottom-left for the type, a light veil at the top
	var ink := MenuUI.NIGHT
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.34), Vector2(w, h * 0.34), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.82 * a), Color(ink, 0.97 * a)]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.7, 0), Vector2(w * 0.7, h), Vector2(0, h)]),
		PackedColorArray([Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.4 * a)]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.16), Vector2(0, h * 0.16)]),
		PackedColorArray([Color(ink, 0.4 * a), Color(ink, 0.4 * a), Color(ink, 0.0), Color(ink, 0.0)]))
	# type, sliding into place one line after another
	var x := 120.0 * sc
	var base := h - 236.0 * sc
	var e1 := MenuUI.ease_back((_card_t - 0.1) / 0.5, 1.2)
	var e2 := MenuUI.ease_back((_card_t - 0.2) / 0.55, 1.2)
	var e3 := MenuUI.ease_out((_card_t - 0.4) / 0.55)
	var title := str(card.get("title", ""))
	var fs_t := int(118 * sc)
	while fs_t > 44 and MenuUI.text_width(title, fs_t, "display") > w - 610 * sc:
		fs_t -= 2
	var tw := MenuUI.text_width(title, fs_t, "display")
	# a slanted band of the course's colour behind the name
	var bx := x - 160 * sc + (tw + 260 * sc) * e2
	var by0 := base - 96 * sc
	var by1 := base + 34 * sc
	if bx > 60.0 * sc:
		draw_colored_polygon(PackedVector2Array([Vector2(0, by0 + 10 * sc), Vector2(bx, by0 + 10 * sc), Vector2(bx - 40 * sc, by1 + 10 * sc), Vector2(0, by1 + 10 * sc)]), Color(MenuUI.DEEP, 0.6 * a))
		draw_colored_polygon(PackedVector2Array([Vector2(0, by0), Vector2(bx, by0), Vector2(bx - 40 * sc, by1), Vector2(0, by1)]), Color(acc.darkened(0.15), 0.92 * a))
		draw_colored_polygon(PackedVector2Array([Vector2(0, by0), Vector2(bx, by0), Vector2(bx - 6 * sc, by0 + 6 * sc), Vector2(0, by0 + 6 * sc)]), Color(acc.lerp(Color.WHITE, 0.45), a))
	# overline chip
	var ov := str(card.get("mode", "")).to_upper()
	var fs_o := int(18 * sc)
	var cw := MenuUI.text_width(ov, fs_o, "caps") + 36 * sc
	var cy := by0 - 62 * sc + 20 * sc * (1.0 - e1)
	if e1 > 0.0:
		MenuUI.pill(self, Rect2(x, cy, cw, 36 * sc), Color(MenuUI.DEEP, 0.9 * a * clampf(e1, 0, 1)), Color(0, 0, 0, 0.5 * a))
		MenuUI.text(self, Vector2(x, cy + 24 * sc), ov, fs_o, Color(MenuUI.GOLD, a * clampf(e1, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER, cw, "caps")
	MenuUI.pop_text(self, Vector2(x - 40 * sc * (1.0 - e2), base), title, fs_t, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, -1, "display", a * clampf(e2 * 1.5, 0, 1))
	if _tip != "":
		var fs_c := int(16 * sc)
		var fs_tip := int(22 * sc)
		var tipw := MenuUI.text_width(_tip, fs_tip, "strong")
		var tr := Rect2(x, base + 74 * sc, tipw + 120 * sc, 46 * sc)
		draw_style_box(MenuUI.box(Color(MenuUI.DEEP, 0.72*a*e3), 23.0 * sc), Rect2(tr.position, tr.size))
		MenuUI.pill(self, Rect2(tr.position + Vector2(7, 7) * sc, Vector2(70, 32) * sc), Color(acc, a * e3), Color(acc.darkened(0.5), a*e3))
		MenuUI.text(self, tr.position + Vector2(7 * sc, 29 * sc), "TIP", fs_c, Color(MenuUI.DEEP, a * e3), HORIZONTAL_ALIGNMENT_CENTER, 70 * sc, "caps")
		MenuUI.text(self, tr.position + Vector2(96 * sc, 31 * sc), _tip, fs_tip, Color(MenuUI.PAPER, a * e3), HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
	# course outline, bottom right, in the course's colour
	var mr := Rect2(w - 300 * sc, h - 340 * sc, 180 * sc, 180 * sc)
	var ma := a * e3
	if ma > 0.01:
		draw_circle(mr.get_center(), 120 * sc, Color(MenuUI.DEEP, 0.45 * ma))
		MenuUI.draw_minimap(self, mr, ti, Color(acc.lerp(Color.WHITE, 0.3), ma), maxf(2.0, 3.0 * sc))
		# A moving locator follows the actual spline, independently of load progress.
		var pts := MenuUI.track_outline(ti)
		var phase := fmod(_card_t * .19, 1.) * (pts.size()-1)
		var index := int(phase)
		var at := mr.position + mr.size * pts[index].lerp(pts[index+1],phase-index)
		draw_circle(at, 10*sc, Color(MenuUI.NIGHT,ma),true,-1,true)
		draw_circle(at, 7*sc, Color(MenuUI.PAPER,ma),true,-1,true)
	# the progress bar: a chunky rounded track, filled in the course's colour, with a
	# glowing head and a turning star
	var py := h - 70 * sc
	var pw := w - 240 * sc
	var bh := maxf(4.0, 10.0 * sc)
	draw_style_box(MenuUI.box(Color(MenuUI.DEEP, 0.75 * a), bh * 0.5), Rect2(x - 3 * sc, py - 3 * sc, pw + 6 * sc, bh + 6 * sc))
	var fw := maxf(pw * progress, bh)
	draw_style_box(MenuUI.box(Color(acc.darkened(0.1), a), bh * 0.5), Rect2(x, py, fw, bh))
	draw_rect(Rect2(x + bh * 0.5, py + 2 * sc, maxf(fw - bh, 0.0), maxf(1.0, 2.0 * sc)), Color(1, 1, 1, 0.4 * a))
	var hx := x + fw
	var hc := Vector2(hx - bh * 0.5, py + bh * 0.5)
	draw_circle(hc, 22.0 * sc, Color(acc, 0.18 * a))
	draw_circle(hc, 11.0 * sc, Color(acc.lerp(Color.WHITE, 0.5), 0.5 * a))
	draw_set_transform(hc, _t * 2.0, Vector2.ONE)
	MenuUI.star(self, Vector2.ZERO, 17.0 * sc, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
