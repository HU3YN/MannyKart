class_name Wordmark
extends Control
## The game's wordmark, set entirely from Branding (no hand-drawn letters):
## the first word of GAME_TITLE is the hero, in Rubik Black Italic with a warm
## white-to-gold foil over a deep-violet outline and a short extruded edge (so the
## mark has weight and reads over any sky); any further words sit on a second row,
## smaller, upright and tracked out between two fine gold rules that span the hero
## word. GAME_SUBTITLE, if set, adds a small third row.
## `sweep` (0..1) runs one light band across the hero word with a star glint riding
## its leading edge (the one star motif, used once on reveal); -1 switches it off.
## Sized for font size fs (shrunk to fit max_width) at scale 1; position and scale
## it like any Control (the pivot is the centre).

const SHADER := preload("res://scripts/ui/wordmark_foil.gdshader")

var fs := 168
var sweep := -1.0:
	set(v):
		sweep = v
		if _mat:
			_mat.set_shader_parameter("sweep", v)
		if _glint:
			_glint.queue_redraw()
var tagline_a := 1.0:      # the rows under the hero word
	set(v):
		tagline_a = v
		queue_redraw()
var shadow_a := 1.0:
	set(v):
		shadow_a = v
		queue_redraw()

var hero := ""
var second := ""
var sub := ""
var _foil: Control
var _glint: Control
var _mat: ShaderMaterial
var _fh: Font
var _f2: Font
var _fs: Font
var _hw := 0.0     # hero word width
var _hx := 0.0     # hero word left
var _base := 0.0
var _cap := 0.0
var _s2 := 0       # second-row font size
var _w2 := 0.0
var _y2 := 0.0
var _ss := 0
var _wsub := 0.0
var _ysub := 0.0


func _init(font_size := 168, max_width := 1500.0, title := Branding.GAME_TITLE, subtitle := Branding.GAME_SUBTITLE) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := title.strip_edges().to_upper().split(" ", false)
	hero = words[0] if words.size() > 0 else ""
	second = " ".join(words.slice(1)) if words.size() > 1 else ""
	sub = subtitle.strip_edges().to_upper()
	fs = font_size
	_measure()
	if size.x > max_width:
		fs = int(floor(fs * max_width / size.x))
		_measure()
	pivot_offset = size * 0.5
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("top_y", _base - _cap)
	_mat.set_shader_parameter("bot_y", _base)
	_mat.set_shader_parameter("width", size.x)
	_mat.set_shader_parameter("sweep", sweep)
	_mat.set_shader_parameter("sweep_w", fs * 0.28)
	_foil = Control.new()
	_foil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foil.size = size
	_foil.material = _mat
	_foil.draw.connect(_draw_foil)
	add_child(_foil)
	_glint = Control.new()
	_glint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glint.size = size
	_glint.draw.connect(_draw_glint)
	add_child(_glint)


func _measure() -> void:
	_fh = MenuUI.display(900, fs * 0.01)
	_hw = _fh.get_string_size(hero, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_cap = fs * 0.7
	_base = fs * 0.86
	var w := _hw + fs * 0.08
	var h := _base + fs * 0.1
	_w2 = 0.0
	if second != "":
		_s2 = maxi(10, int(fs * 0.25))
		# tracked out wide; tighter for long second words so the row stays inside the hero
		var track := fs * 0.2
		_f2 = MenuUI.font(700, 116, false, track)
		_w2 = _f2.get_string_size(second, HORIZONTAL_ALIGNMENT_LEFT, -1, _s2).x
		while _w2 > _hw * 0.8 and track > fs * 0.04:
			track *= 0.8
			_f2 = MenuUI.font(700, 116, false, track)
			_w2 = _f2.get_string_size(second, HORIZONTAL_ALIGNMENT_LEFT, -1, _s2).x
		_y2 = _base + fs * 0.42
		h = _y2 + fs * 0.12
		w = maxf(w, _w2 + fs * 0.5)
	if sub != "":
		_ss = maxi(9, int(fs * 0.1))
		_fs = MenuUI.font(560, 112, false, fs * 0.04)
		_wsub = _fs.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, _ss).x
		_ysub = h + fs * 0.14
		h = _ysub + fs * 0.06
		w = maxf(w, _wsub)
	_hx = (w - _hw - fs * 0.08) * 0.5
	size = Vector2(w, h)


func _draw_hero(ci: CanvasItem, off: Vector2, col: Color) -> void:
	ci.draw_string(_fh, Vector2(_hx, _base) + off, hero, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_foil() -> void:
	_draw_hero(_foil, Vector2.ZERO, Color.WHITE)


func _draw_hero_outline(off: Vector2, w: int, col: Color) -> void:
	draw_string_outline(_fh, Vector2(_hx, _base) + off, hero, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, w, col)


## Where the sweep band crosses the hero word's cap line (matches the shader).
func _sweep_x(u: float) -> float:
	var sw := fs * 0.28
	var travel := size.x + 2.0 * _cap + 4.0 * sw
	return -2.0 * sw - _cap + travel * u


## A four-point star riding the front of the sweep: in as it enters the word,
## brightest over the last letters, gone as it leaves.
func _draw_glint() -> void:
	if sweep < 0.0:
		return
	var a := smoothstep(0.12, 0.4, sweep) * (1.0 - smoothstep(0.82, 0.97, sweep))
	if a <= 0.01:
		return
	var x := clampf(_sweep_x(sweep) + fs * 0.06, _hx, _hx + _hw)
	var c := Vector2(x, _base - _cap - fs * 0.02)
	var r := fs * (0.1 + 0.08 * smoothstep(0.5, 0.88, sweep))
	var warm := Color(1.0, 0.95, 0.82)
	_glint.draw_circle(c, r * 0.9, Color(MenuUI.GOLD, 0.1 * a))
	_glint.draw_circle(c, r * 0.35, Color(warm, 0.35 * a))
	var arms := [[Vector2(1, 0), 1.0], [Vector2(0, 1), 0.62]]
	for arm in arms:
		var d: Vector2 = arm[0]
		var l: float = r * float(arm[1]) * 1.6
		var n := Vector2(-d.y, d.x) * maxf(1.0, fs * 0.012)
		_glint.draw_colored_polygon(PackedVector2Array([c - d * l, c + n, c + d * l, c - n]), Color(warm, 0.9 * a))
	_glint.draw_circle(c, maxf(1.5, fs * 0.016), Color(1, 1, 1, a))


func _draw() -> void:
	# soft shadow under the hero word (so the foil holds up over a bright sky)
	if shadow_a > 0.01:
		var sh := Color(0.0, 0.01, 0.04)
		for k in 3:
			_draw_hero(self, Vector2(0, fs * 0.03 + fs * 0.014 * (k + 1)), Color(sh, 0.14 * shadow_a))
	# a short extruded edge (deep violet into ink), then a crisp outline, under the foil
	var ol := maxi(2, int(fs * 0.06))
	var deep := Color(0.1, 0.05, 0.26)
	var steps := 6
	for k in range(steps, 0, -1):
		var off := Vector2(fs * 0.004 * k, fs * 0.0065 * k)
		var c := deep.lerp(Color(0.02, 0.01, 0.08), float(k) / steps)
		_draw_hero_outline(off, ol, c)
		_draw_hero(self, off, c)
	_draw_hero_outline(Vector2.ZERO, ol, Color(0.16, 0.08, 0.36))
	_draw_hero_outline(Vector2.ZERO, maxi(1, int(fs * 0.016)), Color(1.0, 0.86, 0.5, 0.9))
	if tagline_a <= 0.01:
		return
	var cx := size.x * 0.5
	if second != "":
		var col := Color(MenuUI.PAPER, 0.92 * tagline_a)
		var gold := Color(MenuUI.GOLD, 0.9 * tagline_a)
		var th := maxf(1.0, fs * 0.008)
		var pad := fs * 0.14
		var x0 := _hx + fs * 0.03
		var x1 := _hx + _hw
		var ry := _y2 - _s2 * 0.36
		var left := cx - _w2 * 0.5 - pad
		var right := cx + _w2 * 0.5 + pad
		if left - x0 > 4.0:
			draw_rect(Rect2(x0, ry, left - x0, th), gold)
		if x1 - right > 4.0:
			draw_rect(Rect2(right, ry, x1 - right, th), gold)
		# shadow, then the word (the measured width is the ink plus the gaps between letters)
		var tx := cx - _w2 * 0.5
		for k in 2:
			draw_string(_f2, Vector2(tx, _y2 + fs * 0.01 * (k + 1)), second, HORIZONTAL_ALIGNMENT_LEFT, -1, _s2, Color(0, 0.01, 0.04, 0.32 * tagline_a))
		draw_string(_f2, Vector2(tx, _y2), second, HORIZONTAL_ALIGNMENT_LEFT, -1, _s2, col)
	if sub != "":
		draw_string(_fs, Vector2(cx - _wsub * 0.5, _ysub), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, _ss, Color(MenuUI.PAPER2, 0.85 * tagline_a))


## The hero word's cap band, for placing things under the mark.
func cap_rect() -> Rect2:
	return Rect2(Vector2(_hx, _base - _cap), Vector2(_hw, _cap))
