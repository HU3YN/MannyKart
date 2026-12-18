extends "res://scripts/tracks/horizons/builder.gd"
## Starway is an opt-in world. Pass Route.course() and a TrackData built from
## its control array. For the secondary network use Route.fit_open first.
const Route = preload("res://scripts/tracks/starway/route.gd")
var obstacles: Array[Vector3] = [] # XZ position and footprint radius in metres.
var routes: Array[PackedVector3Array] = []
var _cut := {}
var _guide := PackedVector2Array()

func build(parent: Node3D, track: TrackData, definition: Dictionary) -> void:
	routes.clear()
	obstacles.clear()
	_cut.clear()
	_guide.clear()
	for i in range(0,track.n,6):
		var p := Vector2(track.pts[i].x,track.pts[i].z)
		_guide.append(p)
		if not definition.explore:
			var depth := 0.
			for s in definition.crossings:
				if i >= s[1] and i < s[1]+s[2]:
					depth = 20.*sin(PI*(i-s[1])/s[2])
			var cell := Vector2i((p/4.).round())
			for dx in range(-6,7):
				for dz in range(-6,7):
					var key := cell+Vector2i(dx,dz)
					var d := p.distance_to(Vector2(key)*4.)
					if d < 25.:
						var amount := (4.6+depth)*(1.-smoothstep(16.,25.,d))
						_cut[key] = maxf(amount,_cut.get(key,0.))
	super(parent,track,definition)

func _build_terrain() -> void:
	var mat := _shader_mat("res://assets/tracks/starway/meadow.gdshader")
	for tx in range(-4,4):
		for tz in range(-4,4):
			var mb := MB.new()
			for j in 33:
				for i in 33:
					var cell := Vector2i(tx*32+i,tz*32+j)
					var p := Vector2(cell)*4.
					var y := Route.ground(p)-.135-float(_cut.get(cell,0.))
					var k := mb.add(Vector3(p.x,y,p.y),Route.normal(p))
					if i and j:
						mb.quad(k-34,k-33,k,k-1)
			_add_mesh(mb.commit(),mat,"Hills",false)
	if def.explore:
		for arm in Route.SPOKES:
			_spur(Route.point(arm))

func _spur(end: Vector2) -> void:
	var path := PackedVector3Array()
	var mb := MB.new()
	var count := ceili(end.length()/2.)
	var n := end.orthogonal().normalized()
	var colors := ["f6bc4c","fbf5ce","c67f55","c67f55","fbf5ce","f6bc4c"]
	for j in count+1:
		var c := end*float(j)/count
		path.append(Vector3(c.x,Route.ground(c),c.y))
		for i in 6:
			var p: Vector2 = c+n*[-6.,-5.55,-5.25,5.25,5.55,6.][i]
			var at := Vector3(p.x,Route.ground(p)-.037,p.y)
			var k := mb.add(at,Route.normal(p),Vector2.ZERO,lin(Color(colors[i])))
			if i and j:
				mb.quad(k-7,k-6,k,k-1)
	routes.append(path)
	_add_mesh(mb.commit(),U.vcol_mat(.7),"Causeway",false)

func _build_barriers() -> void:
	if not def.explore: super()

func _build_verges() -> void:
	if not def.explore: super()

func _build_water() -> void:
	pass

func _build_scenery() -> void:
	if not def.explore:
		preload("res://scripts/tracks/horizons/crossings.gd").new().build(self)
		_build_chevrons()
	preload("res://scripts/tracks/starway/districts.gd").new().build(self)

func clear_site(p:Vector2, radius:float) -> bool:
	if p.length() < 23.+radius: return false
	for v in _guide:
		if p.distance_squared_to(v) < pow(radius+19.,2.): return false
	for arm in Route.SPOKES:
		if Geometry2D.get_closest_point_to_segment(p,Vector2.ZERO,Route.point(arm)).distance_to(p)<9.+radius:
			return false
	for t in Route.TARGETS:
		if p.distance_to(t) < radius+8.: return false
	for other in obstacles:
		if p.distance_to(Vector2(other.x,other.y)) < radius+other.z: return false
	obstacles.append(Vector3(p.x,p.y,radius))
	return true

func _build_road() -> void:
	super()
	var road := _shader_mat("res://assets/tracks/starway/pavement.gdshader")
	for part in root.get_children():
		if part is MeshInstance3D and part.name.begins_with("Road"):
			part.material_override = road
