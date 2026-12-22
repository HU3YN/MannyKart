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


# Track and HUD models are built from the same Blender source. A single
# coloured surface per projectile shares one material across the field.
const ROCKET := preload("res://assets/models/items/rocket.glb")
const GOO := preload("res://assets/models/items/goo.glb")
static var _rocket_mat: ShaderMaterial
static var _goo_mat: ShaderMaterial


static func rocket_model() -> Node3D:
	if not _rocket_mat:
		_rocket_mat = ShaderMaterial.new()
		_rocket_mat.shader = preload("res://shaders/rocket.gdshader")
	return _projectile_model(ROCKET, _rocket_mat)


static func goo_model() -> Node3D:
	if not _goo_mat:
		_goo_mat = ShaderMaterial.new()
		_goo_mat.shader = preload("res://shaders/goo.gdshader")
	return _projectile_model(GOO, _goo_mat)


static func _projectile_model(scene: PackedScene, mat: Material) -> Node3D:
	var model := scene.instantiate() as Node3D
	var mesh := model.get_child(0) as MeshInstance3D
	mesh.material_override = mat
	return model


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


# A narrow annulus instead of a full transparent disc. UV.y goes from
# the inside to the outside so the shader can reverse the wave direction.
static var _wave: ArrayMesh

static func wave_mesh() -> ArrayMesh:
	if _wave:
		return _wave
	var mb := MB.new()
	const SEGMENTS := 96
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		var radial := Vector3(cos(t * TAU), 0., sin(t * TAU))
		mb.add(radial * .69, Vector3.UP, Vector2(t,0.))
		var n := mb.add(radial, Vector3.UP, Vector2(t,1.))
		if i > 0:
			mb.quad(n-3,n-2,n,n-1)
	_wave = mb.commit()
	return _wave
