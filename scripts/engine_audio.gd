class_name EngineAudio
extends Node3D
## A kart's running sounds, layered like a real recording: a low "idle" loop and a
## high-rev loop crossfaded and pitched by revs that follow speed (with a little
## overshoot when throttling and a lift off the ground), tyre squeal while drifting,
## wind rush at speed and gravel when off-road. The player hears it all in 2D; the
## rivals get a lighter positional version (one engine loop and a quiet squeal).
## Created by Kart._build_audio(); reads the kart's state, never changes it.

var kart: Node
var player := false
var rpm := 0.12
var _on := false
var _load := 0.0
var _boost := 0.0
var _skid_v := 0.0
var _wind_v := 0.0
var _dirt_v := 0.0
var _low: Node
var _high: Node
var _skid: Node
var _wind: Node
var _dirt: Node
var _fade := 0.0


func setup(k: Node, is_player: bool) -> void:
	kart = k
	player = is_player
	name = "EngineAudio"
	if player:
		_low = _p2d("engine_low")
		_high = _p2d("engine_high")
		_skid = _p2d("skid")
		_wind = _p2d("wind", "Ambience")
		_dirt = _p2d("dirt")
	else:
		_high = _p3d("engine", 6.0, 70.0)
		_skid = _p3d("skid", 4.0, 40.0)


## Engine, tyres and gravel play on the Engine bus (kept out of the music's sidechain
## duck, so drifting doesn't pump the music); the speed wind sits on Ambience.
func _p2d(sfx: String, bus := "Engine") -> AudioStreamPlayer:
	var s: AudioStream = Game.get_sfx(sfx)
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p


func _p3d(sfx: String, unit: float, maxd: float) -> AudioStreamPlayer3D:
	var s: AudioStream = Game.get_sfx(sfx)
	if s == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "Engine"
	p.unit_size = unit
	p.max_db = -4.0
	p.max_distance = maxd
	p.volume_db = -80.0
	p.attenuation_filter_cutoff_hz = 6000.0
	add_child(p)
	return p


func start() -> void:
	_on = true
	for p in [_low, _high, _skid, _wind, _dirt]:
		if p != null and not p.playing:
			p.play(randf() * 0.4)


func stop() -> void:
	_on = false
	_fade = 0.0
	for p in [_low, _high, _skid, _wind, _dirt]:
		if p != null:
			p.stop()


static func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))


func _process(dt: float) -> void:
	if not _on or kart == null or dt <= 0.0:
		return
	_fade = minf(_fade + dt * 2.5, 1.0)
	var top: float = maxf(float(kart.get("top_base")), 1.0)
	var spd: float = absf(float(kart.get("fspeed")))
	var s := clampf(spd / top, 0.0, 1.4)
	var thr: float = clampf(float(kart.get("in_throttle")), 0.0, 1.0)
	var grounded: bool = kart.get("grounded")
	var boosting: bool = float(kart.get("boost_time")) > 0.0
	var spinning: bool = float(kart.get("spin_time")) > 0.0
	# revs: follow speed, rev up on the grid, free-rev in the air, sag in a spin-out
	var target := 0.12 + s * 0.78
	if kart.get("frozen"):
		target = 0.1 + thr * 0.5 + sin(Time.get_ticks_msec() * 0.011) * 0.02 * thr
	else:
		target += thr * 0.06
		if not grounded:
			target += 0.12
		if spinning:
			target = maxf(0.2, target * 0.7)
	_boost = lerpf(_boost, 1.0 if boosting else 0.0, 1.0 - exp(-8.0 * dt))
	target += _boost * 0.08
	rpm = lerpf(rpm, target, 1.0 - exp(-(7.0 if target > rpm else 3.5) * dt))
	_load = lerpf(_load, thr, 1.0 - exp(-6.0 * dt))
	var level := (0.72 + 0.28 * _load) * _fade
	# one firing rate for every layer, so the crossfade never sounds like two engines
	# (the loops were recorded at 40, 80 and 62 Hz)
	var fire := 28.0 + 92.0 * rpm
	if player:
		# equal-power crossfade between the low and high loops
		var x := clampf((rpm - 0.2) / 0.38, 0.0, 1.0)
		var lo_v := cos(x * PI * 0.5)
		var hi_v := sin(x * PI * 0.5)
		if _low:
			_low.pitch_scale = fire / 40.0
			_low.volume_db = _db(lo_v * level) - 11.0
		if _high:
			_high.pitch_scale = fire / 80.0
			_high.volume_db = _db(hi_v * level * (1.0 + _boost * 0.35)) - 13.0
		var drifting: bool = kart.get("drifting")
		var tier := int(kart.get("drift_tier"))
		var skid_t := 1.0 if drifting and grounded and spd > 4.0 and not spinning else 0.0
		_skid_v = lerpf(_skid_v, skid_t, 1.0 - exp(-(14.0 if skid_t > _skid_v else 9.0) * dt))
		if _skid:
			_skid.pitch_scale = 0.92 + 0.05 * tier + s * 0.06
			_skid.volume_db = _db(_skid_v * _fade) - 15.0
		var wind_t := clampf((s - 0.35) / 0.75, 0.0, 1.0)
		wind_t = wind_t * wind_t + _boost * 0.35
		_wind_v = lerpf(_wind_v, wind_t, 1.0 - exp(-4.0 * dt))
		if _wind:
			_wind.pitch_scale = 0.8 + s * 0.45 + _boost * 0.15
			_wind.volume_db = _db(_wind_v * _fade) - 17.0
		var dirt_t := clampf(spd / 14.0, 0.0, 1.0) if kart.get("offroad") and grounded else 0.0
		_dirt_v = lerpf(_dirt_v, dirt_t, 1.0 - exp(-10.0 * dt))
		if _dirt:
			_dirt.pitch_scale = 0.8 + s * 0.4
			_dirt.volume_db = _db(_dirt_v * _fade) - 13.0
	else:
		if _high:
			_high.pitch_scale = fire / 62.0
			_high.volume_db = _db(level) - 12.0
		var drifting2: bool = kart.get("drifting")
		var sk := 1.0 if drifting2 and grounded and spd > 4.0 else 0.0
		_skid_v = lerpf(_skid_v, sk, 1.0 - exp(-10.0 * dt))
		if _skid:
			_skid.pitch_scale = 0.95 + s * 0.05
			_skid.volume_db = _db(_skid_v * _fade) - 18.0
