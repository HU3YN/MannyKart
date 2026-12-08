class_name MenuUI
extends RefCounted
## Shared look for the menus: glossy rounded cards, icons, stat bars, track
## previews, racer portraits, confetti and the key-help bar. All drawn in code.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.ttf")
const INK := Color(0.06, 0.07, 0.2)
const GOLD := Color(1.0, 0.82, 0.2)
const HOT := Color(1.0, 0.52, 0.12)
const NAVY := Color(0.08, 0.13, 0.38)
const BLUE := Color(0.13, 0.42, 0.98)
const PLACE_COLS := [Color(1.0, 0.8, 0.15), Color(0.8, 0.87, 0.98), Color(0.93, 0.58, 0.3)]

static var portraits: Dictionary = {}
static var _outlines: Dictionary = {}


static func label(text: String, size: int, col := Color.WHITE, outline := 8, body := false) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = HUD.ls(size, col, outline, BODY_FONT if body else null)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Adds a label to parent at pos with a fixed box (so alignment works).
static func add_label(parent: Control, text: String, size: int, pos: Vector2, box: Vector2, col := Color.WHITE,
		align := HORIZONTAL_ALIGNMENT_LEFT, outline := 8, body := false) -> Label:
	var l := label(text, size, col, outline, body)
	l.position = pos
	l.size = box
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


static func sbox(col: Color, radius: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.set_corner_radius_all(int(radius))
	b.anti_aliasing = true
	return b


## A glossy rounded panel: drop shadow (or glow), base colour, border,
## a soft highlight across the top and a darker band along the bottom.
static func draw_gloss(ci: CanvasItem, r: Rect2, base: Color, radius: float, border: Color, bw: float,
		glow := 0.0, glow_col := GOLD) -> void:
	var b := sbox(base, radius)
	b.border_color = border
	b.set_border_width_all(int(round(bw)))
	b.shadow_color = Color(0, 0, 0, 0.32).lerp(Color(glow_col.r, glow_col.g, glow_col.b, 0.8), clampf(glow, 0.0, 1.0))
	b.shadow_size = int(8 + 22 * glow)
	b.shadow_offset = Vector2(0, 7) * (1.0 - clampf(glow, 0.0, 1.0))
	ci.draw_style_box(b, r)
	var inner := r.grow(-bw)
	if inner.size.x < 20 or inner.size.y < 20:
		return
	var rr := int(maxf(radius - bw, 2.0))
	var dk := StyleBoxFlat.new()
	dk.bg_color = Color(0, 0, 0, 0.13)
	dk.corner_radius_bottom_left = rr
	dk.corner_radius_bottom_right = rr
	dk.anti_aliasing = true
	ci.draw_style_box(dk, Rect2(inner.position + Vector2(0, inner.size.y * 0.68), Vector2(inner.size.x, inner.size.y * 0.32)))
	var hl := StyleBoxFlat.new()
	hl.bg_color = Color(1, 1, 1, 0.16)
	hl.corner_radius_top_left = rr
	hl.corner_radius_top_right = rr
	hl.corner_radius_bottom_left = mini(rr, 14)
	hl.corner_radius_bottom_right = mini(rr, 14)
	hl.anti_aliasing = true
	ci.draw_style_box(hl, Rect2(inner.position + Vector2(5, 3), Vector2(inner.size.x - 10, inner.size.y * 0.42)))


static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, outline := 6, body := true) -> void:
	var f: Font = BODY_FONT if body else TITLE_FONT
	if outline > 0:
		ci.draw_string_outline(f, pos, s, align, width, size, outline, INK)
	ci.draw_string(f, pos, s, align, width, size, col)


# ------------------------------------------------------------------ icons

static func _poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, ow: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, INK, ow, true)
	ci.draw_colored_polygon(pts, col)


static func _xf(pts: PackedVector2Array, c: Vector2, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p * s)
	return out


## Sticker-style icons, centred on c, about 2*s across.
static func icon(ci: CanvasItem, kind: String, c: Vector2, s: float, col := Color.WHITE, t := 0.0) -> void:
	var ow := maxf(s * 0.12, 3.0)
	match kind:
		"trophy":
			var cup := PackedVector2Array()
			for k in 13:
				var a := PI * k / 12.0
				cup.append(c + Vector2(cos(a) * 0.62, -0.62 + sin(a) * 0.72) * s)
			cup.append(c + Vector2(-0.62, -0.62) * s)
			for sx: float in [-1.0, 1.0]:
				var a0 := -PI / 2 if sx > 0.0 else PI / 2
				var hc := c + Vector2(sx * 0.62, -0.25) * s
				ci.draw_arc(hc, 0.3 * s, a0, a0 + PI, 12, INK, ow + 0.2 * s, true)
				ci.draw_arc(hc, 0.3 * s, a0, a0 + PI, 12, col, 0.16 * s, true)
			_poly(ci, PackedVector2Array([c + Vector2(-0.13, 0.08) * s, c + Vector2(0.13, 0.08) * s, c + Vector2(0.2, 0.55) * s, c + Vector2(-0.2, 0.55) * s]), col.darkened(0.15), ow)
			_poly(ci, PackedVector2Array([c + Vector2(-0.5, 0.55) * s, c + Vector2(0.5, 0.55) * s, c + Vector2(0.5, 0.85) * s, c + Vector2(-0.5, 0.85) * s]), col.darkened(0.3), ow)
			_poly(ci, cup, col, ow)
			ci.draw_colored_polygon(_xf(KartModel.poly_star(5, 0.22, 0.1), c + Vector2(0, -0.35) * s, s), Color(1, 1, 1, 0.85))
		"flag":
			ci.draw_line(c + Vector2(-0.62, -0.85) * s, c + Vector2(-0.62, 0.9) * s, INK, 0.2 * s + ow)
			ci.draw_line(c + Vector2(-0.62, -0.85) * s, c + Vector2(-0.62, 0.9) * s, Color(0.85, 0.87, 0.92), 0.16 * s)
			var w := 1.35
			var cols := 5
			var rows := 4
			var outline := PackedVector2Array()
			var pt := func(u: float, v: float) -> Vector2:
				return c + Vector2(-0.55 + u * w, -0.82 + v * 1.0 + sin(u * 5.0 + t * 4.0) * 0.08 * u) * s
			for k in cols + 1:
				outline.append(pt.call(float(k) / cols, 0.0))
			for k in range(cols, -1, -1):
				outline.append(pt.call(float(k) / cols, 1.0))
			_poly(ci, outline, Color.WHITE, ow)
			for i in cols:
				for j in rows:
					if (i + j) % 2 == 0:
						var u0 := float(i) / cols
						var u1 := float(i + 1) / cols
						var v0 := float(j) / rows
						var v1 := float(j + 1) / rows
						ci.draw_colored_polygon(PackedVector2Array([pt.call(u0, v0), pt.call(u1, v0), pt.call(u1, v1), pt.call(u0, v1)]), INK)
		"watch":
			ci.draw_rect(Rect2(c + Vector2(-0.14, -0.98) * s, Vector2(0.28, 0.22) * s), INK)
			ci.draw_rect(Rect2(c + Vector2(-0.1, -0.95) * s, Vector2(0.2, 0.16) * s), col)
			ci.draw_circle(c + Vector2(0, 0.08) * s, 0.8 * s + ow, INK)
			ci.draw_circle(c + Vector2(0, 0.08) * s, 0.8 * s, col)
			ci.draw_circle(c + Vector2(0, 0.08) * s, 0.62 * s, Color.WHITE)
			for k in 12:
				var a := TAU * k / 12.0
				ci.draw_line(c + Vector2(0, 0.08) * s + Vector2(cos(a), sin(a)) * 0.5 * s, c + Vector2(0, 0.08) * s + Vector2(cos(a), sin(a)) * 0.58 * s, INK, 0.05 * s)
			var ha := -PI / 2 + t * 2.0
			ci.draw_line(c + Vector2(0, 0.08) * s, c + Vector2(0, 0.08) * s + Vector2(cos(ha), sin(ha)) * 0.46 * s, Color(0.9, 0.2, 0.2), 0.09 * s, true)
			ci.draw_circle(c + Vector2(0, 0.08) * s, 0.09 * s, INK)
		"gear":
			_poly(ci, _xf(KartModel.poly_gear(10, 0.9, 0.7), c, s), col, ow)
			ci.draw_circle(c, 0.34 * s + ow * 0.5, INK)
			ci.draw_circle(c, 0.34 * s, Color(1, 1, 1, 0.9))
		"exit":
			_poly(ci, PackedVector2Array([c + Vector2(-0.75, -0.85) * s, c + Vector2(0.15, -0.85) * s, c + Vector2(0.15, 0.85) * s, c + Vector2(-0.75, 0.85) * s]), col, ow)
			ci.draw_circle(c + Vector2(-0.1, 0.05) * s, 0.08 * s, INK)
			var ar := PackedVector2Array([c + Vector2(-0.1, -0.16) * s, c + Vector2(0.45, -0.16) * s, c + Vector2(0.45, -0.42) * s,
				c + Vector2(0.92, 0.0) * s, c + Vector2(0.45, 0.42) * s, c + Vector2(0.45, 0.16) * s, c + Vector2(-0.1, 0.16) * s])
			_poly(ci, ar, GOLD, ow)
		"chev1", "chev2", "chev3":
			var n := int(kind.substr(4))
			for k in n:
				var off := (k - (n - 1) * 0.5) * 0.55
				_poly(ci, _xf(KartModel.poly_chevron(1.6), c + Vector2(off, 0) * s, s), col, ow)


## Side-view kart silhouette for the chassis picker.
static func chassis_icon(ci: CanvasItem, kind: String, c: Vector2, s: float, paint: Color) -> void:
	var ow := maxf(s * 0.06, 3.0)
	var dark := Color(0.12, 0.12, 0.16)
	match kind:
		"light":
			var frame := PackedVector2Array([c + Vector2(-0.95, 0.05) * s, c + Vector2(-0.55, -0.35) * s, c + Vector2(0.35, -0.35) * s, c + Vector2(0.95, 0.0) * s, c + Vector2(0.9, 0.18) * s, c + Vector2(-0.9, 0.22) * s])
			_poly(ci, frame, paint, ow)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.45, -0.35) * s, c + Vector2(-0.2, -0.72) * s, c + Vector2(0.25, -0.72) * s, c + Vector2(0.4, -0.35) * s]), INK, ow * 1.6, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.45, -0.35) * s, c + Vector2(-0.2, -0.72) * s, c + Vector2(0.25, -0.72) * s, c + Vector2(0.4, -0.35) * s]), Color(0.85, 0.87, 0.92), ow * 0.8, true)
			for p in [Vector2(-0.62, 0.3), Vector2(0.62, 0.3)]:
				ci.draw_circle(c + p * s, 0.34 * s + ow, INK)
				ci.draw_circle(c + p * s, 0.34 * s, dark)
				ci.draw_circle(c + p * s, 0.15 * s, paint.lightened(0.3))
		"heavy":
			var body := PackedVector2Array([c + Vector2(-1.0, 0.2) * s, c + Vector2(-0.95, -0.25) * s, c + Vector2(-0.4, -0.4) * s, c + Vector2(-0.2, -0.62) * s, c + Vector2(0.3, -0.62) * s, c + Vector2(0.55, -0.32) * s, c + Vector2(1.0, -0.22) * s, c + Vector2(1.02, 0.2) * s])
			_poly(ci, body, paint, ow)
			ci.draw_rect(Rect2(c + Vector2(-1.08, 0.1) * s, Vector2(0.3, 0.14) * s), dark)
			for st in [-0.75, -0.6]:
				ci.draw_rect(Rect2(c + Vector2(st, -0.62) * s, Vector2(0.08, 0.25) * s), Color(0.85, 0.87, 0.92))
			ci.draw_circle(c + Vector2(-0.6, 0.28) * s, 0.42 * s + ow, INK)
			ci.draw_circle(c + Vector2(-0.6, 0.28) * s, 0.42 * s, dark)
			ci.draw_circle(c + Vector2(-0.6, 0.28) * s, 0.2 * s, Color(0.85, 0.87, 0.92))
			ci.draw_circle(c + Vector2(0.68, 0.36) * s, 0.32 * s + ow, INK)
			ci.draw_circle(c + Vector2(0.68, 0.36) * s, 0.32 * s, dark)
			ci.draw_circle(c + Vector2(0.68, 0.36) * s, 0.14 * s, Color(0.85, 0.87, 0.92))
		_:
			var body := PackedVector2Array()
			for k in 17:
				var a := PI + PI * k / 16.0
				body.append(c + Vector2(cos(a) * 0.95, 0.12 + sin(a) * 0.5) * s)
			body.append(c + Vector2(0.95, 0.22) * s)
			body.append(c + Vector2(-0.95, 0.22) * s)
			_poly(ci, body, paint, ow)
			ci.draw_rect(Rect2(c + Vector2(-0.88, -0.7) * s, Vector2(0.4, 0.12) * s), INK)
			ci.draw_line(c + Vector2(-0.68, -0.58) * s, c + Vector2(-0.6, -0.3) * s, INK, ow)
			for p in [Vector2(-0.58, 0.3), Vector2(0.6, 0.3)]:
				ci.draw_circle(c + p * s, 0.3 * s + ow, INK)
				ci.draw_circle(c + p * s, 0.3 * s, dark)
				ci.draw_circle(c + p * s, 0.13 * s, Color(0.85, 0.87, 0.92))


# ------------------------------------------------------------------ track art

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


static func draw_minimap(ci: CanvasItem, r: Rect2, ti: int, col := Color.WHITE, w := 7.0) -> void:
	var o := track_outline(ti)
	var pts := PackedVector2Array()
	for p in o:
		pts.append(r.position + p * r.size)
	ci.draw_polyline(pts, INK, w + 6.0, true)
	ci.draw_polyline(pts, col, w, true)
	ci.draw_circle(pts[0], w * 0.9 + 3.0, INK)
	ci.draw_circle(pts[0], w * 0.9, GOLD)


## A little landscape postcard of the track's theme.
static func draw_track_art(ci: CanvasItem, r: Rect2, ti: int, t := 0.0) -> void:
	var th := Themes.get_theme(ti)
	var hz := r.position.y + r.size.y * 0.56
	var x0 := r.position.x
	var x1 := r.end.x
	var y1 := r.end.y
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(x1, r.position.y), Vector2(x1, hz), Vector2(x0, hz)]),
		PackedColorArray([th["sky_top"], th["sky_top"], th["sky_horizon"], th["sky_horizon"]]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + ti
	if th["stars"] > 0.0:
		for k in 60:
			var p := Vector2(rng.randf_range(x0, x1), rng.randf_range(r.position.y, hz - 10))
			var tw := 0.6 + 0.4 * sin(t * 3.0 + k)
			ci.draw_circle(p, rng.randf_range(1.0, 2.6), Color(1, 1, 1, 0.8 * tw))
		ci.draw_circle(Vector2(x0 + r.size.x * 0.2, r.position.y + r.size.y * 0.2), r.size.y * 0.09, Color(0.95, 0.95, 1.0))
		ci.draw_circle(Vector2(x0 + r.size.x * 0.2 + r.size.y * 0.04, r.position.y + r.size.y * 0.18), r.size.y * 0.08, th["sky_top"])
	else:
		var sp := Vector2(x0 + r.size.x * 0.2, r.position.y + r.size.y * 0.22)
		for k in 4:
			ci.draw_circle(sp, r.size.y * (0.09 + k * 0.05), Color(th["sun_tint"], 0.18))
		ci.draw_circle(sp, r.size.y * 0.08, Color(1, 1, 0.94))
		# puffy clouds
		for k in 3:
			var cp := Vector2(x0 + r.size.x * (0.35 + k * 0.22) + sin(t * 0.3 + k) * 10.0, r.position.y + r.size.y * (0.12 + 0.07 * (k % 2)))
			for j in 4:
				ci.draw_circle(cp + Vector2((j - 1.5) * 22.0, -absf(j - 1.5) * -6.0 - 6.0), 20.0 - absf(j - 1.5) * 4.0, Color(1, 1, 1, 0.85))
	# far mountains / hills
	var far_col: Color = th["peak"] if ti in [1, 2] else (th["rock"] as Color).lerp(th["sky_horizon"], 0.35)
	var hills := PackedVector2Array([Vector2(x0, hz)])
	for k in 25:
		var u := float(k) / 24.0
		var hgt := (0.5 + 0.5 * sin(u * 13.0 + ti * 2.0)) * 0.6 + (0.5 + 0.5 * sin(u * 29.0 + ti)) * 0.4
		if ti == 1:
			hgt = 0.8 if fmod(u * 5.0 + 0.3, 1.0) < 0.55 else 0.35  # mesas
		elif ti == 2:
			hgt = absf(fmod(u * 6.0, 1.0) - 0.5) * 2.0  # peaks
		hills.append(Vector2(x0 + u * r.size.x, hz - hgt * r.size.y * 0.22 - 4.0))
	hills.append(Vector2(x1, hz))
	ci.draw_colored_polygon(hills, far_col)
	# ground
	ci.draw_polygon(PackedVector2Array([Vector2(x0, hz), Vector2(x1, hz), Vector2(x1, y1), Vector2(x0, y1)]),
		PackedColorArray([th["g2"], th["g2"], th["g1"], th["g1"]]))
	if th["water"]:
		var wc := Color(0.25, 0.6, 0.95) if not th.get("water_frozen", false) else Color(0.75, 0.88, 1.0)
		if ti == 3:
			wc = Color(0.12, 0.1, 0.35)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x0, hz + 2), Vector2(x0 + r.size.x * 0.3, hz + 2), Vector2(x0 + r.size.x * 0.12, y1), Vector2(x0, y1)]), wc)
	# road in perspective
	var cx := x0 + r.size.x * 0.55
	var bl := Vector2(cx - r.size.x * 0.34, y1)
	var br := Vector2(cx + r.size.x * 0.34, y1)
	var tl := Vector2(cx - 6.0, hz)
	var tr := Vector2(cx + 6.0, hz)
	for side in [[bl, tl], [br, tr]]:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		for k in 10:
			var f0 := pow(float(k) / 10.0, 0.6)
			var f1 := pow(float(k + 1) / 10.0, 0.6)
			ci.draw_line(a.lerp(b, f0), a.lerp(b, f1), th["barrier_b"] if k % 2 == 0 else th["barrier_a"], lerpf(14.0, 2.0, f0))
	ci.draw_colored_polygon(PackedVector2Array([bl + Vector2(8, 0), br - Vector2(8, 0), tr, tl]), th["road"])
	var lc: Color = th["line"]
	for k in 7:
		var f0 := 1.0 - pow(1.0 - float(k) / 7.0, 1.6)
		var f1 := 1.0 - pow(1.0 - (k + 0.5) / 7.0, 1.6)
		var a := Vector2(cx, y1).lerp(Vector2(cx, hz), f0)
		var b := Vector2(cx, y1).lerp(Vector2(cx, hz), f1)
		ci.draw_line(a, b, lc, lerpf(8.0, 1.5, f0))
	if th["glow"] > 0.0:
		ci.draw_line(bl + Vector2(12, 0), tl, Color(lc, 0.8), 3.0)
		ci.draw_line(br - Vector2(12, 0), tr, Color(lc, 0.8), 3.0)


# ------------------------------------------------------------------ portraits

## Renders a head-and-shoulders picture of every racer once, into textures.
static func ensure_portraits(host: Node) -> void:
	if portraits.size() >= Game.CHARACTERS.size() or DisplayServer.get_name() == "headless":
		return
	var vps: Array[SubViewport] = []
	for i in Game.CHARACTERS.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(300, 300)
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		host.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.8, 0.84, 1.0)
		env.ambient_light_energy = 0.75
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.0
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-28, 160, 0)
		key.light_energy = 1.5
		vp.add_child(key)
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-15, -20, 0)
		rim.light_energy = 0.9
		rim.light_color = Color(1.0, 0.9, 0.8)
		vp.add_child(rim)
		var km := KartModel.new()
		vp.add_child(km)
		km.build(Game.CHARACTERS[i])
		km.animate(0.016, 0.0, 0.0)
		var hp := km.head.global_position
		var cam := Camera3D.new()
		cam.fov = 30.0
		vp.add_child(cam)
		cam.position = hp + Vector3(-0.55, 0.3, -2.6)
		cam.look_at(hp + Vector3(0, -0.12, 0), Vector3.UP)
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


# ------------------------------------------------------------------ widgets

## A selectable glossy card with a springy bounce and a glow when selected.
class Card extends Control:
	signal hovered
	signal clicked(pos: Vector2)
	var base := MenuUI.BLUE
	var radius := 26.0
	var selected := false
	var sel_t := 0.0
	var lift := 1.05
	var content: Callable
	var intro_delay := 0.0
	var interactive := true
	var _s := 1.0
	var _v := 0.0
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _ready() -> void:
		if not interactive:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
		mouse_entered.connect(func() -> void: hovered.emit())

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(e.position)
			accept_event()

	func set_selected(on: bool) -> void:
		if on and not selected:
			_v += 2.2
		selected = on
		z_index = 2 if on else 0

	func intro(delay: float) -> void:
		intro_delay = delay
		_s = 0.6
		modulate.a = 0.0

	func _process(dt: float) -> void:
		_time += dt
		if intro_delay > 0.0:
			intro_delay -= dt
			modulate.a = 0.0
			return
		modulate.a = move_toward(modulate.a, 1.0, dt * 6.0)
		sel_t = move_toward(sel_t, 1.0 if selected else 0.0, dt * 7.0)
		var target := lift if selected else 1.0
		var steps := clampi(int(ceil(dt / 0.008)), 1, 30)
		var h := dt / steps
		for k in steps:
			_v += ((target - _s) * 420.0 - _v * 17.0) * h
			_s += _v * h
		pivot_offset = size * 0.5
		var p := 1.0 + (sin(_time * 5.0) * 0.007 * sel_t)
		scale = Vector2.ONE * _s * p
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var col := base.lightened(0.12 * sel_t)
		var bc := Color(1, 1, 1, 0.6).lerp(MenuUI.GOLD, sel_t)
		MenuUI.draw_gloss(self, r, col, radius, bc, 3.0 + 3.0 * sel_t, sel_t * (0.8 + 0.2 * sin(_time * 4.0)))
		# a soft band of light sweeps across the selected card every couple of seconds
		if sel_t > 0.05 and interactive:
			var ph := fmod(_time * 0.55, 1.0)
			var x := lerpf(-0.35, 1.35, ph) * (size.x + size.y)
			var w := 70.0 + size.x * 0.06
			var band := PackedVector2Array([Vector2(x, 0), Vector2(x + w, 0), Vector2(x + w - size.y, size.y), Vector2(x - size.y, size.y)])
			for poly in Geometry2D.intersect_polygons(band, MenuUI.rounded_poly(r.grow(-4.0), radius - 4.0)):
				draw_colored_polygon(poly, Color(1, 1, 1, 0.13 * sel_t))
		if content.is_valid():
			content.call(self, r)


## Clips its children to a rounded rectangle (used for card artwork).
class Clip extends Control:
	var radius := 18.0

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


## Segmented stat bars that slide to new values.
class Bars extends Control:
	var names: Array = ["SPEED", "ACCEL", "WEIGHT", "HANDLING"]
	var target: Array = [0.5, 0.5, 0.5, 0.5]
	var shown: Array = [0.0, 0.0, 0.0, 0.0]
	const COLS := [Color(1.0, 0.42, 0.3), Color(0.3, 0.85, 1.0), Color(0.78, 0.55, 1.0), Color(0.45, 1.0, 0.5)]
	var _bg: StyleBoxFlat
	var _fills: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg = MenuUI.sbox(Color(0.02, 0.03, 0.12, 0.6), 6)
		for c in COLS:
			_fills.append(MenuUI.sbox(c, 6))

	func set_values(v: Array) -> void:
		target = v.duplicate()

	func _process(dt: float) -> void:
		for i in shown.size():
			shown[i] = lerpf(shown[i], target[i], 1.0 - exp(-9.0 * dt))
		queue_redraw()

	func _draw() -> void:
		var rh := size.y / names.size()
		var x0 := 190.0
		var segs := 10
		var gap := 5.0
		var sw := (size.x - x0 - gap * (segs - 1)) / segs
		for i in names.size():
			var y := i * rh
			MenuUI.text(self, Vector2(0, y + rh * 0.68), names[i], 28, Color.WHITE)
			for s in segs:
				var r := Rect2(x0 + s * (sw + gap), y + rh * 0.2, sw, rh * 0.6)
				draw_style_box(_bg, r)
				var f := clampf(float(shown[i]) * segs - s, 0.0, 1.0)
				if f > 0.02:
					draw_style_box(_fills[i], Rect2(r.position, Vector2(r.size.x * f, r.size.y)))
					draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(maxf(r.size.x * f - 4, 0), r.size.y * 0.3)), Color(1, 1, 1, 0.3))


## Falling paper confetti.
class Confetti extends Control:
	var parts: Array = []
	var t := 0.0
	var loop := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func burst(n := 180) -> void:
		for i in n:
			parts.append({"p": Vector2(randf() * size.x, -randf() * size.y * 0.9 - 20.0),
				"v": Vector2(randf_range(-70, 70), randf_range(140, 320)), "r": randf() * TAU,
				"w": randf_range(-7.0, 7.0), "c": Color.from_hsv(randf(), 0.7, 1.0),
				"s": Vector2(randf_range(12, 20), randf_range(7, 11)), "ph": randf() * TAU})

	func _process(dt: float) -> void:
		t += dt
		for q in parts:
			var p: Vector2 = q["p"]
			p += q["v"] * dt + Vector2(sin(t * 2.0 + q["ph"]) * 50.0 * dt, 0)
			if p.y > size.y + 30.0 and loop:
				p = Vector2(randf() * size.x, -20.0)
			q["p"] = p
			q["r"] += q["w"] * dt
		queue_redraw()

	func _draw() -> void:
		for q in parts:
			var s: Vector2 = q["s"]
			draw_set_transform(q["p"], q["r"], Vector2(1.0, absf(cos(t * 3.0 + q["ph"])) * 0.8 + 0.2))
			draw_rect(Rect2(-s * 0.5, s), q["c"])
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Bottom-right key hints: [arrows] Move  [Enter] Select  [Esc] Back. The Back chip is clickable.
class HelpBar extends Control:
	signal back_pressed
	var entries: Array = []
	var _back_rect := Rect2()
	var _cap: StyleBoxFlat

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_cap = MenuUI.sbox(Color(0.96, 0.97, 1.0), 10)
		_cap.border_color = MenuUI.INK
		_cap.set_border_width_all(3)
		_cap.border_width_bottom = 7

	func set_entries(e: Array) -> void:
		entries = e
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _back_rect.has_point(e.position):
			back_pressed.emit()
			accept_event()

	func _draw() -> void:
		var f := MenuUI.BODY_FONT
		var fs := 28
		var widths: Array = []
		var total := 0.0
		for en in entries:
			var cap_w := 92.0 if en[0] == "arrows" else f.get_string_size(en[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 28.0
			var w: float = cap_w + 12.0 + f.get_string_size(en[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 34.0
			widths.append([cap_w, w])
			total += w
		var x := size.x - total
		_back_rect = Rect2()
		var bg := MenuUI.sbox(Color(0.03, 0.05, 0.16, 0.55), 30)
		draw_style_box(bg, Rect2(x - 22.0, 0, total + 10.0, size.y))
		var cy := size.y * 0.5
		for i in entries.size():
			var en: Array = entries[i]
			var cap_w: float = widths[i][0]
			var r := Rect2(x, cy - 24, cap_w, 46)
			draw_style_box(_cap, r)
			if en[0] == "arrows":
				var c := r.get_center() + Vector2(0, -2)
				for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
					var p: Vector2 = c + d * Vector2(26, 11)
					var n := Vector2(-d.y, d.x)
					draw_colored_polygon(PackedVector2Array([p + d * 7.0, p + n * 6.0, p - n * 6.0]), MenuUI.INK)
			else:
				draw_string(f, Vector2(r.position.x, cy + 6), en[0], HORIZONTAL_ALIGNMENT_CENTER, cap_w, 24, MenuUI.INK)
			MenuUI.text(self, Vector2(x + cap_w + 12.0, cy + 10), en[1], fs, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, 6)
			if en[1] == "Back":
				_back_rect = Rect2(x - 6, 0, widths[i][1], size.y)
			x += widths[i][1]


## The focus ring: glides (springy) from card to card, with a light that runs
## around its edge and an optional bobbing pointer on the left.
class Cursor extends Control:
	var target := Rect2()
	var rect := Rect2()
	var radius := 30.0
	var arrow := true
	var _vp := Vector2.ZERO
	var _vs := Vector2.ZERO
	var _t := 0.0
	var _pop := 0.0
	var _ready_once := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 3

	func go(r: Rect2, rad: float) -> void:
		target = r
		radius = rad
		if not _ready_once:
			_ready_once = true
			rect = Rect2(r.get_center() - r.size * 0.4, r.size * 0.8)
			_pop = 1.0
		else:
			_pop = 0.6

	func _process(dt: float) -> void:
		_t += dt
		_pop = maxf(_pop - dt * 3.0, 0.0)
		var steps := clampi(int(ceil(dt / 0.008)), 1, 30)
		var h := dt / steps
		for k in steps:
			_vp += ((target.position - rect.position) * 260.0 - _vp * 22.0) * h
			_vs += ((target.size - rect.size) * 260.0 - _vs * 22.0) * h
			rect.position += _vp * h
			rect.size += _vs * h
		queue_redraw()

	func _draw() -> void:
		if not _ready_once or rect.size.x < 4.0:
			return
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		var b := StyleBoxFlat.new()
		b.bg_color = Color(0, 0, 0, 0)
		b.draw_center = false
		b.set_corner_radius_all(int(radius))
		b.set_border_width_all(5)
		b.border_color = Color(1, 1, 1, 0.85 + 0.15 * pulse)
		b.shadow_color = Color(MenuUI.GOLD, 0.35 + 0.25 * pulse + 0.3 * _pop)
		b.shadow_size = int(14 + 10 * pulse + 20 * _pop)
		b.anti_aliasing = true
		draw_style_box(b, rect)
		# two sparks chasing each other around the ring
		var poly := MenuUI.rounded_poly(rect.grow(-2.5), radius - 2.5, 5)
		var lens := PackedFloat32Array([0.0])
		for i in range(1, poly.size() + 1):
			lens.append(lens[i - 1] + poly[i - 1].distance_to(poly[i % poly.size()]))
		var total := lens[lens.size() - 1]
		for k in 2:
			var d := fmod(_t * 420.0 + k * total * 0.5, total)
			var i := lens.bsearch(d) - 1
			i = clampi(i, 0, poly.size() - 1)
			var a := poly[i]
			var bb := poly[(i + 1) % poly.size()]
			var seg := maxf(lens[i + 1] - lens[i], 0.001)
			var p := a.lerp(bb, (d - lens[i]) / seg)
			draw_circle(p, 11.0, Color(MenuUI.GOLD, 0.35))
			draw_circle(p, 6.0, Color(1, 1, 0.85, 0.95))
		if arrow:
			var bob := sin(_t * 7.0) * 7.0
			var c := Vector2(rect.position.x - 26.0 + bob, rect.get_center().y)
			var tri := PackedVector2Array([c + Vector2(16, 0), c + Vector2(-10, -17), c + Vector2(-10, 17)])
			var out := PackedVector2Array([c + Vector2(23, 0), c + Vector2(-14, -24), c + Vector2(-14, 24)])
			draw_colored_polygon(out, MenuUI.INK)
			draw_colored_polygon(tri, MenuUI.GOLD)


## The boot screen: our droplet mascot drops in, squashes and smiles, the name pops
## up letter by letter and a bar fills while the menu builds behind it. Then an iris
## opens onto the title.
class Boot extends Control:
	var t := 0.0
	var progress := 0.0
	var status := "Warming up the engines"
	var iris := 0.0
	var _shown := 0.0
	var _landed := false
	var _bubbles: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var r := RandomNumberGenerator.new()
		r.seed = 11
		for i in 26:
			_bubbles.append(Vector4(r.randf(), r.randf(), r.randf_range(6.0, 26.0), r.randf_range(0.04, 0.12)))

	func _process(dt: float) -> void:
		t += dt
		_shown = move_toward(_shown, progress, dt * 1.6)
		if t > 0.58 and not _landed:
			_landed = true
			Game.play_sfx("boot_sting", -3.0)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var sc := minf(w / 1920.0, h / 1080.0)
		var top := Color(0.1, 0.16, 0.5)
		var bot := Color(0.03, 0.04, 0.17)
		var c := Vector2(w * 0.5, h * 0.44)
		if iris <= 0.0:
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), PackedColorArray([top, top, bot, bot]))
			for k in 10:
				draw_circle(c, (520.0 - k * 46.0) * sc, Color(0.35, 0.55, 1.0, 0.03))
			for b in _bubbles:
				var y := fmod(b.y - t * b.w, 1.0)
				if y < 0.0:
					y += 1.0
				var p := Vector2(b.x * w + sin(t * 1.3 + b.x * 20.0) * 12.0 * sc, y * h)
				draw_arc(p, b.z * sc, 0.0, TAU, 20, Color(0.6, 0.8, 1.0, 0.18), 2.5 * sc, true)
				draw_circle(p + Vector2(-0.35, -0.35) * b.z * sc, b.z * 0.22 * sc, Color(1, 1, 1, 0.18))
		else:
			# the iris: a ring of the backdrop colour whose hole grows over the title
			var rad := iris * iris * Vector2(w, h).length() * 0.6
			var thick := Vector2(w, h).length() * 1.2
			draw_arc(c, rad + thick * 0.5, 0.0, TAU, 96, bot, thick, true)
			if iris > 0.85:
				return
		var shrink := 1.0 - clampf(iris * 1.6, 0.0, 1.0)
		# droplet mascot
		var ft := clampf(t / 0.58, 0.0, 1.0)
		var drop_y := -h * 0.6 * (1.0 - ft * ft)
		var lt := maxf(t - 0.58, 0.0)
		var squash := sin(lt * 15.0) * exp(-lt * 4.5) * 0.32 if t > 0.58 else -0.12 * ft
		var sx := (1.0 + squash * 0.6) * shrink
		var sy := (1.0 - squash) * shrink
		var r := 120.0 * sc
		var base := c + Vector2(0, drop_y)
		var body := PackedVector2Array()
		var cols := PackedColorArray()
		for k in 48:
			var a := TAU * k / 48.0
			var rr := r * (1.0 + 0.03 * sin(a * 3.0 + t * 3.0))
			var p := Vector2(cos(a), sin(a)) * rr
			if p.y < 0.0:
				p.y *= 1.0 + 0.35 * pow(absf(cos(a * 0.5 + PI * 0.25)), 6.0)  # a little drip on top
			body.append(base + Vector2(p.x * sx, p.y * sy + r * (1.0 - sy)))
			var shade := clampf(0.5 - p.y / (r * 2.0), 0.0, 1.0)
			cols.append(Color(0.2, 0.75, 1.0).lerp(Color(0.55, 0.95, 1.0), shade))
		var outline := body.duplicate()
		outline.append(body[0])
		draw_polyline(outline, MenuUI.INK, 12.0 * sc * shrink + 0.01, true)
		draw_polygon(body, cols)
		var face := base + Vector2(0, r * (1.0 - sy) + 8.0 * sc * sy)
		draw_circle(face + Vector2(-r * 0.42 * sx, -r * 0.52 * sy), r * 0.2 * shrink, Color(1, 1, 1, 0.55))
		var blink := 0.12 if fmod(t, 3.1) > 3.0 else 1.0
		for side: float in [-1.0, 1.0]:
			var e := face + Vector2(side * r * 0.34 * sx, -r * 0.08 * sy)
			draw_set_transform(e, 0.0, Vector2(1.0, blink))
			draw_circle(Vector2.ZERO, r * 0.15 * shrink, MenuUI.INK)
			draw_circle(Vector2(r * 0.05, -r * 0.05) * shrink, r * 0.05 * shrink, Color.WHITE)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_circle(face + Vector2(side * r * 0.58 * sx, r * 0.18 * sy), r * 0.1 * shrink, Color(1.0, 0.5, 0.6, 0.55))
		draw_arc(face + Vector2(0, r * 0.14 * sy), r * 0.2 * shrink, 0.25, PI - 0.25, 16, MenuUI.INK, 7.0 * sc * shrink + 0.01, true)
		if shrink < 0.05:
			return
		# name, letter by letter
		var text := "STARLIGHT CIRCUIT"
		var fs := int(96 * sc)
		var f := MenuUI.TITLE_FONT
		var total := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := w * 0.5 - total * 0.5
		var ty := c.y + r + 150.0 * sc
		for i in text.length():
			var ch := text[i]
			var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var lt2 := t - 0.85 - i * 0.045
			if lt2 > 0.0 and ch != " ":
				var k := clampf(lt2 / 0.35, 0.0, 1.0)
				var pop := 1.0 + sin(k * PI) * 0.35
				var a := clampf(lt2 * 5.0, 0.0, 1.0) * shrink
				var col: Color = [Color(1.0, 0.82, 0.2), Color(1.0, 0.55, 0.18), Color(1.0, 0.36, 0.5), Color(0.35, 0.85, 1.0), Color(0.55, 1.0, 0.4)][i % 5]
				draw_set_transform(Vector2(x + cw * 0.5, ty - fs * 0.35), 0.0, Vector2.ONE * pop * k)
				draw_string_outline(f, Vector2(-cw * 0.5, fs * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(16 * sc) + 1, Color(MenuUI.INK, a))
				draw_string(f, Vector2(-cw * 0.5, fs * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			x += cw
		# loading bar
		var ba := clampf((t - 1.2) * 3.0, 0.0, 1.0) * shrink
		if ba <= 0.0:
			return
		var bw := 560.0 * sc
		var br := Rect2(Vector2(w * 0.5 - bw * 0.5, ty + 70.0 * sc), Vector2(bw, 22.0 * sc))
		draw_style_box(MenuUI.sbox(Color(0.0, 0.0, 0.0, 0.35 * ba), 11.0 * sc), br.grow(4.0 * sc))
		var fill := Rect2(br.position, Vector2(maxf(br.size.x * _shown, br.size.y), br.size.y))
		draw_style_box(MenuUI.sbox(Color(MenuUI.GOLD, ba), 11.0 * sc), fill)
		draw_rect(Rect2(fill.position + Vector2(6, 3) * sc, Vector2(maxf(fill.size.x - 12.0 * sc, 0.0), fill.size.y * 0.3)), Color(1, 1, 1, 0.35 * ba))
		var dots := ".".repeat(int(t * 3.0) % 4)
		var bf := MenuUI.BODY_FONT
		var bs := int(30 * sc)
		draw_string(bf, Vector2(br.position.x, br.end.y + 48.0 * sc), status + dots, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, bs, Color(0.8, 0.9, 1.0, 0.85 * ba))
