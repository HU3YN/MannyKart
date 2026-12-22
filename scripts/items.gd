class_name Items
extends RefCounted
## Item meshes shared by the HUD preview, item boxes and projectiles.
## All designs are original to Manny Kart:
##   rocket  - Zap Rocket: homes in on the kart ahead
##   goo     - Goo Blob: sticky puddle dropped behind you
##   jelly   - Turbo Jelly: quick boost
##   mega    - Mega Jelly: long boost (back of the pack only)
##   shield  - Bubble Shield: blocks one hit for 10 seconds

##   pulse   - Pulse Pop: short-range shockwave
##   magnet  - Flux Magnet: turns nearby enemy hazards into boost
##   twin    - Twin Turbo: a pair of independently timed boosts

const PULSE_RADIUS := 7.
const MAGNET_RADIUS := 14.
const NAMES := {
	"rocket": "Zap Rocket", "goo": "Goo Blob", "jelly": "Turbo Jelly",
	"mega": "Mega Jelly", "shield": "Bubble Shield",
	"pulse": "Pulse Pop", "magnet": "Flux Magnet", "twin": "Twin Turbo",
}


static func rocket_model() -> Node3D:
	var n := Node3D.new()
	# satin painted-toy finish: rich colour, broad soft highlights, no mirror gloss
	var body := U.mat(Color(0.08, 0.78, 0.95), 0.55, 0.0, 0.0, 0.3)
	var nose := U.mat(Color(1.0, 0.96, 0.94), 0.55, 0.0, 0.0, 0.3)
	var fin := U.mat(Color(1.0, 0.78, 0.08), 0.6, 0.0, 0.0, 0.25)
	var band := U.mat(Color(1.0, 0.3, 0.55), 0.6, 0.0, 0.0, 0.25)
	# points along -Z
	n.add_child(U.mesh_node(U.capsule(0.22, 1.1), body, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
	n.add_child(U.mesh_node(U.cyl(0.0, 0.2, 0.45, 16), nose, Vector3(0, 0, -0.68), Vector3(-PI / 2, 0, 0)))
	for k in 3:
		var a := TAU * k / 3.0
		n.add_child(U.mesh_node(U.box(Vector3(0.04, 0.32, 0.4)), fin, Vector3(sin(a) * 0.25, cos(a) * 0.25, 0.38), Vector3(0, 0, -a)))
	# a coloured band behind the nose and a nozzle ring at the back
	n.add_child(U.mesh_node(U.cyl(0.235, 0.235, 0.12, 20), band, Vector3(0, 0, -0.3), Vector3(PI / 2, 0, 0)))
	n.add_child(U.mesh_node(U.cyl(0.16, 0.2, 0.14, 16), fin, Vector3(0, 0, 0.62), Vector3(PI / 2, 0, 0)))
	n.add_child(U.mesh_node(U.sphere(0.12, 12, 6), U.emissive(Color(0.4, 1.0, 1.0), 4.0), Vector3(0, 0, 0.6)))
	return n


static func goo_model() -> Node3D:
	var n := Node3D.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/goo.gdshader")
	n.add_child(U.mesh_node(U.sphere(0.85, 24, 12), m, Vector3(0, 0.12, 0), Vector3.ZERO, Vector3(1.25, 0.32, 1.1)))
	n.add_child(U.mesh_node(U.sphere(0.35, 16, 8), m, Vector3(0.45, 0.2, 0.25), Vector3.ZERO, Vector3(1, 0.6, 1)))
	n.add_child(U.mesh_node(U.sphere(0.28, 16, 8), m, Vector3(-0.5, 0.18, -0.3), Vector3.ZERO, Vector3(1, 0.6, 1)))
	# goofy eyes
	for s in [-1.0, 1.0]:
		n.add_child(U.mesh_node(U.sphere(0.13, 12, 6), U.mat(Color.WHITE, 0.2), Vector3(s * 0.2, 0.38, -0.3)))
		n.add_child(U.mesh_node(U.sphere(0.06, 8, 4), U.mat(Color(0.05, 0.05, 0.05), 0.4), Vector3(s * 0.2, 0.42, -0.41)))
	return n


## One shared rounded die. Local UVs keep each enamel face upright.
static var _box: ArrayMesh

static func prize_mesh() -> ArrayMesh:
	if _box:
		return _box
	var mb := MB.new()
	const GRID := [-1., -.92, -.84, -.76, -.68, .68, .76, .84, .92, 1.]
	var stride := GRID.size()
	for face: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var up := Vector3.UP if face.y == 0. else Vector3.FORWARD
		var right := up.cross(face)
		for y in stride:
			for x in stride:
				var p: Vector3 = face + right * GRID[x] + up * GRID[y]
				var core := p.clampf(-.68, .68)
				var n := (p - core).normalized()
				var i := mb.add((core + n * .32) * .64, n, Vector2(GRID[x], GRID[y]))
				if x and y:
					mb.quad(i - stride - 1, i - stride, i, i - 1)
		_add_badge(mb, face, right, up)
	_box = mb.commit()
	return _box


# A curved gold question mark on each face. The black vertex tag selects the
# badge finish in item_box.gdshader, so the whole die stays a single surface.
static func _add_badge(mb: MB, face: Vector3, right: Vector3, up: Vector3) -> void:
	var hook := PackedVector2Array()
	for i in 20:
		var a := PI - 1.225 * PI * i / 19.
		hook.append(Vector2(.215 * cos(a), .235 + .215 * sin(a)))
	hook.append_array([Vector2(.065,.014), Vector2(.016,-.021), Vector2(-.009,-.054),
			Vector2(-.018,-.088), Vector2(-.018,-.133)])
	for i in hook.size():
		var tangent := (hook[mini(i + 1, hook.size()-1)] - hook[maxi(i - 1, 0)]).normalized()
		var across := tangent.orthogonal()
		# Half-round cross section, with a cap at either end.
		var start := -4 if i == 0 else 0
		var end := 4 if i == hook.size()-1 else 0
		for j in range(start, end+1):
			var a := j * PI / 8.
			_badge_strip(mb, face, right, up, hook[i], across * cos(a), tangent * sin(a),
					.111, i == 0 and j == start)
	for j in range(-5, 6):
		var a := j * PI / 10.
		_badge_strip(mb, face, right, up, Vector2(-.018,-.424), Vector2.RIGHT * cos(a),
				Vector2.UP * sin(a), .132, j == -5)


static func _badge_strip(mb: MB, face: Vector3, right: Vector3, up: Vector3, center: Vector2,
		across: Vector2, offset: Vector2, radius: float, first: bool) -> void:
	const STEPS := 8
	for k in STEPS + 1:
		var a := PI * k / STEPS
		var normal := offset + across * cos(a)
		var uv := center + radius * normal
		uv.x += .12 * uv.y
		var h := across.length() * sin(a)
		var point := right * uv.x + up * uv.y + face * (.996 + radius * .86 * h)
		var n := right * normal.x + up * (normal.y - .12 * normal.x) + face * h / .86
		var v := mb.add(point * .64, n.normalized(), uv, Color.BLACK)
		if not first and k > 0:
			mb.quad(v-STEPS-2, v-STEPS-1, v, v-1)
