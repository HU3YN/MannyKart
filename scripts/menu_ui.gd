class_name MenuUI
extends RefCounted
## The front end's design system ("Manny Kart"): deep night-sky panels with real depth
## (one GPU shader per panel: drop shadow, top-lit enamel gradient, pinstripe, bevelled
## rim, accent glow, light sweep), Changa One Italic for headings and Rubik for names over Saira
## for small text, a richer palette with an accent per screen / item / racer / track
## while Rally Gold stays the premium highlight, and juicy motion: selection pops with
## a spring, sheens and glows; entrances slide in staggered.
## Performance rules: shared fonts, LabelSettings and StyleBoxes; widgets redraw only
## while they animate and stop processing once settled; idle animation (glows, stars,
## twinkles) runs in shaders on TIME.

# ---------------------------------------------------------------- palette
const NIGHT := Color("0b0d26")
const INK := Color("0e1030")
const BLACK := Color("06071a")          # boot / launch black
const DEEP := Color(0.03, 0.02, 0.12)   # text shadows and outlines
const PANEL := Color(0.1, 0.1, 0.28, 0.92)
const PANEL_HI := Color(0.16, 0.16, 0.4, 0.94)
const PANEL_TOP := Color(0.17, 0.17, 0.43, 0.93)
const PANEL_BOT := Color(0.06, 0.065, 0.2, 0.93)
const HAIR := Color(1, 1, 1, 0.14)
const PAPER := Color("fffaf0")
const PAPER2 := Color("c9cbe8")
const MUTED := Color("8a8db8")
const GOLD := Color("ffc23d")
const GOLD_DEEP := Color("e8870f")
const CYAN := Color("35c8ff")
const TEAL := Color("26d3b0")
const LIME := Color("8fe03c")
const ORANGE := Color("ff8a2a")
const MAGENTA := Color("ff4fa8")
const VIOLET := Color("9b72ff")
const RED := Color("ff5468")
const POSITIVE := Color("4fe08a")
const WARNING := Color("ff8a3d")
const DANGER := Color("ff5a5f")
## podium metals, used where a place is meant (1st / 2nd / 3rd)
const PLACE_COLS := [Color("ffc23d"), Color("cfd6e6"), Color("e0905a")]
## each course's own colour (track cards, loading screen)
const TRACK_COLS := [Color("26d3b0"), Color("ff8a2a"), Color("5cc8ff"), Color("ff4fc8")]
## the three speed classes
const CLASS_COLS := [Color("26d3b0"), Color("ffc23d"), Color("ff4f7a")]
const RADIUS := 16.0

# legacy names kept for anything outside the front end that still refers to them
const NAVY := INK
const BLUE := INK
const HOT := GOLD
const RACING := preload("res://assets/fonts/ChangaOne-Italic.ttf")
const TITLE_FONT := preload("res://assets/fonts/Rubik-Italic.ttf")
const BODY_FONT := preload("res://assets/fonts/Saira.ttf")

const SAIRA := preload("res://assets/fonts/Saira.ttf")
const SAIRA_I := preload("res://assets/fonts/Saira-Italic.ttf")
const RUBIK_I := preload("res://assets/fonts/Rubik-Italic.ttf")
const PANEL_SHADER := preload("res://scripts/ui/panel.gdshader")
const BACKDROP_SHADER := preload("res://scripts/ui/menu_backdrop.gdshader")

static var portraits: Dictionary = {}
static var _outlines: Dictionary = {}
static var _distances: Dictionary = {}
static var _fonts: Dictionary = {}
static var _settings: Dictionary = {}
static var _boxes: Dictionary = {}
static var _stills: Dictionary = {}
static var _ui_sfx: Dictionary = {}
static var _ui_player: AudioStreamPlayer


# ---------------------------------------------------------------- type

## Saira at a weight (100-900) and width (50-125), italic or upright, with tracking (px).
static func font(wght := 600, wdth := 100, italic := false, track := 0.0) -> FontVariation:
	var key := "s|%d|%d|%s|%.1f" % [wght, wdth, italic, track]
	if _fonts.has(key):
		return _fonts[key]
	var fv := FontVariation.new()
	fv.base_font = SAIRA_I if italic else SAIRA
	var ts := TextServerManager.get_primary_interface()
	fv.variation_opentype = {ts.name_to_tag("wght"): wght, ts.name_to_tag("wdth"): wdth}
	fv.spacing_glyph = int(round(track))
	fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	_fonts[key] = fv
	return fv


## The display face: Rubik Italic (variable, 300-900) for headings, names and numbers.
static func display(wght := 900, track := 0.0) -> FontVariation:
	var key := "r|%d|%.1f" % [wght, track]
	if _fonts.has(key):
		return _fonts[key]
	var fv := FontVariation.new()
	fv.base_font = RUBIK_I
	var ts := TextServerManager.get_primary_interface()
	fv.variation_opentype = {ts.name_to_tag("wght"): wght}
	fv.spacing_glyph = int(round(track))
	_fonts[key] = fv
	return fv


## Named text styles: display (Changa One), title / place (Rubik), strong, ui, body, caps, num (Saira).
static func style_font(style: String, size: int) -> Font:
	match style:
		"display": return RACING if size >= 36 else display(900)
		"title": return display(850)
		"place": return display(900)
		"name": return display(800)
		"body": return font(520, 100)
		"strong": return font(720, 100)
		"caps": return font(720, 112, false, maxf(2.0, size * 0.14))
		"num": return font(680, 100)
	return font(620, 100)


## Shared LabelSettings. shadow: display styles get a chunky outline and a hard drop
## shadow (sticker-style, reads over any background); others a soft shadow.
static func settings(size: int, col := PAPER, style := "ui", shadow := false) -> LabelSettings:
	var key := "%d|%s|%s|%s" % [size, col.to_html(), style, shadow]
	if _settings.has(key):
		return _settings[key]
	var ls := LabelSettings.new()
	ls.font = style_font(style, size)
	ls.font_size = size
	ls.font_color = col
	if shadow:
		if style in ["display", "title", "place", "name"]:
			ls.outline_size = maxi(2, int(size * 0.07))
			ls.outline_color = DEEP
			ls.shadow_color = Color(DEEP, 0.85)
			ls.shadow_size = maxi(2, int(size * 0.07))
			ls.shadow_offset = Vector2(0, maxf(2.0, size * 0.06))
		else:
			ls.shadow_color = Color(DEEP, 0.6)
			ls.shadow_size = 6
			ls.shadow_offset = Vector2(0, 2)
	_settings[key] = ls
	return ls


static func label(text: String, size: int, col := PAPER, style := "ui", shadow := false) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = settings(size, col, style, shadow)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Adds a label to parent at pos with a fixed box (so alignment works).
static func add_label(parent: Control, text: String, size: int, pos: Vector2, box: Vector2, col := PAPER,
		align := HORIZONTAL_ALIGNMENT_LEFT, style := "ui", shadow := false) -> Label:
	var l := label(text, size, col, style, shadow)
	l.position = pos
	l.size = box
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, style := "ui") -> void:
	ci.draw_string(style_font(style, size), pos, s, align, width, size, col)


## Display text drawn with the sticker treatment (outline + hard shadow).
static func pop_text(ci: CanvasItem, pos: Vector2, s: String, size: int, col := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, style := "display", a := 1.0) -> void:
	var f := style_font(style, size)
	var o := maxi(2, int(size * 0.07))
	var sh := Vector2(0, maxf(2.0, size * 0.06))
	ci.draw_string_outline(f, pos + sh, s, align, width, size, o, Color(DEEP, 0.85 * a))
	ci.draw_string(f, pos + sh, s, align, width, size, Color(DEEP, 0.85 * a))
	ci.draw_string_outline(f, pos, s, align, width, size, o, Color(DEEP, a))
	ci.draw_string(f, pos, s, align, width, size, Color(col, col.a * a))


static func text_width(s: String, size: int, style := "ui") -> float:
	return style_font(style, size).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# ---------------------------------------------------------------- shapes

static func sbox(col: Color, radius: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.set_corner_radius_all(int(radius))
	b.anti_aliasing = true
	return b


## A shared (cached) StyleBoxFlat. Never modify what this returns.
static func box(fill: Color, radius: float, border := Color(0, 0, 0, 0), bw := 0, shadow_col := Color(0, 0, 0, 0),
		shadow_size := 0, shadow_off := Vector2.ZERO) -> StyleBoxFlat:
	# alpha in 1/32 steps, so animated fades reuse a bounded set of boxes
	fill.a = roundf(fill.a * 32.0) / 32.0
	border.a = roundf(border.a * 32.0) / 32.0
	shadow_col.a = roundf(shadow_col.a * 32.0) / 32.0
	var key := "%s|%.1f|%s|%d|%s|%d|%s" % [fill.to_html(), radius, border.to_html(), bw, shadow_col.to_html(), shadow_size, shadow_off]
	if _boxes.has(key):
		return _boxes[key]
	if _boxes.size() > 800:
		_boxes.clear()
	var b := sbox(fill, radius)
	b.draw_center = fill.a > 0.0
	if bw > 0:
		b.border_color = border
		b.set_border_width_all(bw)
	if shadow_size > 0:
		b.shadow_color = shadow_col
		b.shadow_size = shadow_size
		b.shadow_offset = shadow_off
	_boxes[key] = b
	return b


## A flat panel (for small inline plates; selectable cards use the shader Plate).
static func panel(ci: CanvasItem, r: Rect2, fill := PANEL, border := HAIR, radius := RADIUS, bw := 1.0) -> void:
	ci.draw_style_box(box(fill, radius, border, int(maxf(bw, 1.0))), r)


## A raised pill: a darker lip under a lighter face, with a highlight line.
static func pill(ci: CanvasItem, r: Rect2, face: Color, lip := Color(0, 0, 0, 0), radius := -1.0) -> void:
	var rad := r.size.y * 0.5 if radius < 0.0 else radius
	var l := lip if lip.a > 0.0 else face.darkened(0.45)
	ci.draw_style_box(box(l, rad), Rect2(r.position + Vector2(0, 3), r.size))
	ci.draw_style_box(box(face, rad), r)
	ci.draw_rect(Rect2(r.position + Vector2(rad * 0.8, 2), Vector2(maxf(r.size.x - rad * 1.6, 0.0), 1.5)), Color(1, 1, 1, 0.35))


static func hline(ci: CanvasItem, a: Vector2, w: float, col := HAIR, th := 1.0) -> void:
	ci.draw_rect(Rect2(a, Vector2(w, th)), col)


## A chunky chevron, pointing dir (-1 left, 1 right).
static func chevron(ci: CanvasItem, c: Vector2, s: float, dir: float, col: Color, w := 3.0) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-dir * s * 0.5, -s), c + Vector2(dir * s * 0.5, 0), c + Vector2(-dir * s * 0.5, s)]), col, w, true)


## A four-point star.
static func star(ci: CanvasItem, c: Vector2, r: float, col: Color, thin := 0.26) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := i * PI / 4.0 - PI / 2.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * thin))
	ci.draw_colored_polygon(pts, col)


static func ease_out(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)


static func ease_io(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## Ease out with a small overshoot (back), for confident entrances.
static func ease_back(u: float, k := 1.4) -> float:
	u = clampf(u, 0.0, 1.0) - 1.0
	return 1.0 + (k + 1.0) * u * u * u + k * u * u


## Bold line icons for the menu badges: gp (trophy), race (flag), clock, gear, exit,
## back, speed (1-3 chevrons via n).
static func icon(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color, n := 1) -> void:
	var w := maxf(2.5, s * 0.14)
	match kind:
		"gp":
			var cup := PackedVector2Array()
			for k in 13:
				var a := PI * k / 12.0
				cup.append(c + Vector2(-cos(a) * 0.55, -0.62 + sin(a) * 0.72) * s)
			cup.insert(0, c + Vector2(-0.62, -0.68) * s)
			cup.append(c + Vector2(0.62, -0.68) * s)
			ci.draw_colored_polygon(cup, col)
			ci.draw_arc(c + Vector2(-0.6, -0.36) * s, s * 0.26, PI * 0.5, PI * 1.5, 12, col, w * 0.8, true)
			ci.draw_arc(c + Vector2(0.6, -0.36) * s, s * 0.26, -PI * 0.5, PI * 0.5, 12, col, w * 0.8, true)
			ci.draw_rect(Rect2(c + Vector2(-0.09, 0.08) * s, Vector2(0.18, 0.4) * s), col)
			ci.draw_rect(Rect2(c + Vector2(-0.42, 0.5) * s, Vector2(0.84, 0.2) * s), col)
		"race":
			ci.draw_line(c + Vector2(-0.6, -0.8) * s, c + Vector2(-0.6, 0.82) * s, col, w, true)
			var fl := Rect2(c + Vector2(-0.6, -0.8) * s, Vector2(1.3, 0.92) * s)
			ci.draw_rect(fl, col)
			var q := fl.size / Vector2(4, 3)
			for yy in 3:
				for xx in 4:
					if (xx + yy) % 2 == 1:
						ci.draw_rect(Rect2(fl.position + q * Vector2(xx, yy), q), Color(DEEP, 0.75))
		"duel":
			chevron(ci, c - Vector2(.32*s,0), s*.57, 1., col, w*1.45)
			chevron(ci, c + Vector2(.32*s,0), s*.57, -1., col, w*1.45)
		"clock":
			ci.draw_arc(c + Vector2(0, 0.1) * s, s * 0.7, 0.0, TAU, 36, col, w, true)
			ci.draw_rect(Rect2(c + Vector2(-0.16, -0.95) * s, Vector2(0.32, 0.18) * s), col)
			ci.draw_line(c + Vector2(0, 0.1) * s, c + Vector2(0, -0.36) * s, col, w, true)
			ci.draw_line(c + Vector2(0, 0.1) * s, c + Vector2(0.32, 0.26) * s, col, w, true)
		"gear":
			var pts := PackedVector2Array()
			for k in 48:
				var a := TAU * k / 48.0
				var r := 0.82 if (k / 3) % 2 == 0 else 0.62
				pts.append(c + Vector2(cos(a), sin(a)) * r * s)
			ci.draw_colored_polygon(pts, col)
			ci.draw_circle(c, s * 0.28, Color(DEEP, 0.85))
		"exit":
			ci.draw_polyline(PackedVector2Array([c + Vector2(0.1, -0.8) * s, c + Vector2(-0.7, -0.8) * s, c + Vector2(-0.7, 0.8) * s, c + Vector2(0.1, 0.8) * s]), col, w, true)
			ci.draw_line(c + Vector2(-0.2, 0) * s, c + Vector2(0.72, 0) * s, col, w, true)
			chevron(ci, c + Vector2(0.62, 0) * s, s * 0.32, 1.0, col, w)
		"back":
			chevron(ci, c, s * 0.5, -1.0, col, w)
		"dash":
			ci.draw_arc(c,s*.81,-PI*.32,PI*1.32,32,col,w,true)
			ci.draw_polyline(PackedVector2Array([c+Vector2(-.24,-.16)*s,c+Vector2(.06,-.44)*s,c+Vector2(.06,.41)*s]),col,w,true)
		"turbo":
			var bolt := PackedVector2Array()
			for v in [Vector2(-.07,-.9),Vector2(.64,-.9),Vector2(.1,-.13),Vector2(.65,-.13),Vector2(-.42,.97),Vector2(-.13,.15),Vector2(-.68,.15)]:
				bolt.append(c+v*s)
			ci.draw_colored_polygon(bolt,col)
		"elim":
			# 24 -> 16 -> 8: three bars, each shorter than the last
			for k in 3:
				var hw := (0.82 - k * 0.27) * s
				ci.draw_rect(Rect2(c + Vector2(-hw, (-0.78 + k * 0.6) * s), Vector2(hw * 2.0, 0.36 * s)), col)
		"speed":
			for k in n:
				chevron(ci, c + Vector2((k - (n - 1) * 0.5) * 0.48, 0) * s, s * 0.5, 1.0, col, w * 1.2)
		_:
			star(ci, c, s * 0.9, col)


## A round badge with an icon: accent-filled disc with a rim, icon in deep ink or white.
static func badge(ci: CanvasItem, kind: String, c: Vector2, r: float, accent: Color, on: float, n := 1) -> void:
	ci.draw_circle(c + Vector2(0, 3), r, Color(DEEP, 0.5))
	ci.draw_circle(c, r, accent.lerp(Color.WHITE, 0.15 * on).darkened(0.35 * (1.0 - on)))
	ci.draw_arc(c, r - 1.0, PI * 1.1, PI * 1.9, 16, Color(1, 1, 1, 0.45), 2.0, true)
	icon(ci, kind, c, r * 0.52, Color(DEEP, 0.92) if accent.get_luminance() > 0.5 else PAPER, n)


## Side-view kart silhouette for the chassis picker: flat, no outlines.
static func chassis_icon(ci: CanvasItem, kind: String, c: Vector2, s: float, paint: Color) -> void:
	var dark := Color(0.06, 0.07, 0.11)
	var hub := Color(0.78, 0.8, 0.88)
	var wheels: Array = []
	match kind:
		"light":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.95, 0.06) * s, c + Vector2(-0.55, -0.3) * s, c + Vector2(0.35, -0.3) * s, c + Vector2(0.95, 0.02) * s, c + Vector2(0.9, 0.18) * s, c + Vector2(-0.9, 0.2) * s]), paint)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.42, -0.3) * s, c + Vector2(-0.2, -0.66) * s, c + Vector2(0.22, -0.66) * s, c + Vector2(0.38, -0.3) * s]), hub, maxf(s * 0.05, 2.0), true)
			wheels = [[Vector2(-0.62, 0.3), 0.32], [Vector2(0.62, 0.3), 0.32]]
		"heavy":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-1.0, 0.2) * s, c + Vector2(-0.95, -0.25) * s, c + Vector2(-0.4, -0.38) * s, c + Vector2(-0.2, -0.6) * s, c + Vector2(0.3, -0.6) * s, c + Vector2(0.55, -0.3) * s, c + Vector2(1.0, -0.2) * s, c + Vector2(1.02, 0.2) * s]), paint)
			wheels = [[Vector2(-0.6, 0.28), 0.4], [Vector2(0.68, 0.34), 0.31]]
		_:
			var body := PackedVector2Array()
			for k in 17:
				var a := PI + PI * k / 16.0
				body.append(c + Vector2(cos(a) * 0.95, 0.12 + sin(a) * 0.48) * s)
			body.append(c + Vector2(0.95, 0.22) * s)
			body.append(c + Vector2(-0.95, 0.22) * s)
			ci.draw_colored_polygon(body, paint)
			ci.draw_rect(Rect2(c + Vector2(-0.88, -0.66) * s, Vector2(0.4, 0.09) * s), hub)
			wheels = [[Vector2(-0.58, 0.3), 0.3], [Vector2(0.6, 0.3), 0.3]]
	# a highlight along the top of the body
	ci.draw_line(c + Vector2(-0.6, -0.22) * s, c + Vector2(0.4, -0.24) * s, Color(1, 1, 1, 0.3), maxf(2.0, s * 0.05), true)
	for w in wheels:
		ci.draw_circle(c + (w[0] as Vector2) * s, float(w[1]) * s, dark)
		ci.draw_circle(c + (w[0] as Vector2) * s, float(w[1]) * s * 0.42, hub)


# ---------------------------------------------------------------- racer data

## A short line about a racer: the data's own tagline if it has one, else one from its weight.
static func racer_tagline(c: Dictionary) -> String:
	for k in ["tagline", "blurb", "desc", "description", "motto"]:
		if c.has(k) and str(c[k]) != "":
			return str(c[k])
	match str(c.get("weight", "medium")):
		"light": return "Quick off the line and nimble through the turns."
		"heavy": return "Highest top speed, and hard to push around."
	return "A balanced all-rounder."


## A racer's signature colour (the kart paint, which is the vivid one).
static func racer_color(c: Dictionary) -> Color:
	var k: Color = c.get("kart", c.get("body", GOLD))
	# keep it bright enough to glow on the night panels
	if k.get_luminance() < 0.32:
		k = k.lightened(0.25)
	return k


static func track_color(ti: int) -> Color:
	if ti == Game.STARWAY_TRACK: return GOLD
	if ti == Game.FREE_DRIVE_TRACK: return TEAL
	if ti == 30: return Color("ff786d")
	if ti == 31: return Color("78eaff")
	if ti == 32: return Color("ffc569")
	if ti == 33: return Color("73efda")
	return TRACK_COLS[ti % TRACK_COLS.size()]


# ---------------------------------------------------------------- track art

## The real track still for the loading screen and track cards (rendered by tools/fe_track_stills.gd).
static func track_still(ti: int) -> Texture2D:
	if _stills.has(ti):
		return _stills[ti]
	var tex: Texture2D = null
	for ext in ["webp", "jpg", "png"]:
		for dir in ["res://assets/ui/tracks", "res://assets/tracks/marquee"]:
			var p := "%s/track_%d.%s" % [dir, ti, ext]
			if ResourceLoader.exists(p):
				tex = load(p)
				break
		if tex:
			break
	# Keep at most three pages of artwork resident on laptops.
	if _stills.size() >= 12:
		_stills.erase(_stills.keys()[0])
	_stills[ti] = tex
	return tex


## Draws a texture to fill r (cover-fit), zoomed by zoom and panned by pan (-1..1 of the slack).
static func draw_cover(ci: CanvasItem, tex: Texture2D, r: Rect2, zoom := 1.0, pan := Vector2.ZERO, mod := Color.WHITE) -> void:
	if tex == null:
		ci.draw_rect(r, INK)
		return
	var ts := Vector2(tex.get_size())
	var k := maxf(r.size.x / ts.x, r.size.y / ts.y) * zoom
	var vis := r.size / k   # source region visible
	var slack := (ts - vis) * 0.5
	var src := Rect2(slack + slack * pan.clamp(Vector2(-1, -1), Vector2(1, 1)), vis)
	ci.draw_texture_rect_region(tex, r, src, mod)


const OUTLINE_STEP := 6.0

## Track outline in 0..1 (aspect kept, centred), from the real spline.
static func track_outline(ti: int) -> PackedVector2Array:
	if _outlines.has(ti):
		return _outlines[ti]
	var td := TrackData.new()
	td.build(Game.track_def(ti)["control"])
	_distances[ti] = td.length
	var raw := PackedVector2Array()
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for i in range(0, td.n, roundi(OUTLINE_STEP / TrackData.STEP)):
		var v := Vector2(td.pts[i].x, td.pts[i].z)
		raw.append(v)
		mn = mn.min(v)
		mx = mx.max(v)
	var span := maxf(mx.x - mn.x, mx.y - mn.y)
	var mid := (mn + mx) * 0.5
	var out := PackedVector2Array()
	for v in raw:
		out.append((v - mid) / span + Vector2(0.5, 0.5))
	out.append(out[0])
	_outlines[ti] = out
	return out


static func track_km(ti: int) -> String:
	track_outline(ti)
	return "%.2f km" % (_distances[ti] / 1000.0)


static func draw_minimap(ci: CanvasItem, r: Rect2, ti: int, col := PAPER, w := 2.0) -> void:
	var o := track_outline(ti)
	var pts := PackedVector2Array()
	for p in o:
		pts.append(r.position + p * r.size)
	ci.draw_polyline(pts, Color(DEEP, 0.55), w + 5.0, true)
	ci.draw_polyline(pts, col, w, true)
	ci.draw_circle(pts[0], w * 1.7 + 2.0, Color(DEEP, 0.7))
	ci.draw_circle(pts[0], w * 1.7 + 0.5, GOLD)


# ---------------------------------------------------------------- sound

## Plays a UI sound by name: the game's own if it has it, else assets/audio/<name>.wav
## if that file exists (for sounds the game list does not know yet, e.g. ui_whoosh).
static func ui_sfx(sfx_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if Game.get_sfx(sfx_name) != null:
		Game.play_sfx(sfx_name, volume_db, pitch)
		return
	if not _ui_sfx.has(sfx_name):
		var p := "res://assets/audio/%s.wav" % sfx_name
		_ui_sfx[sfx_name] = load(p) if ResourceLoader.exists(p) else null
	var s: AudioStream = _ui_sfx[sfx_name]
	if s == null:
		return
	if _ui_player == null or not is_instance_valid(_ui_player):
		_ui_player = AudioStreamPlayer.new()
		_ui_player.bus = "SFX"
		_ui_player.process_mode = Node.PROCESS_MODE_ALWAYS
		Game.add_child(_ui_player)
	_ui_player.stream = s
	_ui_player.volume_db = volume_db
	_ui_player.pitch_scale = pitch
	_ui_player.play()


# ---------------------------------------------------------------- portraits

## Use the garage portraits in the picker, results and standings. Only render
## missing portraits at startup when a new driver has no photo yet.
static func ensure_portraits(host: Node) -> void:
	if portraits.size() >= Game.CHARACTERS.size():
		return
	var missing: Array[int] = []
	for i in Game.CHARACTERS.size():
		var path := "res://assets/ui/roster/%s.webp" % KartModel.driver_key(Game.CHARACTERS[i].name)
		if ResourceLoader.exists(path):
			portraits[i] = load(path)
		else:
			missing.append(i)
	if missing.is_empty() or DisplayServer.get_name() == "headless":
		return
	var vps: Array[SubViewport] = []
	for i in missing:
		var vp := SubViewport.new()
		vp.size = Vector2i(320, 320)
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		host.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.72, 0.78, 0.95)
		env.ambient_light_energy = 0.6
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.0
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-24, 150, 0)
		key.light_energy = 1.6
		key.light_color = Color(1.0, 0.86, 0.68)
		vp.add_child(key)
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-12, -25, 0)
		rim.light_energy = 0.8
		rim.light_color = Color(0.7, 0.8, 1.0)
		vp.add_child(rim)
		var km := KartModel.new()
		vp.add_child(km)
		km.build(Game.CHARACTERS[i])
		km.animate(0.016, 0.0, 0.0)
		var head = km.get("head")
		var hp: Vector3 = (head as Node3D).global_position if head is Node3D else km.global_position + Vector3(0, 1.2, 0)
		var cam := Camera3D.new()
		cam.fov = 28.0
		vp.add_child(cam)
		cam.position = hp + Vector3(-0.55, 0.28, -2.7)
		cam.look_at(hp + Vector3(0, -0.14, 0), Vector3.UP)
		cam.current = true
		vps.append(vp)
	var tree := host.get_tree()
	for f in 3:
		await tree.process_frame
		if not is_instance_valid(host) or not host.is_inside_tree():
			return  # the screen was left before the pictures were taken
	await RenderingServer.frame_post_draw
	if not is_instance_valid(host):
		return
	for i in vps.size():
		var img := vps[i].get_texture().get_image()
		if img and not img.is_empty():
			portraits[missing[i]] = ImageTexture.create_from_image(img)
		vps[i].queue_free()


## Outline of a rounded rectangle as a polygon (for clipping effects to a card).
static func rounded_poly(r: Rect2, rad: float, seg := 6) -> PackedVector2Array:
	rad = clampf(rad, 0.0, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for k in 4:
		for j in seg + 1:
			var a := -PI * 0.5 + (k + float(j) / seg) * PI * 0.5
			pts.append(cs[k] + Vector2(cos(a), sin(a)) * rad)
	return pts


# ---------------------------------------------------------------- widgets

## The panel artwork behind a Card (or any Control): one shader draw, drawn behind its
## parent. Animate it through the properties below; nothing is redrawn on the CPU.
class Plate extends Control:
	var mat: ShaderMaterial
	var margin := 56.0
	var sel := 0.0:
		set(v):
			sel = v
			mat.set_shader_parameter("sel", v)
	var hover := 0.0:
		set(v):
			hover = v
			mat.set_shader_parameter("hover", v)
	var sheen := -1.0:
		set(v):
			sheen = v
			mat.set_shader_parameter("sheen", v)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		mat = ShaderMaterial.new()
		mat.shader = MenuUI.PANEL_SHADER
		material = mat
		resized.connect(func() -> void:
			mat.set_shader_parameter("size", size)
			queue_redraw())

	func _ready() -> void:
		mat.set_shader_parameter("size", size)

	func param(n: String, v: Variant) -> Plate:
		mat.set_shader_parameter(n, v)
		return self

	func _draw() -> void:
		draw_rect(Rect2(-Vector2.ONE * margin, size + Vector2.ONE * margin * 2.0), Color.WHITE)


## A selectable panel. Entrances slide and fade in with a small overshoot; selection
## floods the panel with its accent, pops it up on a spring, runs a light sweep across
## it and lights its glow. kind: "panel", "primary" (gold), "ghost" or "art" (artwork
## inside, no flood). Processing stops once everything has settled.
class Card extends Control:
	signal hovered
	signal clicked(pos: Vector2)
	var base := MenuUI.PANEL       # kept for callers that tint a card
	var kind := "panel"
	var accent := MenuUI.GOLD
	var radius := MenuUI.RADIUS
	var pop := 1.04                # scale when selected
	var tab := 0.0                 # accent tab width on the left edge
	var selected := false
	var sel_t := 0.0
	var hover_t := 0.0
	var lift := 1.0
	var content: Callable
	var intro_delay := 0.0
	var interactive := true
	var home := Vector2.ZERO
	var plate: Plate
	var rim: Plate                 # an outline-only plate drawn over artwork (art cards)
	var _intro := 1.0
	var _hover := false
	var _sc := 1.0
	var _sv := 0.0
	var _drawn := -1.0
	var _sheen: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _ready() -> void:
		if not interactive:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			pop = 1.0
		if home == Vector2.ZERO:
			home = position
		pivot_offset = size * 0.5
		plate = Plate.new()
		plate.size = size
		add_child(plate)
		move_child(plate, 0)
		plate.param("radius", radius).param("accent", accent).param("tab", tab)
		match kind:
			"primary":
				plate.param("top_col", MenuUI.GOLD.lerp(Color.WHITE, 0.1)).param("bot_col", MenuUI.GOLD_DEEP).param("flood", 0.25).param("pattern", 0.6)
			"ghost":
				plate.param("top_col", Color(0.3, 0.3, 0.6, 0.35)).param("bot_col", Color(0.12, 0.12, 0.3, 0.45))
			"art":
				plate.param("flood", 0.0).param("pattern", 0.0)
				rim = Plate.new()
				rim.size = size
				rim.show_behind_parent = false
				rim.z_index = 1
				add_child(rim)
				rim.param("radius", radius).param("accent", accent).param("fill_alpha", 0.0).param("shadow", 0.0).param("glow", 0.0).param("sparkle", 1.0).param("border", 3.0)
				plate.param("sparkle", 0.0)
			_:
				if base != MenuUI.PANEL:
					plate.param("top_col", base.lightened(0.12)).param("bot_col", base.darkened(0.3))
		if not interactive:
			plate.param("sparkle", 0.0)
		resized.connect(func() -> void:
			pivot_offset = size * 0.5
			plate.size = size
			if rim:
				rim.size = size)
		mouse_entered.connect(func() -> void:
			_hover = true
			set_process(true)
			hovered.emit())
		mouse_exited.connect(func() -> void:
			_hover = false
			set_process(true))

	func set_accent(c: Color) -> void:
		accent = c
		if plate:
			plate.param("accent", c)
		if rim:
			rim.param("accent", c)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(e.position)
			accept_event()

	func set_selected(on: bool) -> void:
		if on and not selected:
			_sv += 1.6          # a kick: the spring overshoots a touch, then settles
			if plate and is_inside_tree():
				if _sheen and _sheen.is_valid():
					_sheen.kill()
				_sheen = create_tween()
				_sheen.tween_property(plate, "sheen", 1.0, 0.55).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				_sheen.tween_callback(func() -> void: plate.sheen = -1.0)
		selected = on
		z_index = 2 if on else 0
		set_process(true)

	## A quick squash on confirm.
	func punch(amount := 0.06) -> void:
		_sv -= amount * 30.0
		set_process(true)

	func intro(delay: float) -> void:
		home = position
		intro_delay = delay
		_intro = 0.0
		modulate.a = 0.0
		position = home + Vector2(-28, 0)
		set_process(true)

	func _process(dt: float) -> void:
		if intro_delay > 0.0:
			intro_delay -= dt
			modulate.a = 0.0
			return
		if _intro < 1.0:
			_intro = minf(_intro + dt / 0.38, 1.0)
			modulate.a = MenuUI.ease_out(_intro * 1.6)
			position = home + Vector2(-28.0 * (1.0 - MenuUI.ease_back(_intro, 1.2)), 0)
		var st := 1.0 if selected else 0.0
		var ht := 1.0 if _hover else 0.0
		sel_t = move_toward(lerpf(sel_t, st, 1.0 - exp(-16.0 * dt)), st, dt * 0.5)
		hover_t = move_toward(lerpf(hover_t, ht, 1.0 - exp(-16.0 * dt)), ht, dt * 0.5)
		# a damped spring for the scale pop
		var tgt := (pop if selected else 1.0) + 0.01 * hover_t * (0.0 if selected else 1.0)
		var dt2 := minf(dt, 1.0 / 30.0)
		_sv += ((tgt - _sc) * 420.0 - _sv * 24.0) * dt2
		_sc += _sv * dt2
		scale = Vector2.ONE * _sc
		if plate:
			plate.sel = sel_t
			plate.hover = hover_t
		if rim:
			rim.sel = sel_t
			rim.hover = hover_t
		if content.is_valid() and absf(sel_t - _drawn) > 0.015:
			_drawn = sel_t
			queue_redraw()
		if _intro >= 1.0 and absf(sel_t - st) < 0.001 and absf(hover_t - ht) < 0.001 and absf(_sc - tgt) < 0.0005 and absf(_sv) < 0.002:
			sel_t = st
			hover_t = ht
			_sc = tgt
			_sv = 0.0
			scale = Vector2.ONE * _sc
			if plate:
				plate.sel = sel_t
				plate.hover = hover_t
			if rim:
				rim.sel = sel_t
				rim.hover = hover_t
			if content.is_valid() and _drawn != sel_t:
				_drawn = sel_t
				queue_redraw()
			set_process(false)

	## The rect this card covers on screen when settled (for the focus ring).
	func focus_rect() -> Rect2:
		var s := size * pop
		return Rect2(home + (size - s) * 0.5, s)

	func _draw() -> void:
		if content.is_valid():
			content.call(self, Rect2(Vector2.ZERO, size))


## Clips its children to a rounded rectangle (used for card artwork).
class Clip extends Control:
	var radius := MenuUI.RADIUS

	func _init() -> void:
		clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(MenuUI.box(Color.WHITE, radius), Rect2(Vector2.ZERO, size))


## Calls a draw function. Draws once unless `live` (every frame) or for `live_for`
## seconds after it enters the tree or after animate() (e.g. an entrance).
class Painter extends Control:
	var fn: Callable
	var t := 0.0
	var live := false
	var live_for := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		set_process(live or live_for > 0.0)

	func animate(secs: float) -> void:
		live_for = maxf(live_for, secs)
		set_process(true)

	func _process(dt: float) -> void:
		t += dt
		queue_redraw()
		if not live:
			live_for -= dt
			if live_for <= 0.0:
				set_process(false)

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self, Rect2(Vector2.ZERO, size), t)


## Stat bars that ease to new values: label, then a chunky segmented bar filled with a
## gradient of the accent colour and a bright leading cap. Stops when settled.
class Bars extends Control:
	var names: Array = ["Speed", "Acceleration", "Weight", "Handling"]
	var target: Array = [0.5, 0.5, 0.5, 0.5]
	var shown: Array = [0.0, 0.0, 0.0, 0.0]
	var accent := MenuUI.GOLD
	var label_w := 210.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(v: Array, col := Color(0, 0, 0, 0)) -> void:
		target = v.duplicate()
		if col.a > 0.0:
			accent = col
		set_process(true)

	func _process(dt: float) -> void:
		var done := true
		for i in shown.size():
			shown[i] = lerpf(shown[i], target[i], 1.0 - exp(-9.0 * dt))
			if absf(shown[i] - target[i]) > 0.002:
				done = false
			else:
				shown[i] = target[i]
		queue_redraw()
		if done:
			set_process(false)

	func _draw() -> void:
		var rh := size.y / names.size()
		var x0 := label_w
		var w := size.x - x0
		var segs := 10
		var gap := 4.0
		var sw := (w - gap * (segs - 1)) / segs
		var bh := minf(16.0, rh * 0.42)
		for i in names.size():
			var y := i * rh + rh * 0.5
			MenuUI.text(self, Vector2(0, y + 7), str(names[i]).to_upper(), 17, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
			var f := clampf(float(shown[i]), 0.0, 1.0) * segs
			for k in segs:
				var r := Rect2(x0 + k * (sw + gap), y - bh * 0.5, sw, bh)
				draw_style_box(MenuUI.box(Color(1, 1, 1, 0.08), 3), r)
				var fill := clampf(f - k, 0.0, 1.0)
				if fill > 0.0:
					var c := accent.darkened(0.25).lerp(accent.lerp(Color.WHITE, 0.3), float(k) / segs)
					draw_style_box(MenuUI.box(c, 3), Rect2(r.position, Vector2(sw * fill, bh)))
					draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(maxf(sw * fill - 4, 0), 2)), Color(1, 1, 1, 0.35))


## A celebration: multicoloured ribbons and gold stars, falling and tumbling.
class Confetti extends Control:
	var parts: Array = []
	var t := 0.0
	var loop := true
	const COLS := [Color("ffc23d"), Color("ff4fa8"), Color("35c8ff"), Color("8fe03c"), Color("9b72ff"), Color("fffaf0")]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func burst(n := 90) -> void:
		for i in n:
			parts.append({"p": Vector2(randf() * size.x, -randf() * size.y * 0.9 - 20.0),
				"v": Vector2(randf_range(-40, 40), randf_range(90, 180)), "r": randf() * TAU,
				"w": randf_range(-4.0, 4.0), "c": COLS[i % COLS.size()], "star": i % 7 == 0,
				"s": Vector2(randf_range(9, 15), randf_range(5, 7)), "ph": randf() * TAU})
		set_process(true)

	func clear() -> void:
		parts.clear()
		queue_redraw()
		set_process(false)

	func _process(dt: float) -> void:
		t += dt
		for q in parts:
			var p: Vector2 = q["p"]
			p += q["v"] * dt + Vector2(sin(t * 1.4 + q["ph"]) * 40.0 * dt, 0)
			if p.y > size.y + 30.0 and loop:
				p = Vector2(randf() * size.x, -20.0)
			q["p"] = p
			q["r"] += q["w"] * dt
		queue_redraw()
		if parts.is_empty():
			set_process(false)

	func _draw() -> void:
		for q in parts:
			var s: Vector2 = q["s"]
			if q["star"]:
				draw_set_transform(q["p"], q["r"], Vector2.ONE)
				MenuUI.star(self, Vector2.ZERO, s.x * 0.9, Color(MenuUI.GOLD, 0.95))
			else:
				draw_set_transform(q["p"], q["r"], Vector2(1.0, absf(cos(t * 2.4 + q["ph"])) * 0.8 + 0.2))
				draw_rect(Rect2(-s * 0.5, s), Color(q["c"], 0.92))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Bottom-right key hints: raised key caps with bold labels. The Back entry is clickable.
## Drawn once; fades in by modulate only.
class HelpBar extends Control:
	signal back_pressed
	var entries: Array = []
	var _back_rect := Rect2()
	var _actions: Array = []
	var _a := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_entries(e: Array) -> void:
		entries = e
		_actions.clear()
		_back_rect = Rect2()
		_a = 0.0
		modulate.a = 0.0
		queue_redraw()
		set_process(true)

	func _process(dt: float) -> void:
		_a = minf(_a + dt / 0.4, 1.0)
		modulate.a = MenuUI.ease_out(_a)
		if _a >= 1.0:
			set_process(false)

	func _gui_input(e: InputEvent) -> void:
		if not e is InputEventMouseButton or not e.pressed or e.button_index != MOUSE_BUTTON_LEFT:
			return
		if _back_rect.has_point(e.position):
			back_pressed.emit()
			accept_event()
			return
		for action in _actions:
			if action[0].has_point(e.position):
				accept_event()
				action[1].call()
				return

	func _draw() -> void:
		var ks := 15
		var ls := 19
		var widths: Array = []
		var total := 0.0
		for en in entries:
			var cap_w := 78.0 if en[0] == "arrows" else maxf(46.0, MenuUI.text_width(str(en[0]).to_upper(), ks, "caps") + 26.0)
			var w: float = cap_w + 12.0 + MenuUI.text_width(en[1], ls, "strong") + 34.0
			widths.append([cap_w, w])
			total += w
		var x := size.x - total + 24.0
		_back_rect = Rect2()
		_actions.clear()
		var cy := size.y * 0.5
		for i in entries.size():
			var en: Array = entries[i]
			var cap_w: float = widths[i][0]
			var r := Rect2(x, cy - 17, cap_w, 32)
			MenuUI.pill(self, r, Color(0.92, 0.92, 1.0), Color(0.42, 0.42, 0.66), 8.0)
			if en[0] == "arrows":
				var c := r.get_center()
				for k in 4:
					var d: Vector2 = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][k]
					var p: Vector2 = c + d * Vector2(23, 8)
					var nn := Vector2(-d.y, d.x)
					draw_colored_polygon(PackedVector2Array([p + d * 5.0, p + nn * 4.5, p - nn * 4.5]), MenuUI.INK)
			else:
				MenuUI.text(self, Vector2(r.position.x, cy + 5.0), str(en[0]).to_upper(), ks, MenuUI.INK, HORIZONTAL_ALIGNMENT_CENTER, cap_w, "caps")
			var lx := x + cap_w + 12.0
			MenuUI.text(self, Vector2(lx, cy + 8.5), en[1], ls, Color(MenuUI.DEEP, 0.8), HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
			MenuUI.text(self, Vector2(lx, cy + 6.5), en[1], ls, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_LEFT, -1, "strong")
			var hit := Rect2(x - 6, 0, widths[i][1] - 12, size.y)
			if en[1] == "Back":
				_back_rect = hit
			elif en.size() > 2:
				_actions.append([hit, en[2]])
			x += widths[i][1]


## The focus ring: a bright gold rim that glides (critically damped) to the selected
## card's popped-up rect. Redraws only while it moves.
class Cursor extends Control:
	var target := Rect2()
	var rect := Rect2()
	var radius := MenuUI.RADIUS
	var arrow := true
	var _a := 0.0
	var _ready_once := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 3

	func go(r: Rect2, rad: float) -> void:
		target = r
		radius = rad
		if not _ready_once:
			_ready_once = true
			rect = r
		set_process(true)

	func _process(dt: float) -> void:
		_a = minf(_a + dt / 0.3, 1.0)
		var k := 1.0 - exp(-18.0 * dt)
		rect.position = rect.position.lerp(target.position, k)
		rect.size = rect.size.lerp(target.size, k)
		queue_redraw()
		if _a >= 1.0 and rect.position.distance_to(target.position) < 0.3 and rect.size.distance_to(target.size) < 0.3:
			rect = target
			set_process(false)

	func _draw() -> void:
		if not _ready_once or rect.size.x < 4.0:
			return
		var a := MenuUI.ease_out(_a)
		draw_style_box(MenuUI.box(Color(0, 0, 0, 0), radius, Color(MenuUI.GOLD, a), 3, Color(MenuUI.GOLD, 0.14 * a), 7), rect)
		draw_style_box(MenuUI.box(Color(0, 0, 0, 0), radius - 3.0, Color(1, 1, 1, 0.55 * a), 1), rect.grow(-3.0))
		if arrow:
			# a gold notch pointing at the card's leading edge
			var y := rect.position.y + rect.size.y * 0.5
			var x := rect.position.x - 10.0
			draw_colored_polygon(PackedVector2Array([Vector2(x - 12, y - 11), Vector2(x + 2, y), Vector2(x - 12, y + 11)]), Color(MenuUI.GOLD, a))


## The living ground behind the panels (see menu_backdrop.gdshader). Lerps its targets
## and only touches the shader while something changes.
class Backdrop extends ColorRect:
	var mat: ShaderMaterial
	var target := Vector3.ZERO     # side, full, title
	var accent_target := MenuUI.GOLD
	var floor_target := 0.0
	var dip := 0.0:
		set(v):
			if absf(v - dip) > 0.0005:
				dip = v
				mat.set_shader_parameter("dip", v)
	var _cur := Vector3.ZERO
	var _accent := MenuUI.GOLD
	var _floor := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		color = Color.WHITE
		mat = ShaderMaterial.new()
		mat.shader = MenuUI.BACKDROP_SHADER
		material = mat
		resized.connect(func() -> void: mat.set_shader_parameter("res", size))

	func _ready() -> void:
		mat.set_shader_parameter("res", size)

	func set_mode(side: float, full: float, title: float, accent: Color, floor_glow := 0.0) -> void:
		target = Vector3(side, full, title)
		accent_target = accent
		floor_target = floor_glow
		set_process(true)

	func set_accent(c: Color, floor_glow := -1.0) -> void:
		accent_target = c
		if floor_glow >= 0.0:
			floor_target = floor_glow
		set_process(true)

	func _process(dt: float) -> void:
		var k := 1.0 - exp(-5.0 * dt)
		_cur = _cur.lerp(target, k)
		_accent = _accent.lerp(accent_target, 1.0 - exp(-7.0 * dt))
		_floor = lerpf(_floor, floor_target, k)
		mat.set_shader_parameter("side", _cur.x)
		mat.set_shader_parameter("full", _cur.y)
		mat.set_shader_parameter("title", _cur.z)
		mat.set_shader_parameter("accent", _accent)
		mat.set_shader_parameter("floor_glow", _floor)
		if _cur.distance_to(target) < 0.002 and absf(_floor - floor_target) < 0.002 and \
				Vector4(_accent.r - accent_target.r, _accent.g - accent_target.g, _accent.b - accent_target.b, 0).length() < 0.003:
			_cur = target
			_accent = accent_target
			_floor = floor_target
			mat.set_shader_parameter("side", _cur.x)
			mat.set_shader_parameter("full", _cur.y)
			mat.set_shader_parameter("title", _cur.z)
			mat.set_shader_parameter("accent", _accent)
			mat.set_shader_parameter("floor_glow", _floor)
			set_process(false)
