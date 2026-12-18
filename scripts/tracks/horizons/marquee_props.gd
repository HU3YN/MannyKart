extends "res://scripts/tracks/horizons/wayfarer_props.gd"
## A distinct district and a visible gate for each of the four new routes.
func build(builder: TrackBuilder) -> void:
	b = builder
	td = b.td
	rng.seed = b.def.seed
	match b.def.marquee:
		0: _apiary()
		1: _palace()
		2: _marina()
		3: _sands()
	_flush()

func _apiary() -> void:
	preload("res://scripts/tracks/platinum/honeybell/vale.gd").new().build(b)
	preload("res://scripts/tracks/platinum/honeybell/pond.gd").new().build(b)

func _palace() -> void:
	preload("res://scripts/tracks/platinum/frostlight/palace.gd").new().build(b)

func _marina() -> void:
	# Keep the sightline down the boulevard to the observation wheel clear.
	b.building_sites.append(Rect2(-102,-242,114,91))
	preload("res://scripts/tracks/platinum/riviera/boulevard.gd").new().build(b)
	preload("res://scripts/tracks/platinum/riviera/reef.gd").new().build(b)

func _sands() -> void:
	for i in [102,367,824,1144,1517,2018,2300]:
		_place(i)
		for d in [-1,1]:
			var x: float = 23*d
			_put(0,Vector3(x,5,0),Vector3(11,41,11),"a5522a")
			for h in [1,4,17,24]:
				_put(0,Vector3(x,h,0),Vector3(12,1.6,12),JADE)
				_put(0,Vector3(x,h+1,0),Vector3(12.5,.6,12.5),HONEY)
			_put(3,Vector3(x,31,0),Vector3(7,12,7),GOLD)
			for k in range(1,5):
				_put(0,Vector3(5*k*d,21,0),Vector3(4.9,1.1*k,5),JADE,Basis(Vector3.BACK,d*.18))
		_disc(Vector3.UP*22,6.1,2.5,HONEY,true)
		_halo(Vector3.UP*22,7.8,24,.6,GOLD)
		for j in 12:
			var rot := Basis(Vector3.BACK,TAU*j/12)
			_put(3,Vector3.UP*22+rot*Vector3.UP*9,Vector3(1,4,1),HONEY,rot)
	for i in range(70,td.n-40,78):
		for d in [-1,1]:
			if not _site(i,d*rng.randf_range(65,110),43.): continue
			for j in 10:
				var w := 60.-j*6
				_put(0,Vector3.UP*(j*5-4),Vector3(w,8,w),"ed994d" if j%3 else "c66d37")
			_put(3,Vector3.UP*46,Vector3(5,8,5),HONEY)
