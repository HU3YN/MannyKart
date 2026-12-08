class_name LaunchOverlay
extends Control
## First-launch overlay: black, a small studio ident, then the game's wordmark
## revealed with one light sweep over a faint warm glow. title.gd drives the
## timeline by tweening the properties below; the overlay only draws and reports
## skips (any key, button or click).

## Opening card. Set IDENT_MARK to initials (e.g. a studio monogram) to show them
## in the ring; empty draws a four-point star instead.
const IDENT_TEXT := "MADE WITH GODOT ENGINE"
const IDENT_MARK := ""

var bg_a := 1.0           # the black backdrop
var ident_a := 0.0
var ident_s := 1.0
var glow_a := 0.0
var skip_requested := false
var wordmark: Wordmark
var _glow: GradientTexture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.78, 0.42, 1.0))
	g.set_color(1, Color(1.0, 0.78, 0.42, 0.0))
	g.add_point(0.45, Color(1.0, 0.74, 0.4, 0.35))
	_glow = GradientTexture2D.new()
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 256
	_glow.height = 256
	wordmark = Wordmark.new(168)
	wordmark.modulate.a = 0.0
	add_child(wordmark)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		skip_requested = true
		accept_event()


func _unhandled_input(e: InputEvent) -> void:
	if (e is InputEventKey or e is InputEventJoypadButton) and e.is_pressed() and not e.is_echo():
		skip_requested = true


## Take (and clear) a pending skip.
func take_skip() -> bool:
	var s := skip_requested
	skip_requested = false
	return s


## Centre of the screen in this control's coordinates.
func centre() -> Vector2:
	return size * 0.5


var _last := Vector4(-1, -1, -1, -1)


func _process(_dt: float) -> void:
	# redraw only while the tweened values move
	var now := Vector4(bg_a, ident_a, ident_s, glow_a)
	if now == _last:
		return
	_last = now
	# fully faded: hide, so nothing is drawn at all until a tween raises it again
	var faded := bg_a <= 0.001 and ident_a <= 0.001 and glow_a <= 0.001
	visible = not faded
	if not faded:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if bg_a > 0.001:
		draw_rect(Rect2(0, 0, w, h), Color(MenuUI.BLACK, bg_a))
	if glow_a > 0.001:
		var c := centre() + Vector2(0, -20)
		var gr := Rect2(c - Vector2(820, 300), Vector2(1640, 600))
		draw_texture_rect(_glow, gr, false, Color(1, 1, 1, 0.085 * glow_a))
	if ident_a > 0.001:
		var c := centre()
		var a := ident_a
		draw_set_transform(c, 0.0, Vector2.ONE * ident_s)
		draw_arc(Vector2(0, -40), 42.0, 0.0, TAU, 96, Color(MenuUI.GOLD, 0.9 * a), 1.4, true)
		var mf := MenuUI.font(380, 108, false, 3.0)
		if IDENT_MARK != "":
			draw_string(mf, Vector2(-60 + 1.5, -40 + 12.5), IDENT_MARK, HORIZONTAL_ALIGNMENT_CENTER, 120, 34, Color(MenuUI.PAPER, a))
		else:
			var st := PackedVector2Array()
			for i in 8:
				var ang := i * PI / 4.0 - PI / 2.0
				var r := 22.0 if i % 2 == 0 else 5.0
				st.append(Vector2(0, -40) + Vector2(cos(ang), sin(ang)) * r)
			draw_colored_polygon(st, Color(MenuUI.PAPER, a))
		var tf := MenuUI.font(520, 110, false, 6.0)
		draw_string(tf, Vector2(-300 + 3.0, 52), IDENT_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 600, 17, Color(MenuUI.PAPER2, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
