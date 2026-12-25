extends Control
## Shared art for course inspection and the race load. The route is sampled from
## the racing line once per destination, never rebuilt in the draw loop.
signal browse(step: int)

const INK := Color("06122a")
const GOLD := Color("ffce54")
const WHITE := Color("fffaf0")
const FEATURES := {
	"glide": Color("62f7c1"), "jump": Color("ffaf4b"),
	"dive": Color("4cceff"), "cannon": Color("ff749b")
}
const MAP := Rect2(1454, 538, 338, 338)
const NAV := Vector2(64, 540)

var preview := false
var progress := 0.
var elapsed := 0.
var course := 0
var title := ""
var event := ""
var cup := ""
var tip := ""
var distance := ""
var photo: Texture2D
var _previous: Texture2D
var _previous_ease := 0.
var route := PackedVector2Array()
var spans: Array = []
var features: Array = []
var title_size := 134
var accent: Color


func setup(card: Dictionary, interactive := false) -> void:
	if interactive and photo:
		_previous = photo
		_previous_ease = MenuUI.ease_out(elapsed / 8.)
	preview = interactive
	mouse_filter = MOUSE_FILTER_STOP if preview else MOUSE_FILTER_IGNORE
	elapsed = 0.
	progress = 0.
	course = int(card.track)
	title = str(card.title).to_upper()
	event = str(card.mode).to_upper()
	cup = Game.cup_name(Game.cup_of(course)).to_upper()
	if Game.mode == "gp":
		event = event.replace(cup, "GRAND PRIX")
	elif course == Game.FREE_DRIVE_TRACK:
		event = "EXPLORATION"
	accent = MenuUI.track_color(course)
	photo = MenuUI.track_still(course)
	title_size = 134
	while title_size > 60 and MenuUI.text_width(title, title_size, "display") > 1240.:
		title_size -= 2
	distance = MenuUI.track_km(course).to_upper()
	route = Transform2D(0., MAP.size, 0., MAP.position) * MenuUI.track_outline(course)
	spans.clear()
	features.clear()
	var crossings: Array = Game.track_def(course).get("crossings", [])
	for s in crossings:
		# Outline vertices occur every six metres. Include both span boundaries.
		var start := clampi(roundi(s[1] / MenuUI.OUTLINE_STEP), 0, route.size() - 2)
		var end := clampi(roundi((s[1] + s[2]) / MenuUI.OUTLINE_STEP), start + 1, route.size() - 1)
		spans.append([FEATURES[s[0]], route.slice(start, end + 1)])
		if s[0] not in features:
			features.append(s[0])
	tip = _course_tip(crossings)
	queue_redraw()


func _course_tip(crossings: Array) -> String:
	if course == Game.FREE_DRIVE_TRACK:
		return "Take the inner roads to find all 12 stars."
	if course == Game.STARWAY_TRACK and Game.mode == "single":
		return "Stay in the top 16 at the first cut and the top 8 at the second."
	if Game.mode == "sprint":
		return "One lap from eighth. Press the accelerator on the last light for a rocket start."
	if Game.mode == "turbo":
		return "Save your second Twin Turbo charge for the next corner exit."
	if not crossings.is_empty():
		var first: Array = crossings[0]
		var advice := {
			"jump": "Square up before the lip.",
			"dive": "Line up for the underwater section.",
			"glide": "Aim for the first ring before takeoff.",
			"cannon": "Line up with the rings on approach."
		}
		return "%s in %d m. %s" % [str(first[0]).capitalize(), first[1], advice[first[0]]]
	return "Press the accelerator on the last light for a rocket start."


func _process(dt: float) -> void:
	elapsed += dt
	if elapsed >= .3:
		_previous = null
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if not preview or not e is InputEventMouseButton or not e.pressed:
		return
	var p: Vector2 = e.position - (size - Vector2(1920, 1080)) * .5
	if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		browse.emit(1)
	elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
		browse.emit(-1)
	elif e.button_index == MOUSE_BUTTON_LEFT and absf(p.y - NAV.y) < 90.:
		if p.x < 135.: browse.emit(-1)
		if p.x > 1785.: browse.emit(1)


func _shade(rect: Rect2, top: float, bottom: float) -> void:
	var a := Color(INK, top)
	var b := Color(INK, bottom)
	draw_polygon([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)], [a, a, b, b])


func _label(pos: Vector2, text: String, px: int, color: Color, style := "caps") -> void:
	MenuUI.text(self, pos, text, px, color, HORIZONTAL_ALIGNMENT_LEFT, -1, style)


func _draw_photo(texture: Texture2D, ease: float, opacity: float) -> void:
	MenuUI.draw_cover(self, texture, Rect2(Vector2.ZERO, size), lerpf(1.08, 1.01, ease),
			Vector2(lerpf(-.48, .32, ease), .05), Color(Color.WHITE, opacity))


func _draw() -> void:
	if route.is_empty():
		return
	if _previous:
		_draw_photo(_previous, _previous_ease, 1.)
	_draw_photo(photo, MenuUI.ease_out(elapsed / 8.), smoothstep(0., .3, elapsed) if _previous else 1.)
	# Canvas-items stretch expands the viewport on wide and tall displays.
	var margin := (size - Vector2(1920, 1080)) * .5
	_shade(Rect2(0, 0, size.x, margin.y + 257.), .68, 0.)
	_shade(Rect2(0, margin.y + 338, size.x, 620), 0., .96)
	draw_rect(Rect2(0, margin.y + 958, size.x, size.y - margin.y - 958), Color(INK, .96))
	draw_set_transform(margin)
	var reveal := MenuUI.ease_out(elapsed / .45)
	var x := 106. - 56. * (1. - reveal)
	# The slanted number tab stays in the same place while browsing a cup.
	draw_colored_polygon([Vector2(x+17,70), Vector2(x+114,70), Vector2(x+96,128), Vector2(x,128)], GOLD)
	_label(Vector2(x+25,115), "%02d" % (course + 1), 44, INK, "place")
	for i in 2:
		var dx := x + 105 + i * 15
		draw_colored_polygon([Vector2(dx+18,70), Vector2(dx+27,70), Vector2(dx+9,128), Vector2(dx,128)], Color(GOLD, 1.-i*.45))
	_label(Vector2(x+165,113), cup, 31, Color(INK,.65))
	_label(Vector2(x+165,111), cup, 31, WHITE)
	if preview:
		for side in [-1, 1]:
			var center := Vector2(NAV.x if side == -1 else 1920. - NAV.x, NAV.y)
			draw_circle(center, 38., Color(INK,.78), true,-1,true)
			MenuUI.chevron(self, center, 14., side, WHITE, 5.)
	var drop := 36. * (1. - reveal)
	var detail := MenuUI.ease_out((elapsed - .1) / .42)
	_label(Vector2(111, 666 + drop), event, 26, Color(INK, .65 * reveal))
	_label(Vector2(111, 664 + drop), event, 26, Color(GOLD, reveal))
	var pos := Vector2(102, 803 + drop)
	var font := MenuUI.style_font("display", title_size)
	draw_string_outline(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, 10, Color(INK, .35*reveal))
	_label(pos + Vector2(0, 6), title, title_size, Color(INK,.88*reveal), "display")
	_label(pos, title, title_size, Color(WHITE,reveal), "display")
	_draw_legend(detail)
	_draw_route(detail)
	draw_set_transform(margin)
	draw_rect(Rect2(106, 956, 1708, 2), Color(WHITE,.23))
	_label(Vector2(106, 1024), "PIT TIP", 20, GOLD)
	_label(Vector2(246, 1024), tip, 25, WHITE, "strong")
	if not preview:
		_draw_load()
	draw_set_transform(Vector2.ZERO)


func _draw_legend(a: float) -> void:
	var free := course == Game.FREE_DRIVE_TRACK
	var length_label := "OPEN ROADS" if free else distance
	_label(Vector2(111,884), length_label, 28, Color(WHITE,a))
	var x := 165. + MenuUI.text_width(length_label, 28, "caps")
	if features.is_empty():
		_label(Vector2(x,884), "12 STARS" if free else "CLASSIC CIRCUIT", 24, Color(MenuUI.PAPER2,a))
	for feature in features:
		var label: String = feature.to_upper()
		draw_line(Vector2(x,884), Vector2(x+11,862), Color(FEATURES[feature],a), 11.,true)
		_label(Vector2(x+30,884), label, 24, Color(WHITE,a))
		x += MenuUI.text_width(label, 24, "caps") + 82.


func _draw_route(a: float) -> void:
	if a < .01: return
	draw_set_transform(Vector2(40. * (1.-a),0) + (size - Vector2(1920,1080)) * .5)
	draw_polyline(route, Color(INK,.86*a), 21., true)
	draw_polyline(route, Color(WHITE,a), 10., true)
	for span in spans:
		draw_polyline(span[1], Color(span[0],a), 11., true)
	var phase := fmod(elapsed / 7., 1.) * (route.size() - 1)
	var i := int(phase)
	var point := route[i].lerp(route[i+1], phase-i)
	draw_circle(route[0], 10., Color(INK,a), true,-1,true)
	draw_circle(route[0], 6., Color(GOLD,a), true,-1,true)
	draw_circle(point, 23. + 4.*sin(elapsed * 6.), Color(GOLD,.24*a),true,-1,true)
	draw_circle(point, 16., Color(INK,a),true,-1,true)
	draw_circle(point, 11., Color(GOLD,a),true,-1,true)
	draw_circle(point, 5., Color(WHITE,a),true,-1,true)


func _draw_load() -> void:
	var x := 106. + 1708.*progress
	draw_rect(Rect2(106, 954, x-106, 6), accent)
	MenuUI.star(self, Vector2(x,957), 13., WHITE)
	var label := "READY" if progress >= .999 else "LOADING"
	MenuUI.text(self, Vector2(1450,1024), label, 21, WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 300, "caps")
	for i in 3:
		var a := .58 + .42 * cos(elapsed * 6. - i * 1.3)
		draw_line(Vector2(1770+i*16,1024), Vector2(1777+i*16,1004), Color(accent,a), 8., true)
