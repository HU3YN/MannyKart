extends "res://scripts/tracks/horizons/landmarks.gd"
# A hoop that has passed behind the driver must not fill the chase camera.
class Hoop extends Node3D:
	func _process(_dt: float) -> void:
		var camera := get_viewport().get_camera_3d()
		if camera:
			visible = absf((camera.global_position-global_position).dot(global_basis.z))>5.6

const S = preload("res://scripts/tracks/horizons/sections.gd")
const CUE = {"jump":"ff9636","cannon":"ff454c","glide":"39eaff","dive":"58f9bd"}

func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed + 58
	for s in b.spans.sections:
		if s[0]=="dive":
			_pool(s)
		else:
			_span(s)
	_flush()

func _pool(s: Array) -> void:
	var mb := MB.new()
	for i in range(s[1],s[1]+s[2]+1):
		var depth := S.depth(s,i)
		for j in 11:
			var u := j/5.-1.
			var p := td.pts[i] + td.right[i].slide(Vector3.UP).normalized()*u*29. + Vector3.UP*depth
			var a := mb.add(p,Vector3.UP,Vector2(u,i))
			if i>s[1] and j>0: mb.quad(a-12,a-11,a,a-1)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/tracks/horizons/tide.gdshader")
	b._add_mesh(mb.commit(),mat,"TidalSurface",false)
	for i in [s[1],s[1]+s[2]]:
		_place(i)
		_arch(19.,13.,.75,LAGOON,MINT)
		for j in range(-2,3):
			var q := Vector3(j*3.,11.8-abs(j)*.47,1.)
			_put(2,q,Vector3.ONE*.67,PEARL,Basis.IDENTITY,true)
	for i in range(s[1]+46,s[1]+s[2]-27,22):
		_place(i)
		for d in [-1,1]:
			for j in 4:
				var at := Vector3(d*rng.randf_range(5.,14.),rng.randf_range(.5,10.),rng.randf_range(-9.,9.))
				var r := rng.randf_range(.09,.28)
				_put(2,at,Vector3.ONE*r,"62dafa")
				_put(2,at+Vector3(-.22,.49,.67)*r,Vector3.ONE*r*.34,PEARL,Basis.IDENTITY,true)
			for j in 4:
				_put(2,Vector3(d*(16.5+j),.4,j*1.2),Vector3(.52,2.+j*.61,.37),"0ba99e",Basis(Vector3.BACK,sin(i+j)*.49))

func _span(s: Array) -> void:
	var color: String = CUE[s[0]]
	var lip: int = s[1]
	var end: int = lip+s[2]
	for i in [lip,end]:
		frame = Transform3D(td.basis_at(i),td.pts[i])
		var h := td.hw[i]+5.
		var side := 1. if i==lip else -1.
		_put(0,Vector3(0,-4.,side*2.),Vector3(h*2.,7.9,4.),"483858")
		_put(0,Vector3(0,-.64,side*.34),Vector3(h*2.,1.3,1.),color)
		for j in range(-4,5):
			_put(1,Vector3(j*h*.22,-18.,side*2.2),Vector3(2.,33.,2.),"783e43" if s[0]=="jump" else INK)
		for d in [-1,1]:
			_put(1,Vector3(d*h,2,0),Vector3(.22,6,.22),IVORY)
			_put(2,Vector3(d*h,5,0),Vector3.ONE*.64,color,Basis.IDENTITY,true)
			for j in 3:
				_put(0,Vector3(d*(h-1.34),4.61-j*.66,0),Vector3(2.6,.66,.18),IVORY if j==1 else color)
	# Bright lane arrows follow the bank of the road at takeoff.
	for j in 4:
		var i := lip-4-j*4
		frame = Transform3D(td.basis_at(i),td.pts[i])
		for lane in [-6,0,6]:
			for d in [-1,1]:
				_put(0,Vector3(lane+d*1.18,.065,0),Vector3(3.02,.067,.84),color if j%2==0 else IVORY,Basis(Vector3.UP,-d*.53),true)
	if s[0]=="cannon":
		_barrel(lip)
	elif s[0]=="glide":
		_place(lip)
		for d in [-1,1]:
			for j in 3:
				_put(0,Vector3(d*(17.2+j*1.55),2.2+j*1.7,0),Vector3(1.15,12.+j*1.8,1.1),color if j!=1 else IVORY,Basis(Vector3.BACK,-d*.29),true)
	elif b.th.get("sunburst",false):
		# A pair of buoy lines leaves the channel open below the jump.
		for i in range(lip+9,end-6,16):
			for side: int in [-1,1]:
				_place(i,side*19.)
				frame.origin.y = 0.
				var stripe := "bc312d" if side < 0 else "087e75"
				_put(1,Vector3.UP*.14,Vector3(1.19,.71,1.19),stripe)
				_put(1,Vector3.UP*.64,Vector3(.68,.44,.68),IVORY)
				_put(1,Vector3.UP*1.16,Vector3(.51,.73,.51),stripe)
				_put(2,Vector3.UP*1.54,Vector3(.39,.23,.39),GOLD)
	else:
		for i in range(lip+7,end-3,8):
			_place(i)
			for d in [-1,1]:
				var w := rng.randf_range(5.,7.)
				var top := rng.randf_range(-7.,-3.5)
				var tint := "ad5131" if b.th.scenery=="canyon" else "586387"
				if b.th.scenery=="night": tint="342b64"
				var cap := "e79445" if b.th.scenery=="canyon" else "557699"
				if b.th.scenery=="snow": cap=IVORY
				var base := Vector3(d*23.,top,0.)
				_put(1,base-Vector3.UP*17.,Vector3(w,34,w),tint)
				_put(2,base,Vector3(w*1.08,1.5,w*1.08),cap)
				for h in [3.,7.,13.,21.]:
					_put(1,base-Vector3.UP*h,Vector3(w+.32,.89,w+.35),cap)
				for n in 3:
					var v := base+Vector3(rng.randf_range(-2.,2.),1.,rng.randf_range(-3.,3.))
					_put(2,v,Vector3(2.84,rng.randf_range(1.,2.8),2.41),cap)
				if b.def.name=="Fossil Falls":
					_put(0,Vector3(d*17,-18,0),Vector3(2.,27.,8.3),"54c8ce")
					for j in 3:
						_put(0,Vector3(d*15.93,-16,j*2.69),Vector3(.17,23.,.51),MINT,Basis.IDENTITY,true)
	for j in S.rings(s):
		var t := (j+1.)/(1.+S.rings(s))
		var i := roundi(lip+t*s[2])
		_place(i,S.target(s,j))
		frame.origin += Vector3.UP*(S.height(s,t)+1.28)
		var ring := Hoop.new()
		b.root.add_child(ring)
		ring.transform = frame
		frame = Transform3D.IDENTITY
		var keep := chunks
		chunks = {}
		for k in 32:
			var a := k*TAU/32.
			var rot := Basis(Vector3.BACK,a)
			_put(0,rot*Vector3.UP*4.45,Vector3(.92,.51,.51),GOLD if k%4 else PEARL,rot,true)
			_put(0,rot*Vector3.UP*4.83,Vector3(.99,.25,.42),INK,rot)
		for d in [-1,1]:
			_put(0,Vector3(d*5.93,0,0),Vector3(1.26,1.26,.38),color,Basis(Vector3.BACK,PI/4),true)

		_flush(ring)
		chunks = keep

# A flared arcade launch tunnel in the course colours, with a luminous throat.
func _barrel(lip: int) -> void:
	for j in 8:
		_place(lip-j*3)
		var r := 16.4 + .11*j
		for k in 24:
			var rot := Basis(Vector3.BACK,(k+.5)*PI/24.-PI*.5)
			var band := j in [0,1,6,7]
			_put(0,rot*Vector3.UP*r,Vector3(r*.135,1.28,3.35),RED if band else ("24468d" if k%2 else "152658"),rot)
			if j in [0,3,6,7]:
				var c := GOLD if j==7 or j==0 else "65edff"
				_put(0,rot*Vector3.UP*(r-.78),Vector3(r*.13,.35,.64),c,rot,true)
			if j==7 and k%2==0:
				_put(2,rot*Vector3.UP*r+Vector3.BACK*1.78,Vector3.ONE*.52,IVORY,Basis.IDENTITY,true)
	_place(lip-22)
	for d in [-1,1]:
		_disc(Vector3(d*18,2,0),5.2,5.,INK)
		_disc(Vector3(d*18,2,2.58),3.91,.42,RED)
		_disc(Vector3(d*18,2,2.95),1.85,.54,GOLD,true)
	for k in range(-2,3):
		var rot := Basis(Vector3.BACK,k*.26)
		_put(0,rot*Vector3.UP*18.4,Vector3(2.42,2.42,2.),GOLD,rot*Basis(Vector3.BACK,PI/4),true)
