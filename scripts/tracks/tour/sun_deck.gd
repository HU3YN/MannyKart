extends RefCounted
## Local x faces the road. Each terrace follows a short section of the
## straight so the rail sits on the verge even as the road rises.
const CREAM := "ffdfa9"
const STONE := "d47c60"
const GILT := "efae4b"
const INK := "173146"
const JADE := "007f80"
const LINEN := "ffefce"
const CORAL := "bf413a"
const FANS := preload("res://shaders/bay_fans.gdshader")
var compact := false
var plaster := ShaderMaterial.new()
var branches := ShaderMaterial.new()
var petals := ShaderMaterial.new()
var b: TrackBuilder
var rng := RandomNumberGenerator.new()
var frame := Transform3D.IDENTITY
var walls := MB.new()
var brass := MB.new()
var silk := MB.new()
var beds: Array[Transform3D] = []
var trees: Array[Transform3D] = []
var groups := [[],[],[]]
var shirts := [[],[],[]]


func build(builder: TrackBuilder) -> void:
	b = builder
	plaster.shader = preload("res://assets/tracks/tour/promenade.gdshader")
	branches.shader = preload("res://assets/tracks/tour/breeze.gdshader")
	branches.set_shader_parameter("palm",true)
	petals.shader = branches.shader
	rng.seed = b.def.seed + 392
	for i in range(10,82,9):
		frame = Transform3D(b._flat_frame(i),b.td.point_at(i,-b.td.hw[i]-TrackData.SHOULDER-2.25))
		_terrace(i)
	# Finish the grid as a separate batch so it disappears behind the camera.
	# The promenade has a lower three-row gallery and lighter crowd meshes.
	_emit()
	compact = true
	for i in range(78,230,9):
		var edge := b.td.hw[i] + TrackData.SHOULDER
		var facing := b._flat_frame(i).rotated(Vector3.UP,PI)
		frame = Transform3D(facing,b.td.point_at(i,edge+.64))
		var rear := frame * Vector3(-8.,0.,0.)
		if b.track_dist_at(rear.x,rear.z) > edge + 6.:
			_terrace(i)
	# Coping, posts and hanging baskets break up the promenade but leave
	# the sightline over the sea open between the piers.
	for i in range(84,282,3):
		var at := b.td.point_at(i,-b.td.hw[i]-TrackData.SHOULDER-.32)
		frame = Transform3D(b._flat_frame(i),at)
		_box(walls,Vector3(0,.42,0),Vector3(.78,.14,3.1),CREAM)
		_box(walls,Vector3(0,.72,0),Vector3(.42,.65,.44),STONE)
		_box(walls,Vector3(0,.996,0),Vector3(.66,.14,3.12),LINEN)
		if i%15 == 0:
			beds.append(frame*Transform3D(Basis.from_scale(Vector3(1.08,1.67,1.4)),Vector3(.15,.79,0)))
	# Short planters against the approach wall, on both sides of the line.
	for station in range(-66,105,6):
		var i := b.td.widx(station)
		for side: int in [-1,1]:
			if (side < 0 and station > 4) or (side > 0 and station > 73):
				continue
			var point := b.td.point_at(i,side*(b.td.hw[i]+TrackData.SHOULDER+1.35))
			beds.append(Transform3D(b._flat_frame(i).scaled_local(Vector3(1.1,1.1,1.45)),point+Vector3.UP*.03))
	_emit()


func _emit() -> void:
	var stand := b._add_mesh(walls.commit(),plaster,"SunDeck")
	stand.visibility_range_end = 260.
	var gilt := StandardMaterial3D.new()
	gilt.vertex_color_use_as_albedo = true
	gilt.metallic = .46
	gilt.roughness = .5
	b._add_mesh(brass.commit(),gilt,"TerraceRails",false).visibility_range_end = 166.
	b._add_mesh(silk.commit(),b._vmat(.77,true),"PleatedSilk",false).visibility_range_end = 185.
	var fans := ShaderMaterial.new()
	fans.shader = FANS
	for species in groups.size():
		var crowd := b._multi(_fan(species),groups[species],shirts[species],fans,false,true)
		crowd.visibility_range_end = 125. if Game.graphics != 0 else 86.
		crowd.extra_cull_margin = .45
	b._multi(_flowers(),beds,[],petals,false).visibility_range_end = 102.
	b._multi(_palm(),trees,[],branches).visibility_range_end = 198.
	walls = MB.new()
	brass = MB.new()
	silk = MB.new()
	groups = [[],[],[]]
	shirts = [[],[],[]]
	beds = []
	trees = []


func _box(m: MB, p: Vector3, size: Vector3, color: String, rot := Basis.IDENTITY) -> void:
	var ax := frame.basis * rot
	b._box(m,frame*p,ax.x*size.x*.5,ax.y*size.y*.5,ax.z*size.z*.5,Color(color).srgb_to_linear())


func _terrace(i: int) -> void:
	# The deep red and navy step faces keep gaps between the spectators in shade.
	for row in (3 if compact else 5):
		var h := 1.34+.91*row
		var x := -.84-row*1.49
		_box(walls,Vector3(x,h*.5-2.6,0),Vector3(1.57,h+5.2,9.26),"773f36" if row else STONE)
		_box(walls,Vector3(x,h,0),Vector3(1.66,.17,9.23),CREAM)
		_box(walls,Vector3(x-.05,h+.24,0),Vector3(.92,.38,9.),INK)
		for j in 7:
			var z := (j-3)*1.21+.18*(row%2)
			var species := rng.randi_range(0,2)
			var size := rng.randf_range(.87,1.12)
			var turn := Basis(Vector3.UP,rng.randf_range(-.4,.45)).scaled(Vector3.ONE*size)
			var pos := Vector3(x+rng.randf_range(-.13,.23),h+.17,z+rng.randf_range(-.09,.09))
			groups[species].append(frame*Transform3D(turn,pos))
			var shirt: String = [JADE,LINEN,CORAL,"ea953b","576da7","076361"][rng.randi()%6]
			shirts[species].append(Color(shirt).srgb_to_linear())
	# Bronze rails and deeply gathered two-colour pennant swags.
	for y in [1.44,1.69,2.22]:
		_box(brass,Vector3(.048,y,0),Vector3(.095,.1,9.34),GILT)
	for z in [-4.5,0.,4.5]:
		_box(brass,Vector3(.06,1.76,z),Vector3(.1,1.09,.1),GILT)
	for z in [-2.25,2.25]:
		_swag(z)
		beds.append(frame*Transform3D(Basis.from_scale(Vector3(.82,1.04,.86)),Vector3(.3,.92,z-2.18)))
	# Recessed windows, arches, pilasters and tiered cornices behind the fans.
	_box(walls,Vector3(-8.62,3.,0.),Vector3(2.1,18.,9.5),STONE)
	for z in [-2.25,2.25]:
		_box(walls,Vector3(-7.51,7.42,z),Vector3(.19,4.72,3.67),INK)
		_box(brass,Vector3(-7.37,7.55,z),Vector3(.09,4.87,.1),GILT)
		_box(brass,Vector3(-7.37,8.64,z),Vector3(.09,.12,3.61),GILT)
		if compact:
			_canopy(z,JADE if i%2 else CORAL)
		for j in 20:
			var a := PI*(j+.5)/20.
			var radial := Vector3(0,sin(a),cos(a))
			var rot := Basis(Vector3.RIGHT,-a)
			var center := Vector3(-7.45,9.77,z)
			_box(walls,center+radial*.91,Vector3(.22,.32,1.85),INK,rot)
			_box(walls,center+radial*1.89,Vector3(.44,.36,.25),CREAM,rot)
	for z in [-4.49,0.]:
		_box(walls,Vector3(-7.34,7.,z),Vector3(.56,6.1,.61),CREAM)
		_box(walls,Vector3(-7.01,9.68,z),Vector3(.27,.42,.88),GILT)
		_box(walls,Vector3(-7.01,7.57,z),Vector3(.12,3.6,.18),STONE)
	for k in 4:
		_box(walls,Vector3(-8.,11.94+k*.23,0),Vector3(2.8+.38*k,.25,9.6),[CREAM,STONE,CREAM,GILT][k])
	_box(walls,Vector3(-7.49,13.05,0),Vector3(1.,.99,9.6),STONE)
	_box(walls,Vector3(-7.49,13.62,0),Vector3(1.24,.19,9.6),CREAM)
	_box(brass,Vector3(-7.13,14.68,-4.14),Vector3(.105,4.1,.105),GILT)
	_box(silk,Vector3(-7.13,16.,-3.),Vector3(.04,1.21,2.23),JADE if i%2 else CORAL)
	if compact:
		# Alternate flowering balconies with palms near the rail.
		var height := rng.randf_range(.65,.92)
		if i%2:
			trees.append(frame*Transform3D(Basis(Vector3.UP,float(i)).scaled(Vector3(height,height*.9,height)),Vector3(-.22,.5,4.36)))
		_box(walls,Vector3(-.52,1.67,-4.23),Vector3(.85,3.54,.6),STONE)
		_box(walls,Vector3(-.52,3.38,-4.23),Vector3(.92,.25,.89),CREAM)
		for h in [2.14,3.02,3.75]:
			beds.append(frame*Transform3D(Basis.from_scale(Vector3(.9,1.46,.94)),Vector3(-.39,h,-4.23)))
	elif i%2:
		trees.append(frame*Transform3D(Basis(Vector3.UP,float(i)).scaled(Vector3.ONE*rng.randf_range(.83,1.15)),Vector3(-5.,.1,-4.3)))
	for j in 3:
		beds.append(frame*Transform3D(Basis.from_scale(Vector3(1.2,1.04,1.45)),Vector3(-7.,12.6,j*3.-3.)))


# Segmented canvas rolls over the valance rail above each pair of windows.
func _canopy(z: float, dye: String) -> void:
	for j in 9:
		var color := LINEN if j%2 else dye
		var at := Vector3(-7.28,7.39,z+(j-4)*.43)
		for angle in [.12,.39,.87]:
			var tilt := Basis(Vector3.BACK,-angle)
			var step := tilt.x*1.47
			_box(walls,at+step*.5,Vector3(1.49,.077,.431),color,tilt)
			at += step
		_box(walls,at-Vector3.UP*.156,Vector3(.085,.34,.431),color)
	_box(walls,Vector3(-7.,5.1,z),Vector3(.94,.54,4.),CREAM)
	for d in [-1.,1.]:
		beds.append(frame*Transform3D(Basis.from_scale(Vector3(.91,.93,1.16)),Vector3(-6.61,5.45,z+d)))


func _swag(z: float) -> void:
	for strip in 3:
		var shade := Color(LINEN if strip == 1 else JADE).srgb_to_linear()
		var steps := 12 if compact else 32
		for j in steps+1:
			var u := float(j)/steps
			var arc := sin(PI*u)
			for k in 2:
				var t := (strip+k)/3.
				var depth := sin(t*PI*6.-.38)
				var y := 2.17 - arc*(.93+.77*t) - .068*t
				var p := Vector3(.175+arc*(.22+.082*depth),y,z+4.5*(u-.5))
				var n := Vector3(1.,cos(t*PI*6.)*.65,cos(PI*u)*.5).normalized()
				var index := silk.add(frame*p,frame.basis*n,Vector2.ZERO,shade*(.74+.22*k))
				if j and k:
					silk.quad(index-3,index-2,index,index-1)


# UV.x selects jersey tint. UV.y weights the wave from shoulder to paw.
func _oval(mesh: MB, center: Vector3, size: Vector3, swatch: String, dye := 0., wave := 0., sides := 8) -> void:
	var color := Color(swatch).srgb_to_linear()
	if compact:
		sides = 9 if sides >= 12 else 6
	var rows := maxi(3 if compact else 4,sides/2)
	for j in rows+1:
		var t := PI*(float(j)/rows-.5)
		for k in sides:
			var a := TAU*k/sides
			var d := Vector3(cos(t)*cos(a),sin(t),cos(t)*sin(a))
			var shade := color.darkened(.28*(1.-smoothstep(-.9,.24,d.y)))
			mesh.add(center+d*size,(d/size).normalized(),Vector2(dye,wave),shade)
		if j:
			var start := mesh.v.size()-sides
			for k in sides:
				var n := start+k
				var next := start+(k+1)%sides
				if j>1:
					mesh.tri(n-sides,next-sides,n)
				if j<rows:
					mesh.tri(n,next-sides,next)


func _fan(kind: int) -> Mesh:
	var m := MB.new()
	var fur: String = ["b85e2f","8b5134","58586b"][kind]
	_oval(m,Vector3(0,.57,0),Vector3(.35,.48,.39),LINEN,1.)
	_oval(m,Vector3(.016,.846,0),Vector3(.392,.14,.416),LINEN)
	_oval(m,Vector3(.028,1.286,0),Vector3(.465,.453,.505),fur,0.,0.,12)
	_oval(m,Vector3(.398,1.18,0),Vector3(.195,.198,.315),LINEN)
	_oval(m,Vector3(.489,1.111,0),Vector3(.117,.116,.138),"381b24")
	_oval(m,Vector3(.56,1.279,0),Vector3(.088,.071,.102),"24171a")
	for side: int in [-1,1]:
		var ear := Vector3(.015,1.626,side*.344)
		var ear_h := .29 if kind==0 else .166
		_oval(m,ear,Vector3(.145,ear_h,.166),fur)
		_oval(m,ear+Vector3(.092,.022,0),Vector3(.071,ear_h*.58,.093),"ed9880")
		if kind!=1:
			_oval(m,Vector3(.317,1.236,side*.23),Vector3(.133,.181,.178),LINEN if kind==0 else "24202b")
		_oval(m,Vector3(.441,1.395,side*.186),Vector3(.051,.091,.066),"251923")
		_oval(m,Vector3(.49,1.434,side*.196),Vector3.ONE*.024,LINEN)
		var high := side == 1 or kind == 1
		var w := 1. if high else .22
		var h := 1.42 if high else .86
		_oval(m,Vector3(.09,.809,side*.414),Vector3(.163,.253,.16),LINEN,1.,w*.16)
		_oval(m,Vector3(.187,(h+.88)*.5,side*.529),Vector3(.126,.34,.126),fur,0.,w*.53)
		_oval(m,Vector3(.22,h,side*.545),Vector3(.146,.167,.14),LINEN,0.,w)
		_oval(m,Vector3(.239,.272,side*.192),Vector3(.241,.167,.168),fur)
	return m.commit()


# Flower clusters sit on trailing stems. All beds reuse one small mesh.
func _flowers() -> Mesh:
	var m := MB.new()
	for k in 44:
		var a := k*2.39996
		var radius := rng.randf_range(.23,1.)
		var p := Vector3(.56*cos(a)*radius,.54-.35*radius,1.12*sin(a)*radius)
		p.y += rng.randf_range(-.19,.19)
		var color: String = ["185331","0f4032","549040"][k%3]
		_oval(m,p,Vector3(.21,.19,.29),color,0.,0.,5)
		var tip := p+Vector3(.14,.147,.02)
		var pink: String = ["ab0950","ff559c","ce086e","f02987"][k%4] if b.th.get("sunburst",false) else ["ca1f59","ff5992","d71777","ff795c"][k%4]
		for j in 3:
			var d := Vector3(.82,sin(j*TAU/3.),cos(j*TAU/3.))
			var petal := Color(pink).lightened(.13*j).srgb_to_linear()
			var first := m.add(tip,d.normalized(),Vector2.ZERO,petal.darkened(.36))
			for v in 3:
				var turn := j*TAU/3.+(v-1)*.79
				var extent := .142 if v==1 else .097
				var pos := tip + Vector3(.069,extent*sin(turn),extent*cos(turn))
				m.add(pos,d.normalized(),Vector2.ZERO,petal)
			m.quad(first,first+1,first+2,first+3)
	return m.commit()


# A slightly curved, ringed trunk and drooping split fronds. Each pair of
# leaflets meets at a common midrib with a lighter, sun-facing fold.
func _palm() -> Mesh:
	var m := MB.new()
	var crown := Vector3.ZERO
	var rings := 12 if compact else 36
	var resort: bool = b.th.get("sunburst",false)
	var leaves := (17 if resort else 12) if compact else 18
	var segments := (13 if resort else 8) if compact else 17
	for row in rings+1:
		var u := float(row)/rings
		crown = Vector3(1.87*u*u,17.*u,.12*sin(6.*u))
		var r := (.49-.225*u)*(1. if row%2 else 1.13)
		for k in 9:
			var n := Vector3(cos(TAU*k/9.),0,sin(TAU*k/9.))
			var c := Color("815332" if row%2 else "b87c4d").srgb_to_linear()
			m.add(crown+n*r,n,Vector2.ZERO,c)
		if row:
			for k in 9:
				var ix := m.v.size()-9+k
				var end := ix+1 if k!=8 else ix-8
				m.quad(ix-9,end-9,end,ix)
	for f in leaves:
		var angle := f*2.39996
		var forward := Vector3(sin(angle),0,cos(angle))
		var across := forward.cross(Vector3.UP)
		var length := rng.randf_range(4.1,6.3) + (.95 if resort else 0.)
		var dip := rng.randf_range(1.1,6.8)
		var c := Color(["729039","89a247","46652a"][f%3] if resort else ["4c7928","6a8d2b","2f652c"][f%3]).srgb_to_linear()
		for j in segments:
			var t := float(j)/segments
			var p := crown+forward*(t*length)+Vector3.UP*(t*(3.85-dip*t))
			var s := (j+1.)/segments
			var q := crown+forward*(s*length)+Vector3.UP*(s*(3.85-dip*s))
			for d in [-1.,1.]:
				var spread := (.16+.71*sin(t*PI)) * rng.randf_range(.82,1.13)
				var edge := across*float(d)*spread + forward*.6 - Vector3.UP*spread*.72
				var n := Vector3.UP.lerp(across*d,.35).normalized()
				var col := c.lightened(.095*t)
				var a := m.add(p,n,Vector2.ZERO,col)
				m.add(q,n,Vector2.ZERO,col)
				m.add(q+edge,n,Vector2.ZERO,col.darkened(.19))
				m.add(p+edge+forward*.102,n,Vector2.ZERO,col.darkened(.31))
				m.quad(a,a+1,a+2,a+3)
	return m.commit()
