class_name MenuUI
extends RefCounted
## The front end's design system ("Sunlit Motorsport"): ink panels with hairline
## borders, warm paper text in Saira, one Rally Gold accent for selection, focus and
## progress, eased motion. Also racer portraits, track stills, the minimap outline,
## the key-help bar, the focus cursor and a restrained confetti.

# ---------------------------------------------------------------- palette
const INK := Color("0e1424")
const BLACK := Color("07090f")          # boot / launch black
const PANEL := Color(0.082, 0.11, 0.188, 0.9)   # #151C30 at 90%
const PANEL_HI := Color(0.13, 0.16, 0.25, 0.94)
const HAIR := Color(1, 1, 1, 0.12)
const PAPER := Color("f6f1e7")
const PAPER2 := Color("b9bcc8")
const MUTED := Color("7c8296")
const GOLD := Color("f2b544")
const POSITIVE := Color("4fd08a")
const WARNING := Color("ff8a3d")
const DANGER := Color("ff5a5f")
## podium metals, used only where a place is meant (1st / 2nd / 3rd)
const PLACE_COLS := [Color("f2b544"), Color("c9ced8"), Color("cd8a56")]
const RADIUS := 12.0

# legacy names kept for anything outside the front end that still refers to them
const NAVY := INK
const BLUE := INK
const HOT := GOLD
const TITLE_FONT := preload("res://assets/fonts/Saira-Italic.ttf")
const BODY_FONT := preload("res://assets/fonts/Saira.ttf")

const SAIRA := preload("res://assets/fonts/Saira.ttf")
const SAIRA_I := preload("res://assets/fonts/Saira-Italic.ttf")

static var portraits: Dictionary = {}
static var _outlines: Dictionary = {}
static var _fonts: Dictionary = {}
static var _stills: Dictionary = {}
static var _ui_sfx: Dictionary = {}
static var _ui_player: AudioStreamPlayer


# ---------------------------------------------------------------- type

## Saira at a weight (100-900) and width (50-125), italic or upright, with tracking (px).
static func font(wght := 600, wdth := 100, italic := false, track := 0.0) -> FontVariation:
	var key := "%d|%d|%s|%.1f" % [wght, wdth, italic, track]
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


## Named text styles: body, ui, strong, title, caps (letter-spaced small caps), display, num.
static func style_font(style: String, size: int) -> Font:
	match style:
		"body": return font(460, 100)
		"strong": return font(650, 100)
		"title": return font(620, 104, false, size * 0.01)
		"caps": return font(640, 110, false, maxf(2.0, size * 0.16))
		"display": return font(760, 108, true, size * 0.01)
		"num": return font(620, 100)
	return font(560, 100)


static func settings(size: int, col := PAPER, style := "ui", shadow := false) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = style_font(style, size)
	ls.font_size = size
	ls.font_color = col
	if shadow:
		ls.shadow_color = Color(0.0, 0.0, 0.03, 0.45)
		ls.shadow_size = 8
		ls.shadow_offset = Vector2(0, 2)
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


static func text_width(s: String, size: int, style := "ui") -> float:
	return style_font(style, size).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# ---------------------------------------------------------------- shapes

static func sbox(col: Color, radius: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.set_corner_radius_all(int(radius))
	b.anti_aliasing = true
	return b


## An ink panel with a hairline border.
static func panel(ci: CanvasItem, r: Rect2, fill := PANEL, border := HAIR, radius := RADIUS, bw := 1.0) -> void:
	var b := sbox(fill, radius)
	b.border_color = border
	b.set_border_width_all(int(maxf(bw, 1.0)))
	ci.draw_style_box(b, r)


static func hline(ci: CanvasItem, a: Vector2, w: float, col := HAIR, th := 1.0) -> void:
	ci.draw_rect(Rect2(a, Vector2(w, th)), col)


## A thin chevron (line icon), pointing dir (-1 left, 1 right).
static func chevron(ci: CanvasItem, c: Vector2, s: float, dir: float, col: Color, w := 2.0) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-dir * s * 0.5, -s), c + Vector2(dir * s * 0.5, 0), c + Vector2(-dir * s * 0.5, s)]), col, w, true)


static func ease_out(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)


static func ease_io(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## Side-view kart silhouette for the chassis picker: flat, no outlines.
static func chassis_icon(ci: CanvasItem, kind: String, c: Vector2, s: float, paint: Color) -> void:
	var dark := Color(0.06, 0.07, 0.11)
	var hub := Color(0.72, 0.74, 0.8)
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


# ---------------------------------------------------------------- track art

## The real track still for the loading screen and track cards (rendered by tools/fe_track_stills.gd).
static func track_still(ti: int) -> Texture2D:
	if _stills.has(ti):
		return _stills[ti]
	var tex: Texture2D = null
	for ext in ["webp", "jpg", "png"]:
		var p := "res://assets/ui/tracks/track_%d.%s" % [ti, ext]
		if ResourceLoader.exists(p):
			tex = load(p)
			break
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


## Track outline in 0..1 (aspect kept, centred), from the real spline.
static func track_outline(ti: int) -> PackedVector2Array:
	if _outlines.has(ti):
		return _outlines[ti]
	var td := TrackData.new()
	td.build(Tracks.get_track(ti)["control"])
	var raw := PackedVector2Array()
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for i in range(0, td.n, 6):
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


static func draw_minimap(ci: CanvasItem, r: Rect2, ti: int, col := PAPER, w := 2.0) -> void:
	var o := track_outline(ti)
	var pts := PackedVector2Array()
	for p in o:
		pts.append(r.position + p * r.size)
	ci.draw_polyline(pts, Color(0, 0, 0, 0.25), w + 3.0, true)
	ci.draw_polyline(pts, col, w, true)
	ci.draw_circle(pts[0], w * 1.6 + 1.5, GOLD)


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

## Renders a head-and-shoulders picture of every racer once, into textures.
static func ensure_portraits(host: Node) -> void:
	if portraits.size() >= Game.CHARACTERS.size() or DisplayServer.get_name() == "headless":
		return
	var vps: Array[SubViewport] = []
	for i in Game.CHARACTERS.size():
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
			portraits[i] = ImageTexture.create_from_image(img)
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

## A selectable panel. Entrances fade and rise with an ease-out; selection brightens
## the panel (the gold Cursor glides to it). kind: "panel", "primary" (gold) or "ghost".
class Card extends Control:
	signal hovered
	signal clicked(pos: Vector2)
	var base := MenuUI.PANEL       # kept for callers that tint a card
	var kind := "panel"
	var radius := MenuUI.RADIUS
	var selected := false
	var sel_t := 0.0
	var hover_t := 0.0
	var lift := 1.0
	var content: Callable
	var intro_delay := 0.0
	var interactive := true
	var home := Vector2.ZERO
	var _intro := 1.0
	var _hover := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _ready() -> void:
		if not interactive:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
		if home == Vector2.ZERO:
			home = position
		mouse_entered.connect(func() -> void:
			_hover = true
			hovered.emit())
		mouse_exited.connect(func() -> void: _hover = false)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(e.position)
			accept_event()

	func set_selected(on: bool) -> void:
		selected = on
		z_index = 2 if on else 0

	func intro(delay: float) -> void:
		home = position
		intro_delay = delay
		_intro = 0.0
		modulate.a = 0.0
		position = home + Vector2(0, 16)

	func _process(dt: float) -> void:
		if intro_delay > 0.0:
			intro_delay -= dt
			modulate.a = 0.0
			return
		if _intro < 1.0:
			_intro = minf(_intro + dt / 0.34, 1.0)
			var e := MenuUI.ease_out(_intro)
			modulate.a = e
			position = home + Vector2(0, 16.0 * (1.0 - e))
		sel_t = lerpf(sel_t, 1.0 if selected else 0.0, 1.0 - exp(-14.0 * dt))
		hover_t = lerpf(hover_t, 1.0 if _hover else 0.0, 1.0 - exp(-14.0 * dt))
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		match kind:
			"primary":
				var f := MenuUI.GOLD.darkened(0.12).lerp(MenuUI.GOLD, sel_t)
				MenuUI.panel(self, r, f, Color(1, 1, 1, 0.0), radius)
			"ghost":
				MenuUI.panel(self, r, Color(1, 1, 1, 0.03 + 0.04 * sel_t), Color(1, 1, 1, 0.16 + 0.1 * hover_t), radius)
			_:
				var f := base.lerp(MenuUI.PANEL_HI, sel_t * 0.9 + hover_t * 0.2) if base == MenuUI.PANEL else base
				MenuUI.panel(self, r, f, Color(1, 1, 1, 0.1 + 0.06 * hover_t), radius)
		if content.is_valid():
			content.call(self, r)


## Clips its children to a rounded rectangle (used for card artwork).
class Clip extends Control:
	var radius := MenuUI.RADIUS

	func _init() -> void:
		clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(MenuUI.sbox(Color.WHITE, radius), Rect2(Vector2.ZERO, size))


## Calls a draw function every frame (for animated art).
class Painter extends Control:
	var fn: Callable
	var t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		t += dt
		queue_redraw()

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self, Rect2(Vector2.ZERO, size), t)


## Thin stat lines that ease to new values: small-caps label, hairline track, gold fill.
class Bars extends Control:
	var names: Array = ["Speed", "Acceleration", "Weight", "Handling"]
	var target: Array = [0.5, 0.5, 0.5, 0.5]
	var shown: Array = [0.0, 0.0, 0.0, 0.0]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(v: Array) -> void:
		target = v.duplicate()

	func _process(dt: float) -> void:
		for i in shown.size():
			shown[i] = lerpf(shown[i], target[i], 1.0 - exp(-8.0 * dt))
		queue_redraw()

	func _draw() -> void:
		var rh := size.y / names.size()
		var x0 := 200.0
		var w := size.x - x0
		for i in names.size():
			var y := i * rh + rh * 0.5
			MenuUI.text(self, Vector2(0, y + 7), str(names[i]).to_upper(), 17, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
			draw_rect(Rect2(x0, y - 2, w, 4), Color(1, 1, 1, 0.1))
			var f := clampf(float(shown[i]), 0.0, 1.0)
			draw_rect(Rect2(x0, y - 2, w * f, 4), MenuUI.GOLD)
			for k in range(1, 10):
				draw_rect(Rect2(x0 + w * k / 10.0 - 1.0, y - 2, 2, 4), Color(MenuUI.INK, 0.9))


## A restrained celebration: slow gold and paper flecks.
class Confetti extends Control:
	var parts: Array = []
	var t := 0.0
	var loop := true
	const COLS := [Color("f2b544"), Color("f6f1e7"), Color("e8c98a"), Color("c9ced8")]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func burst(n := 90) -> void:
		for i in n:
			parts.append({"p": Vector2(randf() * size.x, -randf() * size.y * 0.9 - 20.0),
				"v": Vector2(randf_range(-30, 30), randf_range(70, 150)), "r": randf() * TAU,
				"w": randf_range(-3.0, 3.0), "c": COLS[i % COLS.size()],
				"s": Vector2(randf_range(8, 13), randf_range(4, 6)), "ph": randf() * TAU})

	func _process(dt: float) -> void:
		t += dt
		for q in parts:
			var p: Vector2 = q["p"]
			p += q["v"] * dt + Vector2(sin(t * 1.2 + q["ph"]) * 30.0 * dt, 0)
			if p.y > size.y + 30.0 and loop:
				p = Vector2(randf() * size.x, -20.0)
			q["p"] = p
			q["r"] += q["w"] * dt
		queue_redraw()

	func _draw() -> void:
		for q in parts:
			var s: Vector2 = q["s"]
			draw_set_transform(q["p"], q["r"], Vector2(1.0, absf(cos(t * 2.0 + q["ph"])) * 0.8 + 0.2))
			draw_rect(Rect2(-s * 0.5, s), Color(q["c"], 0.85))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Bottom-right key hints: hairline key caps with quiet labels. The Back entry is clickable.
class HelpBar extends Control:
	signal back_pressed
	var entries: Array = []
	var _back_rect := Rect2()
	var _a := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_entries(e: Array) -> void:
		entries = e
		_a = 0.0
		queue_redraw()

	func _process(dt: float) -> void:
		if _a < 1.0:
			_a = minf(_a + dt / 0.4, 1.0)
			modulate.a = MenuUI.ease_out(_a)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _back_rect.has_point(e.position):
			back_pressed.emit()
			accept_event()

	func _draw() -> void:
		var ks := 15
		var ls := 19
		var widths: Array = []
		var total := 0.0
		for en in entries:
			var cap_w := 74.0 if en[0] == "arrows" else MenuUI.text_width(str(en[0]).to_upper(), ks, "caps") + 24.0
			var w: float = cap_w + 12.0 + MenuUI.text_width(en[1], ls, "ui") + 36.0
			widths.append([cap_w, w])
			total += w
		var x := size.x - total + 24.0
		_back_rect = Rect2()
		var cy := size.y * 0.5
		for i in entries.size():
			var en: Array = entries[i]
			var cap_w: float = widths[i][0]
			var r := Rect2(x, cy - 16, cap_w, 32)
			var b := MenuUI.sbox(Color(1, 1, 1, 0.04), 7)
			b.border_color = Color(1, 1, 1, 0.32)
			b.set_border_width_all(1)
			draw_style_box(b, r)
			if en[0] == "arrows":
				var c := r.get_center()
				for k in 4:
					var d: Vector2 = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][k]
					var p: Vector2 = c + d * Vector2(22, 8)
					var nn := Vector2(-d.y, d.x)
					draw_colored_polygon(PackedVector2Array([p + d * 4.0, p + nn * 3.5, p - nn * 3.5]), MenuUI.PAPER)
			else:
				MenuUI.text(self, Vector2(r.position.x, cy + 5.5), str(en[0]).to_upper(), ks, MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, cap_w, "caps")
			MenuUI.text(self, Vector2(x + cap_w + 12.0, cy + 6.5), en[1], ls, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_LEFT, -1, "ui")
			if en[1] == "Back":
				_back_rect = Rect2(x - 6, 0, widths[i][1], size.y)
			x += widths[i][1]


## The focus ring: a gold hairline that glides (critically damped, no overshoot)
## from item to item, with a soft low glow.
class Cursor extends Control:
	var target := Rect2()
	var rect := Rect2()
	var radius := MenuUI.RADIUS
	var arrow := true
	var _t := 0.0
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

	func _process(dt: float) -> void:
		_t += dt
		_a = minf(_a + dt / 0.35, 1.0)
		var k := 1.0 - exp(-16.0 * dt)
		rect.position = rect.position.lerp(target.position, k)
		rect.size = rect.size.lerp(target.size, k)
		queue_redraw()

	func _draw() -> void:
		if not _ready_once or rect.size.x < 4.0:
			return
		var a := MenuUI.ease_out(_a)
		var breathe := 0.5 + 0.5 * sin(_t * 2.0)
		var b := StyleBoxFlat.new()
		b.draw_center = false
		b.set_corner_radius_all(int(radius))
		b.set_border_width_all(2)
		b.border_color = Color(MenuUI.GOLD, a)
		b.shadow_color = Color(MenuUI.GOLD, (0.12 + 0.05 * breathe) * a)
		b.shadow_size = 16
		b.anti_aliasing = true
		draw_style_box(b, rect)
		if arrow:
			# a short gold bar on the leading edge
			draw_rect(Rect2(rect.position + Vector2(-1, radius), Vector2(4, rect.size.y - radius * 2.0)), Color(MenuUI.GOLD, a))
