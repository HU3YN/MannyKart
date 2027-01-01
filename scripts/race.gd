extends Node3D
## Race scene: builds the track, spawns the field, runs the countdown, the
## simulation, items, laps, positions, camera and results.

const SUBSTEP := 1.0 / 120.0
const StarwayRoute = preload("res://scripts/tracks/starway/route.gd")

var track: TrackData
var builder: TrackBuilder
## Jumps, cannons, glides and water on the Horizons courses (null on the classic four).
var spans: RefCounted = null
var def: Dictionary
var karts: Array[Kart] = []
var player: Kart
var item_boxes: Array[ItemBox] = []
var _item_rows: Array[PickupRow] = []
var _nearby: Array[Kart] = []

class PickupRow:
	var center: Vector3
	var reach_squared := 0.
	var boxes: Array[ItemBox] = []

var projectiles: Array[Projectile] = []
var goos: Array = []
var hud: HUD
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment

var state := "loading"   # loading, intro, countdown, race, done
var state_t := 0.0
var race_time := 0.0
var countdown_step := -1
var start_press_t := -1.0
var finish_order: Array[Kart] = []
var results_shown := false
var paused := false
var pad_cooldown: Dictionary = {}

# camera
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var cam_heading := Vector3.FORWARD
var shake_amt := 0.0
var fov_boost := 0.0
var grid_party: GridParty
const CHASE_DISTANCE := 4.68
const CHASE_HEIGHT := 2.36
const CHASE_AIM := -.74
const CHASE_FOV := 50.
var speed_lens: ShaderMaterial
var chase_fov := CHASE_FOV
var cam_dist := CHASE_DISTANCE          # spring: pulls back when the kart surges forward
var cam_dist_v := 0.0
var cam_base_y := 0.0        # kart height, followed with a little lag (jumps, landings)
var cam_side := 0.0          # lateral swing into drifts
var cam_roll := 0.0          # gentle bank into turns
var cam_look_off := Vector3.ZERO  # smoothed look-ahead toward the coming bend
var cam_dip := 0.0           # landing dip
var cam_dip_v := 0.0
var cam_air := 0.0           # 0 on the road, up to 1 on a glide: the camera pulls back to show the flight
var _uw := 0.0               # camera under water, 0..1
var _uw_tint: ColorRect
var _fog_dry := Color.WHITE
var _fog_dry_density := 0.0
var hitstop_t := 0.0
var _p_air_t := 0.0
const GridParty := preload("res://scripts/grid_party.gd")
const INTRO_LEN := HUD.GridIntro.LENGTH

# autotest
var shot_times: Array = []
var shot_index := 0
var auto_log_t := 0.0
var _fixed_dt := false
var stats: Dictionary = {}
var place_changes := 0
## Starway modes: the 24-kart elimination rally (a Single Race on Starway) and Free Drive.
var rally := false
var free_drive := false
var _stage := 0                  # rally: 0 until the first cut, 1 after it, 2 after the second
var _through := {}               # rally: karts past the current cut line
var _out_place := {}             # rally: eliminated kart -> its final place
var _out_rows: Array = []        # rally: result rows of the eliminated, best first
var markers: Array[Node3D] = []  # Free Drive: the twelve stars (hidden once collected)
var stars_found := 0
var _roam_cells := {}            # Free Drive: obstacle circles bucketed on a 16 m grid


func stat(key: String) -> void:
	stats[key] = int(stats.get(key, 0)) + 1


func _ready() -> void:
	hud = HUD.new()
	add_child(hud)
	hud.set_loading(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_build()
	_setup_fps_overlay()
	hud.setup(self)
	if Game.mode == "pure":
		hud.item_panel.hide()
	# Sky Festival instruments: speed meter and race strip, F4 toggles them
	preload("res://scripts/tracks/festival/telemetry.gd").new().install(hud)
	if Game.mode == "time_trial" or free_drive:
		hud.pos_label.hide()
		hud.pos_total.hide()
	await _warm_up()
	hud.set_loading(false)
	if Game.autotest:
		_fixed_dt = not Game.perf
		state = "countdown"
		if Game.shots_dir != "":
			DirAccess.make_dir_recursive_absolute(Game.shots_dir)
			shot_times = [["grid", 3.6], ["drift", 10.0], ["pack", 20.0]]
			# dev: --intro-shots renders the flyover; --seq=start,end,step a frame run
			for a in OS.get_cmdline_user_args():
				if a == "--intro-shots":
					state = "intro"
					shot_times = [["intro_a", 0.6], ["intro_b", 2.0], ["intro_c", 3.4], ["intro_d", 4.4], ["grid", 3.6]]
				elif a.begins_with("--seq="):
					var parts := a.substr(6).split(",")
					shot_times = []
					var t0 := float(parts[0])
					while t0 <= float(parts[1]) + 0.001:
						shot_times.append(["seq_%05.2f" % t0, t0])
						t0 += float(parts[2])
	else:
		state = "intro"
	state_t = 0.0
	if state == "intro":
		_start_intro()
	Game.play_music("music_race", -6.0)
	var th: Dictionary = def.get("theme", {}) if def else {}
	var w: AudioStream = Game.get_sfx("waves") if (th.get("water", false) and not th.get("water_frozen", false)) else null
	if w:
		var amb := AudioStreamPlayer.new()
		amb.stream = w
		amb.bus = "Ambience"
		amb.volume_db = -16.0
		add_child(amb)
		amb.play()


func _build() -> void:
	def = Game.track_def(Game.track_index)
	free_drive = def.get("explore", false)
	rally = Game.is_rally() and not free_drive
	if rally:
		Game.lock_laps(Game.ELIMINATION_LAPS)
	elif free_drive or Game.mode == "sprint":
		Game.lock_laps(1)
	track = TrackData.new()
	track.build(def["control"])
	if free_drive:
		StarwayRoute.fit_open(track)
	_build_environment()
	builder = Game.track_builder(def)
	builder.build(self, track, def)
	# Sky Festival scenery (flypasts, airship, fireworks) on the courses Astra made it for
	if def.get("starway", false) or Game.track_index == 0:
		preload("res://scripts/tracks/festival/sky_show.gd").new().build(builder)
	if def.get("starway", false):
		_grade_light(track.pts[0])
	if def.has("crossings"):
		spans = builder.get("spans")
	for p in ([] if Game.mode in ["time_trial", "pure"] else builder.item_spots):
		var box := ItemBox.new()
		box.position = p
		var row: int = builder.item_spot_idx[item_boxes.size()]
		box.basis = Basis.looking_at(track.fwd[row], track.up[row])
		add_child(box)
		item_boxes.append(box)
	_index_item_rows()
	if rally:
		_spawn_rally()
	else:
		_spawn_karts()
	var probe: Texture2D
	if Game.graphics > 0:
		probe = preload("res://scripts/tracks/reflections.gd").panorama(def)
	for kart in karts:
		kart.model.set_course_light(probe, def.theme.get("stars",0.))
	# integrated graphics: scattered scenery draws over a shorter distance
	preload("res://scripts/laptop_trim.gd").apply(builder.root)
	if free_drive:
		_setup_free_drive()
	elif DisplayServer.get_name() != "headless":
		grid_party = GridParty.new()
		grid_party.build(self)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.1
	camera.far = 4000.0
	camera.attributes = Game.make_camera_attributes(110.0, 140.0)
	add_child(camera)
	camera.make_current()
	speed_lens = preload("res://scripts/ui/race_lens.gd").install(camera,def.theme.get("stars",0.))
	if speed_lens:
		speed_lens.set_shader_parameter("sun_axis",sun.global_basis.z.normalized())
	_snap_camera()
	if Game.ultra_lighting():
		var water := builder.root.get_node_or_null("Water") as MeshInstance3D
		if not water:
			water = builder.root.get_node_or_null("Oasis") as MeshInstance3D
		if water:
			var reflection := preload("res://scripts/tracks/race_day/water_mirror.gd").new()
			reflection.name = "WaterReflection"
			add_child(reflection)
			reflection.setup(camera, builder.root, water, env)
	if OS.is_debug_build() or Game.autotest:
		print("[race] track length %.0f m, %d samples, %d item boxes" % [track.length, track.n, item_boxes.size()])


## Shader warm-up, under the loading cover. Everything that first appears mid-race
## (item-box bursts and gem shards, rockets, goo, boost flames and speed shell, drift
## sparks, dust and goo splashes, shields, the start lights' colours, the HUD's speed
## blur) is drawn once here, so its shaders and pipelines compile now. Otherwise each
## one stutters the first time it shows up, and on a fresh install (empty shader
## cache) that is a hitch at the first box, the first boost, the first hit...
## The copies are drawn in front of the camera for a few frames, then freed; the
## karts and the race are left exactly as they were.
func _warm_up() -> void:
	if DisplayServer.get_name() == "headless" or camera == null or player == null:
		return
	var rig := Node3D.new()
	rig.name = "ShaderWarmUp"
	add_child(rig)
	var cb := camera.global_transform.basis
	var origin := camera.global_position - cb.z * 7.0
	var spots: Array[Node3D] = []
	# effects built lazily on first use: build the player's now (left hidden)
	player._ensure_shell()
	player._speed_shell.visible = false
	player._emit_land_puff(8.0)
	player._land_puff.emitting = false
	# the shared skid-mark buffer (900 empty marks), otherwise built at the first skid
	player._skid_mesh()
	var before := get_child_count()
	player._goo_splat()
	for i in range(before, get_child_count()):
		var gs := get_child(i)
		if gs is GPUParticles3D:
			gs.reparent(rig)
			spots.append(gs)
	# a copy of each kind of hidden effect mesh and idle particle system on the karts
	var seen := {}
	for k in karts:
		_warm_collect(k, rig, seen, spots)
	for i in [0, 1]:
		if builder.start_lights.size() > 0:
			var lamp := builder.start_lights[0].duplicate(0) as MeshInstance3D
			lamp.material_override = U.emissive(Color(1.0, 0.12, 0.1), 6.0) if i == 0 else U.emissive(Color(0.2, 1.0, 0.35), 6.0)
			rig.add_child(lamp)
			spots.append(lamp)
	ItemBox._ensure_shards()
	var sh := GPUParticles3D.new()
	sh.amount = 14
	sh.lifetime = 0.8
	sh.process_material = ItemBox._shard_pm
	sh.draw_pass_1 = ItemBox._shard_mesh
	sh.material_override = ItemBox._shard_mat
	sh.visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 12, 16))
	rig.add_child(sh)
	spots.append(sh)
	var wave := _make_wave(Color.WHITE, false)
	rig.add_child(wave)
	spots.append(wave)
	for kind in ["rocket", "goo"]:
		var pr := Projectile.new()
		rig.add_child(pr)
		if kind == "rocket":
			pr.init_rocket(player, null, self)
		else:
			pr.init_goo(player, self)
		spots.append(pr)
	for i in spots.size():
		spots[i].global_transform = Transform3D(cb, origin + cb.x * (float(i % 7) - 3.0) * 0.8 + cb.y * (float(i / 7 % 5) - 2.0) * 0.6)
	Projectile.burst_fx(rig, origin, Color(1.0, 0.9, 0.5))
	for c in [hud.speedblur, hud.speedlines]:
		if c:
			c.visible = true
	for f in 3:
		await get_tree().process_frame
	for c in [hud.speedblur, hud.speedlines]:
		if c:
			c.visible = false
	rig.queue_free()


## Copies (into rig) each hidden mesh and idle particle system under n, once per look.
func _warm_collect(n: Node, rig: Node3D, seen: Dictionary, spots: Array[Node3D]) -> void:
	for ch in n.get_children():
		if ch is GeometryInstance3D and ch != player.model:
			var gi := ch as GeometryInstance3D
			var idle := gi is GPUParticles3D and not (gi as GPUParticles3D).emitting
			if idle or not gi.is_visible_in_tree():
				var key := "%s|%s|%s|%s" % [gi.get_class(), gi.get("mesh"), gi.get("draw_pass_1"), gi.material_override]
				if gi is GPUParticles3D:
					key += str((gi as GPUParticles3D).process_material)
				if not seen.has(key):
					seen[key] = true
					var c := gi.duplicate(0) as GeometryInstance3D
					c.visible = true
					if c is GPUParticles3D:
						(c as GPUParticles3D).emitting = true
					rig.add_child(c)
					spots.append(c)
		if not ch is KartModel:
			_warm_collect(ch, rig, seen, spots)


func _build_environment() -> void:
	var th: Dictionary = def["theme"]
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("top_color", SunnyLight.sky_top(th))
	sky_mat.set_shader_parameter("mid_color", th["sky_mid"])
	sky_mat.set_shader_parameter("horizon_color", th["sky_horizon"])
	sky_mat.set_shader_parameter("ground_color", th["sky_ground"])
	sky_mat.set_shader_parameter("sun_tint", th["sun_tint"])
	sky_mat.set_shader_parameter("cloud_cover", th["clouds"])
	sky_mat.set_shader_parameter("stars", th["stars"])
	if th.get("sunburst", false):
		sky_mat.set_shader_parameter("coast", true)
		sky_mat.set_shader_parameter("port", load("res://assets/tracks/tour/port.webp"))
	env = Game.make_environment(sky_mat)
	env.fog_light_color = th["fog"]
	env.fog_density = th["fog_density"]
	_fog_dry = th["fog"]
	_fog_dry_density = th["fog_density"]
	env.ambient_light_energy = th["ambient"]
	if th["stars"] > 0.0:
		env.glow_intensity = .43
		env.glow_bloom = 0.
		env.glow_hdr_threshold = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = th["sun_color"]
	sun.light_energy = th["sun_energy"]
	sun.rotation_degrees = th["sun_rot"]
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	# soft broad highlights, no glossy hotspots: the world reads as satin, not wet
	sun.light_specular = 0.4
	add_child(sun)
	Game.apply_graphics(env, sun)
	# warm, sunny daylight with soft open shade on daytime courses (free per frame)
	SunnyLight.apply_env(env, sun, th)
	SunnyLight.apply_sun(env, sun)


func _spawn_karts() -> void:
	var cls: Dictionary = Game.SPEED_CLASSES[Game.speed_class]
	var order: Array[int] = Game.race_rivals()
	order.shuffle()
	# player starts at the back of the grid's front half (alone on the grid in Time Trial)
	order.insert(order.size() if Game.mode == "sprint" else mini(5, order.size()), Game.player_character)
	# Grand Prix: after the first race, the grid is the last race's finishing order
	if Game.mode == "gp" and Game.cup_race > 0 and Game.cup_grid.size() == order.size():
		var same := true
		for ci in order:
			same = same and Game.cup_grid.has(ci)
		if same:
			order = Game.cup_grid.duplicate()
	for slot in order.size():
		var ci := order[slot]
		var k := Kart.new()
		var is_p := ci == Game.player_character
		var entry: Dictionary = Game.player_cdata() if is_p else Game.CHARACTERS[ci]
		if not is_p and def.theme.get("sunburst", false):
			# The Bay's vintage field shares coachwork, never driving stats.
			entry = entry.merged({"coachwork":"mistral", "trim":Color("ffedc5")})
		k.setup(track, entry, ci, is_p, cls["top"] if is_p else Game.bot_top(cls["top"]))
		k.race = self
		k.spans = spans
		k.name = "Kart_" + k.display_name
		add_child(k)
		k.place_at(TrackBuilder.grid_index_for(track, slot), TrackBuilder.grid_lat_for(track, slot))
		if is_p:
			player = k
			if Game.autotest:
				k.controller = AIDriver.new(999, 1.0)
		else:
			var skill: float = Game.bot_skill(slot)
			k.controller = AIDriver.new(ci * 31 + 7, skill)
		k.lap_completed.connect(_on_lap)
		k.finished_race.connect(_on_finish)
		karts.append(k)


# ------------------------------------------------------------------ loop

var _perf_frames := PackedFloat32Array()
var _perf_acc := {}

# --- frame-rate safety net: if the PC can't keep up, render the 3D view at a
# lower resolution (FSR upscaled) instead of stuttering. F3 shows the counter.
var _fps_label: Label
var _slow_t := 0.0
var _fast_t := 0.0
var _avg_ms := 16.0
var _gpu_ms := 0.0           # smoothed GPU time per frame (0 = the driver gives no timing)
var _guard_cool := 0.0       # settle time after a resolution change (the buffers are rebuilt)
var _guard_raised_t := -100.0
var _guard_lock := false     # stop stepping back up once it has bounced (no see-saw stutter)


func _setup_fps_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_fps_label = Label.new()
	_fps_label.position = Vector2(16, 8)
	_fps_label.add_theme_font_size_override("font_size", 22)
	_fps_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_fps_label.add_theme_constant_override("outline_size", 6)
	_fps_label.visible = Game.show_fps
	layer.add_child(_fps_label)
	# GPU timestamps let the guard tell a slow GPU (fixed by fewer pixels) from a
	# CPU hitch (not helped by blurring the picture); they cost next to nothing
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F3:
		Game.show_fps = not Game.show_fps
		_fps_label.visible = Game.show_fps
		get_viewport().set_input_as_handled()


func _frame_guard(delta: float) -> void:
	# Smooth over elapsed time, not a fixed number of frames. A single stall
	# during a window change should not reduce the next straight's resolution.
	var sample_dt := minf(delta, .05)
	var blend := 1. - exp(-sample_dt / .32)
	_avg_ms = lerpf(_avg_ms, sample_dt * 1000., blend)
	var vp := get_viewport()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	if gpu > 0.0:
		_gpu_ms = gpu if _gpu_ms <= 0.0 else lerpf(_gpu_ms, minf(gpu, 50.), blend)
	var sc := vp.scaling_3d_scale
	if _fps_label and _fps_label.visible:
		_fps_label.text = "%d fps  %.1f ms  GPU %.1f ms  3D res %d%%" % [Engine.get_frames_per_second(), _avg_ms, _gpu_ms, int(round(sc * 100.0))]
	if Game.autotest or state != "race" or paused:
		return
	if _guard_cool > 0.0:
		_guard_cool -= delta
		_slow_t = 0.0
		_fast_t = 0.0
		return
	# A lower 3D resolution only helps when the GPU is what holds the frame up. With
	# GPU timing, a slow patch on the CPU side (or a one-off hitch) leaves the picture
	# alone; without it (some drivers), fall back to frame time alone.
	var timed := _gpu_ms > 0.0
	var slow := (_avg_ms > 18. and _gpu_ms > 15.5) if timed else _avg_ms > 20.
	# step back up when the next step's GPU cost (scales with pixel count) fits easily;
	# frame time can't be the test because v-sync holds it at the refresh rate
	var up := sc + 0.1
	var fast := (_gpu_ms * (up * up) / maxf(sc * sc, 0.01) < 11.0) if timed else _avg_ms < 12.0
	if slow:
		_slow_t += sample_dt
		_fast_t = 0.0
	elif fast and _avg_ms < 19.0:
		_fast_t += sample_dt
		_slow_t = 0.0
	else:
		_slow_t = 0.0
		_fast_t = 0.0
	# Recover sooner under sustained GPU pressure. Keep the conservative
	# time-only fallback for devices without trustworthy GPU timestamps.
	var delay := (.45 if _gpu_ms > 24. else .95) if timed else 1.5
	if _slow_t > delay and sc > Game.minimum_3d_scale() + 0.01:
		if Time.get_ticks_msec() / 1000.0 - _guard_raised_t < 10.0:
			_guard_lock = true
		vp.scaling_3d_mode = Game.scaling_mode()
		vp.scaling_3d_scale = maxf(Game.minimum_3d_scale(), sc - 0.1)
		_slow_t = 0.0
		_guard_cool = 1.0
		print("[guard] slow frames (%.1f ms, GPU %.1f ms), 3D resolution now %d%%" % [_avg_ms, _gpu_ms, int(round(vp.scaling_3d_scale * 100.0))])
	elif _fast_t > 4.0 and not _guard_lock and sc < Game.base_3d_scale() - 0.01:
		vp.scaling_3d_scale = minf(Game.base_3d_scale(), sc + 0.1)
		_fast_t = 0.0
		_guard_cool = 1.0
		_guard_raised_t = Time.get_ticks_msec() / 1000.0


func _perf_sample(delta: float) -> void:
	if state != "race" or race_time < 3.0:
		return
	_perf_frames.append(delta * 1000.0)
	for m in [["objects", Performance.RENDER_TOTAL_OBJECTS_IN_FRAME], ["primitives", Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME],
			["draw_calls", Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME], ["process_ms", Performance.TIME_PROCESS]]:
		_perf_acc[m[0]] = _perf_acc.get(m[0], 0.0) + Performance.get_monitor(m[1])
	# split of the draw calls: 3D scene, shadow passes, 2D (HUD)
	var vp := get_viewport()
	for m2 in [["dc_scene", Viewport.RENDER_INFO_TYPE_VISIBLE], ["dc_shadow", Viewport.RENDER_INFO_TYPE_SHADOW], ["dc_canvas", Viewport.RENDER_INFO_TYPE_CANVAS]]:
		_perf_acc[m2[0]] = _perf_acc.get(m2[0], 0.0) + vp.get_render_info(m2[1], Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	if race_time >= 13.0 or (Game.perf_quick and _perf_frames.size() >= 6):
		var n := _perf_frames.size()
		var sorted := _perf_frames.duplicate()
		sorted.sort()
		print("[perf] frames=%d avg_ms=%.2f p95_ms=%.2f max_ms=%.2f" % [n, _avg(_perf_frames), sorted[int(n * 0.95)], sorted[n - 1]])
		for k in _perf_acc:
			print("[perf] %s avg=%.1f" % [k, _perf_acc[k] / n * (1000.0 if k == "process_ms" else 1.0)])
		print("[perf] nodes=%d" % get_tree().get_node_count())
		Game.request_quit()


func _avg(a: PackedFloat32Array) -> float:
	var t := 0.0
	for v in a:
		t += v
	return t / maxf(a.size(), 1)


## Starway's light blends between its three districts as the player drives.
var _light_at := Vector3(INF, INF, INF)
func _grade_light(at: Vector3) -> void:
	if at.distance_squared_to(_light_at) < 6.25:
		return
	_light_at = at
	preload("res://scripts/tracks/starway/light.gd").grade(env, sun, at)
	SunnyLight.apply_sun(env, sun)
	var dusk: float = env.sky.sky_material.get_shader_parameter("stars")
	if speed_lens:
		speed_lens.set_shader_parameter("night", dusk)
	if Game.graphics > 0:
		for kart in karts:
			kart.model.set_reflected_weather(dusk, 0.)


func _process(delta: float) -> void:
	if results_shown:
		if Game.autotest:
			state_t += 1. / 30. if _fixed_dt else delta
			_autotest(delta)
		return
	if def and def.get("starway", false) and player:
		_grade_light(player.global_position)
	for m in markers:
		if m.visible:
			m.rotate_y(delta * 1.8)
	if state == "loading":
		return
	if Game.perf:
		_perf_sample(delta)
	_frame_guard(delta)
	if paused:
		hud.update(0.0)
		return
	var dt := clampf(delta, 0.0, 1.0 / 10.0)  # substeps keep the sim stable; no slow-motion down to 10 fps
	if _fixed_dt:
		dt = 1.0 / 30.0
		# screenshot runs on a software renderer: fast-forward between shots
		if Game.shots_dir != "" and state in ["race", "done"] and shot_index < shot_times.size():
			var nxt: float = shot_times[shot_index][1]
			if race_time < nxt - 1.5:
				dt = 0.2
	# hit-stop: a big impact freezes the action for a few frames
	if hitstop_t > 0.0 and state == "race":
		hitstop_t -= minf(delta, 1.0 / 30.0)
		dt *= 0.06
	state_t += dt
	match state:
		"intro":
			_intro(dt)
		"countdown":
			_countdown(dt)
		"race", "done":
			race_time += dt
	var t0 := Time.get_ticks_usec()
	if state in ["countdown", "race", "done"]:
		var steps := maxi(1, int(ceil(dt / SUBSTEP)))
		var sdt := dt / steps
		# race_time is already at the end of this frame: give each substep its own
		# clock so lap and finish times are exact to the substep, not the frame
		var t_end := race_time
		for s in steps:
			_sim_step(sdt, maxf(t_end - sdt * (steps - 1 - s), 0.0))
	var t1 := Time.get_ticks_usec()
	_update_scenery(dt)
	if grid_party:
		grid_party.update(state, state_t)
		if grid_party.paper == null:
			grid_party = null
	var t2 := Time.get_ticks_usec()
	if state != "intro":
		_update_camera(dt)
	hud.update(dt)
	if Game.perf and state == "race" and race_time >= 3.0:
		_perf_acc["sim_ms"] = _perf_acc.get("sim_ms", 0.0) + (t1 - t0) / 1000.0
		_perf_acc["scenery_ms"] = _perf_acc.get("scenery_ms", 0.0) + (t2 - t1) / 1000.0
		_perf_acc["cam_hud_ms"] = _perf_acc.get("cam_hud_ms", 0.0) + (Time.get_ticks_usec() - t2) / 1000.0
	if state == "done" and not results_shown and state_t > 3.0:
		_show_results()
	if Game.autotest:
		_autotest(dt)


func set_paused(on: bool) -> void:
	paused = on
	get_tree().paused = on
	hud.show_pause(on)
	for k in karts:
		if on:
			k.stop_engine()
		else:
			k.start_engine()


func _start_intro() -> void:
	hud.intro_card()
	_intro(0.0)


func _intro(_dt: float) -> void:
	hud.intro_title.frame(self)
	var skip := Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("accelerate")
	if state_t > INTRO_LEN or (skip and state_t > 0.5):
		state = "countdown"
		state_t = 0.0
		player.model.grid_gaze = Vector3.ZERO
		hud.intro_out()
		_snap_camera()


func _countdown(_dt: float) -> void:
	# 0.0 .. 1.0 settle, then 3, 2, 1 each one second, GO at 4.0
	var step := int(floor(state_t))
	if step != countdown_step:
		countdown_step = step
		if step == 0:
			for k in karts:
				k.start_engine()
		elif step >= 1 and step <= 3:
			var txt := str(4 - step)
			hud.show_center(txt, [Color(1, 0.35, 0.35), Color(1, 0.75, 0.25), Color(1, 0.95, 0.35)][step - 1], 0.95)
			Game.play_sfx("beep", -2.0)
			_set_lights(step)
		elif step == 4:
			hud.show_center("GO!", Color(0.4, 1.0, 0.5), 1.0)
			Game.play_sfx("go", 0.0)
			_set_lights(4)
			state = "race"
			state_t = 0.0
			race_time = 0.0
			for k in karts:
				k.frozen = false
				k.lap_start_time = 0.0
				if k.controller and randf() < 0.5:
					k.add_boost(randf_range(0.4, 0.9), 0)
			# rocket start for a well-timed press
			if start_press_t >= 2.9 and start_press_t <= 3.7:
				player.add_boost(1.1, 0)
				Game.play_sfx("boost", -2.0)
				hud.banner("ROCKET START!", Color(0.5, 1.0, 0.9), 1.4)
	var pressed := Input.is_action_pressed("accelerate") or (Game.autotest and state_t > 3.2)
	if pressed and start_press_t < 0.0 and state_t > 1.0:
		start_press_t = state_t
	elif not pressed and state == "countdown":
		start_press_t = -1.0   # let go before GO: the next press is timed afresh


func _set_lights(step: int) -> void:
	var red := U.emissive(Color(1.0, 0.12, 0.1), 6.0)
	var green := U.emissive(Color(0.2, 1.0, 0.35), 6.0)
	for i in builder.start_lights.size():
		var lamp := builder.start_lights[i]
		if step >= 4:
			lamp.material_override = green
		elif i < step * 2 - 1 + (1 if step == 3 else 0):
			lamp.material_override = red


func _sim_step(dt: float, t: float) -> void:
	# inputs
	for k in karts:
		if k.controller:
			(k.controller as AIDriver).update(k, dt, self)
		elif k == player:
			if free_drive and Game.autotest:
				_roam_pilot(k, dt)
			else:
				_player_input(k)
	# rubber banding
	if state == "race":
		for k in karts:
			if k.controller and k != player:
				var gap := k.race_dist - player.race_dist
				if gap > 0.0:
					k.rubber = 1.0 - clampf(gap / 450.0, 0.0, 0.1)
				else:
					k.rubber = 1.0 + clampf(-gap / 300.0, 0.0, 0.1)
	for k in karts:
		k.step(dt, t)
	_collide_karts()
	_check_pads(dt)
	_check_boxes(dt)
	_update_projectiles(dt)
	_update_places()
	if rally and state in ["race", "done"]:
		_rally_cut()
	elif free_drive and state == "race":
		_collect_stars()


func _player_input(k: Kart) -> void:
	if state == "done":
		return
	k.in_throttle = Input.get_action_strength("accelerate")
	k.in_brake = Input.get_action_strength("brake")
	k.in_steer = Input.get_axis("steer_left", "steer_right")
	k.in_drift = Input.is_action_pressed("drift")
	k.in_item = Input.is_action_pressed("use_item")


## Karts collide as capsules along their heading (about 1.9 m wide, 2.9 m long,
## matching the models). A single round circle let karts sink about a metre into
## each other nose-to-tail, which showed as overlapping heaps in the pack.
const KART_HALF_LEN := 0.5


## Closest points between segments p1-q1 and p2-q2: returns [on first, on second].
static func _seg_closest(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Array:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var c := d1.dot(r)
	var b := d1.dot(d2)
	var den := a * e - b * b
	var s := clampf((b * f - c * e) / den, 0.0, 1.0) if den > 1e-6 else 0.0
	var t := (b * s + f) / e
	if t < 0.0:
		t = 0.0
		s = clampf(-c / a, 0.0, 1.0)
	elif t > 1.0:
		t = 1.0
		s = clampf((b - c) / a, 0.0, 1.0)
	return [p1 + d1 * s, p2 + d2 * t]


func _exit_tree() -> void:
	Game.unlock_laps()


## The rally's progress for the race strip; only the rally has a stage, so other races
## read as having none.
func _get(property: StringName) -> Variant:
	if property == &"stage" and rally:
		return _stage
	return null


func _collide_karts() -> void:
	var min_d := Kart.RADIUS * 2.0
	var reach := (KART_HALF_LEN + Kart.RADIUS) * 2.0
	for a in karts.size():
		var ka := karts[a]
		var ha := ka.heading * KART_HALF_LEN
		for b in range(a + 1, karts.size()):
			var kb := karts[b]
			if ka.position.distance_squared_to(kb.position) > reach * reach:
				continue
			var hb := kb.heading * KART_HALF_LEN
			var cp := _seg_closest(ka.position - ha, ka.position + ha, kb.position - hb, kb.position + hb)
			var d: Vector3 = cp[1] - cp[0]
			# push apart along the road, never into it or up off it; a kart well
			# above another (a jump) passes over it
			var vy := d.dot(ka.ground_up)
			if absf(vy) > 1.3:
				continue
			d -= ka.ground_up * vy
			var dist := d.length()
			if dist < min_d and dist > 0.001:
				var n := d / dist
				var wa: float = ka.stats["weight"]
				var wb: float = kb.stats["weight"]
				var pen := min_d - dist
				ka.position -= n * pen * (wb / (wa + wb))
				kb.position += n * pen * (wa / (wa + wb))
				var rel := (kb.vel - ka.vel).dot(n)
				if rel < 0.0:
					var imp := -rel * 1.2
					ka.vel -= n * imp * (wb / (wa + wb))
					kb.vel += n * imp * (wa / (wa + wb))
					if (ka == player or kb == player) and imp > 3.0:
						Game.play_sfx("bump", -4.0, randf_range(0.95, 1.15))
						shake(clampf(imp * 0.035, 0.1, 0.3))


func _check_pads(dt: float) -> void:
	for k in karts:
		var cd: float = pad_cooldown.get(k, 0.0)
		if cd > 0.0:
			pad_cooldown[k] = cd - dt
			continue
		for p in builder.boost_pads:
			var rel := track.widx(k.track_idx - int(p["i"]))
			if rel <= int(p["len"]) and absf(k.lat - float(p["lat"])) < float(p["w"]) + 0.6 and k.grounded:
				k.add_boost(1.1, 0)
				stat("boost_pad_used")
				pad_cooldown[k] = 0.5
				if k == player:
					Game.play_sfx("boost", -2.0)


# Static lane groups retain the original box order. Use a conservative sphere
# around each group so jumps, shortcuts and underwater pickups still work.
func _index_item_rows() -> void:
	_item_rows.clear()
	var row: PickupRow
	for box in item_boxes:
		if not row or row.center.distance_squared_to(box.position) > 24. * 24.:
			row = PickupRow.new()
			row.center = box.position
			_item_rows.append(row)
		row.boxes.append(box)
	for group in _item_rows:
		var middle := Vector3.ZERO
		for box in group.boxes:
			middle += box.position
		group.center = middle / group.boxes.size()
		for box in group.boxes:
			var extent := group.center.distance_to(box.position) + sqrt(5.5) + .01
			group.reach_squared = maxf(group.reach_squared, extent * extent)


func _check_boxes(dt: float) -> void:
	for row in _item_rows:
		_nearby.clear()
		for k in karts:
			if k.position.distance_squared_to(row.center) < row.reach_squared:
				_nearby.append(k)
		for box in row.boxes:
			if not box.active:
				box.recharge(dt)
				if not box.active:
					continue
			for k in _nearby:
				if k.position.distance_squared_to(box.position) >= 5.5:
					continue
				if k.finished or _out_place.has(k) or not k.give_item_from_box():
					continue
				box.take()
				stat("item_box_collected")
				if k == player or k.position.distance_to(player.position) < 25.0:
					burst(box.position, Color(1.0, 0.9, 0.5))
				break


func _update_projectiles(dt: float) -> void:
	if projectiles.is_empty():
		return
	for p in projectiles:
		if p.dead:
			continue
		p.step(dt)
		var radius := 1.9 if p.kind == "rocket" else 1.7
		for k in karts:
			if p.kind == "rocket" and k == p.owner_kart and p.life > 6.5:
				continue
			if p.kind == "goo" and k == p.owner_kart and p.life > 44.0:
				continue
			if k.position.distance_squared_to(p.position) < radius * radius:
				if not k.hit(1.0 if p.kind == "rocket" else 0.85, p.kind == "goo"):
					continue   # still protected from its last hit: passes by
				p.dead = true
				burst(p.position + Vector3.UP * 0.5, Color(0.4, 1.0, 1.0) if p.kind == "rocket" else Color(0.75, 0.35, 1.0))
				if p.kind == "rocket" and k.position.distance_to(player.position) < 40.0:
					Game.play_sfx("pop", -2.0)
				break
	# Stable compaction avoids a new array every substep.
	var live := 0
	for p in projectiles:
		if p.dead:
			goos.erase(p)
			p.queue_free()
		else:
			projectiles[live] = p
			live += 1
	if live < projectiles.size():
		projectiles.resize(live)


func _update_places() -> void:
	var sorted := karts.duplicate()
	if not _out_place.is_empty():
		sorted = sorted.filter(func(k: Kart) -> bool: return not _out_place.has(k))
	sorted.sort_custom(func(a: Kart, b: Kart) -> bool:
		if a.finished != b.finished:
			return a.finished
		if a.finished and b.finished:
			if a.finish_time != b.finish_time:
				return a.finish_time < b.finish_time
			return finish_order.find(a) < finish_order.find(b)
		return a.race_dist > b.race_dist)
	for i in sorted.size():
		var kk: Kart = sorted[i]
		if kk.place != i + 1 and state == "race":
			place_changes += 1
		kk.place = i + 1


# ------------------------------------------------------------------ items

# Percentages by race position. Leaders get counterplay, the back gets
# more boost time. Use the live field after each elimination round.
const FRONT := [["goo", 34], ["shield", 28], ["rocket", 14], ["magnet", 16], ["pulse", 8]]
const MID := [["rocket", 25], ["jelly", 21], ["goo", 12], ["shield", 12], ["pulse", 15], ["magnet", 10], ["twin", 5]]
const BACK := [["mega", 25], ["rocket", 22], ["jelly", 12], ["shield", 6], ["pulse", 10], ["magnet", 8], ["twin", 17]]


func roll_item(k: Kart) -> String:
	if Game.mode == "turbo":
		# Tailenders always get an extended or split boost. Leaders can still bank a twin.
		var roll := randi_range(0, 99)
		if k.place >= 6:
			return "mega" if roll < 55 else "twin"
		return "twin" if roll < (25 if k.place <= 2 else 60) else "jelly"
	var frac := float(k.place - 1) / float(maxi(karts.size() - 1, 1))
	var table := FRONT if frac < .15 else (MID if frac < .6 else BACK)
	var r := randi() % 100
	for e in table:
		r -= e[1]
		if r < 0:
			return e[0]
	return "jelly"


func pulse_target(from: Kart, other: Kart) -> bool:
	if other == from or other.finished or _out_place.has(other) or other.hit_guard > 0.:
		return false
	var offset := other.position - from.position
	return absf(offset.dot(from.ground_up)) < 3. and offset.length_squared() <= Items.PULSE_RADIUS ** 2


func magnet_target(from: Kart, p: Projectile) -> bool:
	if p.dead or p.owner_kart == from:
		return false
	var offset := p.position - from.position
	return absf(offset.dot(from.ground_up)) < 3. and offset.length_squared() <= Items.MAGNET_RADIUS ** 2


func fire_pulse(from: Kart) -> void:
	_wave(from, Items.PULSE_RADIUS, Color("ff548e"), false)
	for other in karts:
		if pulse_target(from, other):
			other.hit(.62) # respects Bubble Shield and the post-hit grace period
	if from == player or from.position.distance_to(player.position) < 20.:
		Game.play_sfx("pop", -2. if from == player else -9., .7)


func fire_magnet(from: Kart) -> void:
	_wave(from, Items.MAGNET_RADIUS, Color("56ffd5"), true)
	var caught := 0
	for p in projectiles:
		if magnet_target(from, p):
			p.dead = true # normal projectile cleanup also releases the AI's goo avoidance
			caught += 1
			if caught <= 3 and p.position.distance_to(player.position) < 45.:
				burst(p.position, Color("56ffd5"))
	from.add_boost(.65 + .55 * mini(caught, 3), 1)
	if from == player:
		Game.play_sfx("spark" if caught else "boost", -2., 1.28)


# A pulse expands from the point of use. Flux collapses onto the moving
# kart, which can travel ten metres before the animation ends.
func _wave(from: Kart, radius: float, tint: Color, inward: bool) -> void:
	if from.position.distance_squared_to(player.position) > 70. * 70.:
		return
	var ring := _make_wave(tint, inward)
	if inward:
		from.add_child(ring)
		ring.position.y = .38
	else:
		add_child(ring)
		ring.position = from.position + from.ground_up * .38
		ring.basis = Basis.looking_at(from.heading, from.ground_up)
	var extent := Vector3(radius, 1., radius)
	ring.scale = extent if inward else Vector3.ONE
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3.ONE if inward else extent, .36)
	tween.tween_property(ring.material_override, "shader_parameter/opacity", 0., .17).set_delay(.19)
	tween.chain().tween_callback(ring.queue_free)


func _make_wave(tint: Color, inward: bool) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/item_wave.gdshader")
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("inward", inward)
	mat.set_shader_parameter("opacity", 1.)
	var ring := U.mesh_node(Items.wave_mesh(), mat)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


func spawn_rocket(from: Kart) -> void:
	var p := Projectile.new()
	add_child(p)
	p.init_rocket(from, kart_ahead(from, 600.0), self)
	projectiles.append(p)
	if from == player or from.position.distance_to(player.position) < 30.0:
		Game.play_sfx("rocket", -3.0 if from == player else -9.0)


func spawn_goo(from: Kart) -> void:
	if goos.size() >= 12:
		var old: Projectile = goos.pop_front()
		old.dead = true
	var p := Projectile.new()
	add_child(p)
	p.init_goo(from, self)
	if spans != null and spans.in_gap(p.track_idx, 2):
		# dropped over a gap: it falls away instead of hanging on the empty air
		burst(p.position, Color(0.75, 0.35, 1.0))
		p.queue_free()
		goos.erase(p)
		if from == player:
			Game.play_sfx("goo", -8.0, 0.8)
		return
	projectiles.append(p)
	goos.append(p)
	if from == player:
		Game.play_sfx("goo", -3.0)


func kart_ahead(k: Kart, max_gap: float) -> Kart:
	var best: Kart = null
	var best_gap := max_gap
	for o in karts:
		if o == k or o.finished:
			continue
		var gap := o.race_dist - k.race_dist
		if gap > 0.0 and gap < best_gap:
			best_gap = gap
			best = o
	return best


func kart_behind(k: Kart, max_gap: float) -> Kart:
	for o in karts:
		if o == k:
			continue
		var gap := k.race_dist - o.race_dist
		if gap > 0.0 and gap < max_gap:
			return o
	return null


func rocket_targeting(k: Kart) -> bool:
	for p in projectiles:
		if p.kind == "rocket" and p.target == k and not p.dead:
			return true
	return false


func burst(pos: Vector3, color: Color) -> void:
	Projectile.burst_fx(self, pos, color)


func on_player_boost() -> void:
	fov_boost = 1.0
	cam_dist_v += 2.2   # the camera gets left behind for a moment


func shake(amount: float) -> void:
	shake_amt = maxf(shake_amt, amount)
	# big impacts (a hit, a hard crash) freeze the action for a few frames
	if amount >= 0.45 and hitstop_t <= 0.0 and state == "race":
		hitstop_t = 0.07


# ------------------------------------------------------------------ laps

func _on_lap(k: Kart, lap_done: int, lap_time: float) -> void:
	# the last lap is reported by the finish itself (no "LAP 4" banner on a 3-lap race)
	# no lap banner over "ELIMINATED" once the player is out of the Elimination
	if k != player or k.finished or lap_done >= Game.laps or _out_place.has(k):
		return
	if lap_done == Game.laps - 1:
		hud.banner("FINAL LAP!", Color(1.0, 0.5, 0.3), 2.5)
		Game.play_sfx("final_lap", 0.0)
	else:
		hud.banner("LAP %d   %s" % [lap_done + 1, Game.format_time(lap_time)], Color(0.6, 0.95, 1.0), 2.0)
		Game.play_sfx("lap", -2.0)
	if Game.autotest:
		print("[autotest] lap %d done in %s, place %d" % [lap_done, Game.format_time(lap_time), k.place])


func _on_finish(k: Kart) -> void:
	finish_order.append(k)
	if k == player:
		state = "done"
		state_t = 0.0
		if free_drive:
			# nothing to race for: the kart rolls to a stop under the fireworks
			player.controller = null
			player.frozen = true
		else:
			player.controller = AIDriver.new(1234, 0.9)
		_update_places()
		hud.show_center("ALL STARS!" if free_drive else "FINISH!", Color(1.0, 0.9, 0.3), 2.5)
		Game.play_sfx("finish", 0.0)
		Game.stop_music()
		if Game.autotest:
			if free_drive:
				print("[autotest] player found all %d stars in %s" % [markers.size(), Game.format_time(player.finish_time)])
			else:
				print("[autotest] player finished %s in %s" % [Game.ordinal(player.place), Game.format_time(player.finish_time)])
		for b in 6:
			burst(player.position + Vector3(randf_range(-3, 3), 2.0 + randf() * 2.0, randf_range(-3, 3)), Color.from_hsv(randf(), 0.7, 1.0))


func _show_results() -> void:
	results_shown = true
	# Only the results turntable needs to render once the standings are final.
	camera.cull_mask = 0
	for kart in karts:
		kart.stop_engine()
		kart.set_process(false)
	if rally or free_drive:
		_show_starway_results()
		return
	var rows: Array = []
	var sorted := karts.duplicate()
	sorted.sort_custom(func(a: Kart, b: Kart) -> bool:
		if a.finished != b.finished:
			return a.finished
		if a.finished:
			if a.finish_time != b.finish_time:
				return a.finish_time < b.finish_time
			return finish_order.find(a) < finish_order.find(b)
		return a.race_dist > b.race_dist)
	var avg_speed := track.length * Game.laps / maxf(player.finish_time, 1.0)
	for i in sorted.size():
		var k: Kart = sorted[i]
		var t := k.finish_time
		if not k.finished:
			var remaining := Game.laps * track.length - k.race_dist
			t = race_time + remaining / maxf(avg_speed, 1.0)
		rows.append({"place": i + 1, "name": k.display_name, "time": t, "player": k == player, "done": k.finished, "color": k.char_data["kart"]})
	Game.last_results = rows
	var record := Game.submit_time(player.finish_time)
	hud.show_results(rows, player.place, record)
	if Game.autotest:
		for r in rows:
			print("[autotest] %s %s %s" % [Game.ordinal(r["place"]), r["name"], Game.format_time(r["time"])])
		var keys := stats.keys()
		keys.sort()
		for key in keys:
			print("[autotest] stat %s = %d" % [key, stats[key]])
		print("[autotest] stat position_changes = %d" % place_changes)


# ------------------------------------------------------------------ camera

## Chase pose at rest: [position, look target]. The intro flyover ends here.
func _chase_pose() -> Array:
	var up := player.ground_up.lerp(Vector3.UP, 0.6).normalized()
	return [player.position - player.heading * CHASE_DISTANCE + up * CHASE_HEIGHT,
			player.position + player.heading * 9.0 + up * CHASE_AIM]


func _snap_camera() -> void:
	if player == null:
		return
	cam_heading = player.heading
	var pose := _chase_pose()
	cam_pos = pose[0]
	cam_look = pose[1]
	cam_dist = CHASE_DISTANCE
	cam_dist_v = 0.0
	cam_side = 0.0
	cam_roll = 0.0
	cam_look_off = Vector3.ZERO
	cam_dip = 0.0
	cam_dip_v = 0.0
	cam_base_y = 0.0
	chase_fov = CHASE_FOV
	camera.fov = chase_fov
	camera.global_position = cam_pos
	camera.look_at(cam_look, Vector3.UP)


## Damped spring step with substeps, so big frame steps stay stable.
static func _spring(x: float, v: float, goal: float, stiff: float, damp: float, dt: float) -> Vector2:
	var n := maxi(1, int(ceil(dt * 120.0)))
	var h := dt / n
	for i in n:
		v += ((goal - x) * stiff - v * damp) * h
		x += v * h
	return Vector2(x, v)


func _update_camera(dt: float) -> void:
	# Wait for the checker splash and the handoff to the AI before cutting.
	if state == "done" and state_t >= .9 and player.finished and not free_drive and not _out_place.has(player):
		if speed_lens:
			speed_lens.set_shader_parameter("travel",0.)
		hud.finish_shot(player, camera, state_t - .9)
		_hide_near_camera()
		if spans != null:
			_update_underwater(dt)
		return
	var k := player
	cam_heading = cam_heading.slerp(k.heading, 1.0 - exp(-(4.0 if not k.drifting else 2.6) * dt)).normalized()
	var back := Input.is_action_pressed("look_back") and not Game.autotest
	var dir := -cam_heading if back else cam_heading
	var spd := clampf(k.fspeed / maxf(k.top_base, 1.0), 0.0, 1.5)
	var boosting := k.boost_time > 0.0
	var up := k.ground_up.lerp(Vector3.UP, 0.6).normalized()
	var right := cam_heading.cross(up).normalized()
	# distance on a soft spring: speed-ups and boosts leave the camera behind for
	# a moment and it catches up with a little give
	var air_goal := 0.0
	if not k.fly.is_empty():
		air_goal = 1.0 if k.fly[0] == "glide" else (0.75 if k.fly[0] == "cannon" else 0.45)
	cam_air = lerpf(cam_air, air_goal, 1.0 - exp(-(2.2 if air_goal > cam_air else 1.4) * dt))
	# Start above the driver's sightline. Blend towards the existing glide
	# framing so the wider road view does not shrink the kart in midair.
	var corner := smoothstep(.22,.83,absf(k.in_steer))
	var d := _spring(cam_dist, cam_dist_v, CHASE_DISTANCE + spd * .12 + corner*.39 + (.48 if boosting else 0.) + cam_air * 2.56, 55.0, 11.0, dt)
	cam_dist = d.x
	cam_dist_v = d.y
	# higher chase camera tilted down: the kart sits low in frame and the road
	# right in front of it (hazards, item boxes) stays clear of sparks and the driver
	var height := CHASE_HEIGHT + spd * .14 + cam_air * 1.59 + absf(cam_side)*.33 + (cam_dist-CHASE_DISTANCE)*.18
	# the kart's hop off the road is followed with a little lag; landings dip
	var kq := _surface(k.position, k.track_idx)
	var kh := (k.position - (kq[0] as Vector3)).dot(kq[1] as Vector3)
	cam_base_y = clampf(lerpf(cam_base_y, kh, 1.0 - exp(-(7.0 if kh > cam_base_y else 12.0) * dt)), kh - 0.9, kh + 0.6)
	if not k.fly.is_empty():
		_p_air_t = maxf(_p_air_t, 0.6)   # a big landing always gets its dip and shake
	if not k.grounded:
		_p_air_t += dt
	else:
		if _p_air_t > 0.32 and state != "countdown":
			var hard := clampf(_p_air_t, 0.3, 1.2)
			shake(0.12 + hard * 0.18)
			cam_dip_v -= 2.4 * hard
		_p_air_t = 0.0
	var dp := _spring(cam_dip, cam_dip_v, 0.0, 140.0, 13.0, dt)
	cam_dip = dp.x
	cam_dip_v = dp.y
	# swing out and bank gently into drifts and turns
	var side_goal := k.drift_dir * .96 if k.drifting else k.in_steer*.34*minf(spd,1.)
	cam_side = lerpf(cam_side, side_goal, 1.0 - exp(-3.2 * dt))
	var roll_goal := (k.drift_dir * 0.032 if k.drifting else 0.0) + k.in_steer * 0.012 * minf(spd, 1.0)
	if k.spin_time > 0.0 or back:
		roll_goal = 0.0
	cam_roll = lerpf(cam_roll, roll_goal, 1.0 - exp(-3.0 * dt))
	cam_pos = k.position - up * (kh - cam_base_y) - dir * cam_dist + up * (height + cam_dip * 0.35)
	# Offset the lens at speed to see around the driver. Ease back to
	# centre alongside a wall and when the glider opens.
	var room_side := 1.-smoothstep(.48,.87,absf(k.lat)/maxf(1.,track.hw[k.track_idx]))
	var shoulder := -.38 * room_side * smoothstep(.12,.86,spd) * (1.-cam_air)
	cam_pos += right * (cam_side+shoulder)
	# keep the camera above the road surface
	var q := _surface(cam_pos, k.track_idx)
	var h := (cam_pos - (q[0] as Vector3)).dot(q[1] as Vector3)
	if h < 1.0:
		cam_pos += (q[1] as Vector3) * (1.0 - h)
	# look-ahead: aim a little into the coming bend
	var look_target := k.position + dir * 9.0 + up * (CHASE_AIM-.36*cam_air)
	var ahead_goal := Vector3.ZERO
	if not back and k.spin_time <= 0.0 and not free_drive:
		# how much the road turns over the next stretch (independent of where
		# the kart sits across the road), and aim a quarter of the way into it
		var ia := k.track_idx + int(14.0 + spd * 8.0)
		var f0 := track.fwd[track.widx(k.track_idx)]
		var f1 := track.fwd[track.widx(ia)]
		var yaw := clampf(f0.signed_angle_to(f1, up), -0.7, 0.7)
		if f0.dot(dir) > 0.3:
			ahead_goal = (dir.rotated(up, yaw * 0.25) - dir) * 9.0
	cam_look_off = cam_look_off.lerp(ahead_goal, 1.0 - exp(-2.5 * dt))
	cam_look = look_target + cam_look_off
	# shake: smooth noise, not per-frame jitter
	shake_amt = maxf(shake_amt - dt * 1.6, 0.0)
	var st := Time.get_ticks_msec() * 0.001
	var sh := Vector3(sin(st * 31.0) + 0.5 * sin(st * 57.3 + 1.3), sin(st * 27.1 + 2.1) + 0.5 * sin(st * 49.7), sin(st * 35.3 + 4.0)) * (shake_amt * 0.13)
	var sroll := sin(st * 29.0 + 0.7) * shake_amt * 0.03
	camera.global_position = cam_pos + sh
	var fwd := (cam_look - camera.global_position).normalized()
	var cup := (Vector3.UP + fwd.cross(Vector3.UP).normalized() * (cam_roll + sroll)).normalized()
	camera.look_at(cam_look, cup)
	# A low reverse view keeps the nearest rival visible alongside our kart.
	if back:
		# Keep the reverse lens on the inside of the barrier. Ease out of
		# the three-quarter angle as we approach the edge or take flight.
		var room := 1.-smoothstep(.38,.86,absf(k.lat)/maxf(1.,track.hw[k.track_idx]))
		var yaw := .48 * room * (1.-cam_air)
		var arm := cam_heading.slerp(k.heading,.72).rotated(up,-yaw)
		var tall: bool = k.char_data.get("chassis","") in ["rig","titan"]
		var reach := 4.84 if tall else 4.07
		cam_pos = k.position + arm * (reach + cam_air*1.28) + up * (1.49 + cam_air)
		var road := _surface(cam_pos,k.track_idx)
		var normal: Vector3 = road[1]
		cam_pos += normal * maxf(0., 1. - (cam_pos - road[0]).dot(normal))
		camera.global_position = cam_pos
		camera.look_at(k.position + up * (1.08 if tall else .94) + arm.cross(up) * (.13+.105*room), up)
	_hide_near_camera()
	# FOV: widens with speed, kicks out on a boost and eases back
	fov_boost = maxf(fov_boost - dt * 2.0, 0.0)
	var target_fov := CHASE_FOV + spd * 2.4 + (6.0 if boosting else 0.0) + fov_boost * fov_boost * 3.5 + cam_air*9.5
	chase_fov = lerpf(chase_fov, target_fov, 1.0 - exp(-(9.0 if target_fov > chase_fov else 3.5) * dt))
	camera.fov = 44. if back else chase_fov
	if speed_lens:
		speed_lens.set_shader_parameter("travel", smoothstep(.45,1.45,spd)*(-1. if back else 1.))
	if spans != null:
		_update_underwater(dt)


func _hide_near_camera() -> void:
	# The child kart applies visibility when it updates its pose later in
	# this frame. Otherwise the spin-out blink overwrites camera culling.
	var lens := camera.global_position
	var line := (player.global_position - lens).slide(Vector3.UP)
	var reach := line.length()
	var forward := line.normalized()
	for other in karts:
		if other == player:
			other.camera_distance_sq = INF
			continue
		var delta: Vector3 = other.global_position - lens
		other.camera_distance_sq = delta.length_squared()
		# A deployed wing is wider than the kart. Test the corridor from
		# the lens to our tail, excluding rivals alongside or on another deck.
		var wing: bool = not other.fly.is_empty() and other.fly[0] == "glide"
		var depth := delta.dot(forward)
		if depth < -1. or depth > reach - (1. if wing else 1.85):
			continue
		var lateral := absf(delta.dot(forward.cross(Vector3.UP)))
		var sight_y := lerpf(lens.y, player.global_position.y + 1., clampf(depth / maxf(reach, .01), 0., 1.))
		var gap := sight_y - other.global_position.y
		if gap > -.35 and gap < (3.65 if wing else 2.35) and lateral < (2.75 if wing else 1.22):
			other.camera_distance_sq = 0.


## Under the water on the Horizons dive sections: thick tinted fog and a blue-green
## wash while the camera is below the surface, the course's own light once it is out.
func _update_underwater(dt: float) -> void:
	var q := track.query(camera.global_position, player.track_idx)
	var ci: int = q["i"]
	var depth: float = spans.depths[ci]
	var under := 0.0
	if depth > 0.0:
		var hc := (camera.global_position - (q["c"] as Vector3)).dot(Vector3.UP)
		under = clampf((depth - hc) * 1.5, 0.0, 1.0)
	var previous := _uw
	_uw = move_toward(_uw, under, dt * 4.0)
	if previous != _uw and Game.graphics > 0:
		for kart in karts:
			kart.model.set_reflected_weather(0., _uw)
	if _uw <= 0.0 and _uw_tint == null:
		return
	var deep := Color(0.05, 0.42, 0.52)
	env.fog_light_color = _fog_dry.lerp(deep, _uw)
	env.fog_density = lerpf(_fog_dry_density, 0.016, _uw)
	if _uw_tint == null:
		var cl := CanvasLayer.new()
		cl.layer = 0
		add_child(cl)
		_uw_tint = ColorRect.new()
		_uw_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_uw_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(_uw_tint)
	_uw_tint.color = Color(0.1, 0.55, 0.62, 0.2 * _uw)
	_uw_tint.visible = _uw > 0.0


## A kart left the road on a jump, cannon or glide.
func on_launch(k: Kart, kind: String) -> void:
	stat("launch_" + kind)
	if k != player:
		return
	if Game.autotest:
		print("[autotest] player %s launch at t=%.2f" % [kind, race_time])
	match kind:
		"cannon":
			shake(0.45)
			fov_boost = 1.4
			cam_dist_v += 3.0
		"glide":
			fov_boost = 0.6
		_:
			shake(0.15)


## A kart flew through a ring on a crossing.
func on_ring(k: Kart, pos: Vector3) -> void:
	stat("ring")
	if k == player or k.position.distance_to(player.position) < 40.0:
		burst(pos, Color(1.0, 0.85, 0.35))


func _update_scenery(dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for n in builder.animated:
		match n.get_meta("anim", ""):
			"balloon":
				var base: Vector3 = n.get_meta("base")
				var ph: float = n.get_meta("phase")
				n.position = base + Vector3(sin(t * 0.05 + ph) * 25.0, sin(t * 0.4 + ph) * 2.0, cos(t * 0.04 + ph) * 25.0)
				n.rotation.y += dt * 0.05
			"boat":
				var base2: Vector3 = n.get_meta("base")
				var ph2: float = n.get_meta("phase")
				n.position = base2 + Vector3(0, sin(t * 1.2 + ph2) * 0.15, 0)
				n.rotation.z = sin(t * 0.9 + ph2) * 0.05
				n.rotation.x = sin(t * 0.7 + ph2) * 0.03
			"spin":
				n.rotation.y += dt * 0.8


# ------------------------------------------------------------------ autotest

var _auto_wet := false


func _autotest(dt: float) -> void:
	auto_log_t += dt
	if player and (player.immersion > 0.9) != _auto_wet:
		_auto_wet = not _auto_wet
		print("[autotest] player %s water at t=%.2f" % ["into" if _auto_wet else "out of", race_time])
	if auto_log_t > 10.0 and state == "race":
		auto_log_t = 0.0
		var line := "[autotest] t=%.0fs" % race_time
		for k in karts:
			line += "  %s:L%d P%d %.0fm/s" % [k.display_name, k.lap, k.place, k.fspeed]
		print(line)
	if Game.shots_dir != "" and shot_index < shot_times.size():
		var s: Array = shot_times[shot_index]
		var t: float = state_t if state == "countdown" and s[0] == "grid" else race_time
		var intro_shot: bool = String(s[0]).begins_with("intro")
		if intro_shot:
			if state == "intro" and state_t >= s[1]:
				_save_shot(s[0])
				shot_index += 1
		elif (s[0] == "grid" and state == "countdown" and state_t >= s[1]) or (s[0] != "grid" and state not in ["countdown", "intro"] and race_time >= s[1]):
			_save_shot(s[0])
			shot_index += 1
	if Game.shots_dir != "" and shot_index >= shot_times.size() and not Game.title_shot:
		print("[autotest] shots done")
		Game.request_quit(0)
		return
	if results_shown and state_t > 4.5:
		if Game.shots_dir != "":
			_save_shot("results")
		print("[autotest] done")
		Game.request_quit(0)
	if race_time > 600.0:
		print("[autotest] TIMEOUT: race did not finish in 10 minutes")
		Game.request_quit(1)


func _save_shot(shot_name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := Game.shots_dir.path_join("race_%s.png" % shot_name)
	img.save_png(path)
	print("[autotest] saved ", path)


# ------------------------------------------------------------------ Starway modes

## Shuffle before taking 23 opponents so all drivers can appear. Reuse a
## driver with a different body only when a smaller roster needs a second pass.
func _spawn_rally() -> void:
	var cls: Dictionary = Game.SPEED_CLASSES[Game.speed_class]
	var field: Array = []
	for copy in 3:
		var candidates := range(Game.CHARACTERS.size())
		if copy == 0:
			candidates.erase(Game.player_character)
		candidates.shuffle()
		for i in candidates:
			field.append([i, copy])
			if field.size() == Game.RALLY_FIELD - 1:
				break
		if field.size() == Game.RALLY_FIELD - 1:
			break
	# the player starts in the fourth row: the first cut takes 16 of 24
	field.insert(mini(12, field.size()), [Game.player_character, -1])
	for slot in field.size():
		var ci: int = field[slot][0]
		var copy: int = field[slot][1]
		var is_p := copy < 0
		var cd: Dictionary = Game.player_cdata() if is_p else (Game.CHARACTERS[ci] as Dictionary).duplicate()
		if copy > 0:
			var bodies: Array = []
			for c in Game.CHASSIS:
				if c["id"] != cd["weight"]:
					bodies.append(c["id"])
			cd["chassis"] = bodies[(copy - 1) % bodies.size()]
		var k := Kart.new()
		k.setup(track, cd, ci, is_p, cls["top"] if is_p else Game.bot_top(cls["top"]))
		if copy > 0:
			k.display_name = "%s %d" % [cd["name"], copy + 1]
		k.race = self
		k.spans = spans
		k.name = "Kart_%s_%d" % [cd["name"], slot]
		add_child(k)
		var row := slot / 4
		var col := slot % 4
		k.place_at(track.widx(-9 - row * 10 - col * 2), [-6.6, -2.2, 2.2, 6.6][col])
		if is_p:
			player = k
			if Game.autotest:
				k.controller = AIDriver.new(999, 1.0)
		else:
			var skill: float = Game.bot_skill(slot, 0.0037)
			k.controller = AIDriver.new(ci * 31 + 7 + copy * 101, skill)
		k.lap_completed.connect(_on_lap)
		k.finished_race.connect(_on_finish)
		karts.append(k)


## After a full simulation step: count the karts over the current cut line, and once
## enough are through, everyone else is out, placed by how far round they got.
func _rally_cut() -> void:
	if _stage >= Game.RALLY_CUTS.size():
		return
	# one cut at the end of each lap but the last (24 -> 16 -> 8 over three laps)
	var line := track.length * Game.laps * (_stage + 1) / float(Game.RALLY_CUTS.size() + 1)
	var cap: int = Game.RALLY_CUTS[_stage]
	var alive: Array = []
	for k in karts:
		if not _out_place.has(k):
			alive.append(k)
			if not _through.has(k) and k.race_dist >= line:
				_through[k] = true
	if _through.size() < mini(cap, alive.size()):
		return
	var cut: Array = alive.filter(func(k: Kart) -> bool: return not _through.has(k))
	# Two karts can cross in the same step: only the first `cap` go through (the
	# furthest round), so the cut always leaves exactly 16, then 8.
	if _through.size() > cap:
		var over: Array = _through.keys()
		over.sort_custom(func(a: Kart, b: Kart) -> bool: return a.race_dist > b.race_dist)
		for j in range(cap, over.size()):
			_through.erase(over[j])
			cut.append(over[j])
	cut.sort_custom(func(a: Kart, b: Kart) -> bool: return a.race_dist > b.race_dist)
	var base := alive.size() - cut.size()
	_stage += 1
	_through.clear()
	var player_out := false
	for j in cut.size():
		player_out = player_out or cut[j] == player
		_retire(cut[j], base + j + 1)
	if Game.autotest:
		print("[autotest] rally cut %d at %.0f m: %d through, %d out%s (player at %.0f m)" % [_stage, line, base, cut.size(), ", player out" if player_out else "", player.race_dist])
	if not player_out and state == "race":
		hud.banner("TOP %d THROUGH" % base if _stage < Game.RALLY_CUTS.size() else "FINAL %d: RACE TO THE LINE" % base, Color(1.0, 0.82, 0.3), 2.4)
		Game.play_sfx("final_lap" if _stage == Game.RALLY_CUTS.size() else "lap", -2.0)


func _retire(k: Kart, place: int) -> void:
	_out_place[k] = place
	_out_rows.append({"place": place, "name": k.display_name, "char": k.char_data["name"], "time": race_time,
		"player": k == player, "done": false, "color": k.char_data["kart"]})
	if k == player:
		player.place = place
		state = "done"
		state_t = 0.0
		player.controller = AIDriver.new(1234, 0.9)   # it drives on as a spectator, no longer counted
		hud.show_center("ELIMINATED", Color(1.0, 0.45, 0.5), 2.5)
		Game.play_sfx("bump", -2.0, 0.6)
		Game.stop_music()
		if Game.autotest:
			print("[autotest] player eliminated in %s" % Game.ordinal(place))
		return
	if k.position.distance_to(player.position) < 60.0:
		burst(k.position + Vector3.UP * 1.2, k.char_data["kart"])
	karts.erase(k)
	pad_cooldown.erase(k)
	k.queue_free()


func _rally_rows() -> Array:
	var live: Array = karts.filter(func(k: Kart) -> bool: return not _out_place.has(k))
	live.sort_custom(func(a: Kart, b: Kart) -> bool:
		if a.finished != b.finished:
			return a.finished
		if a.finished:
			if a.finish_time != b.finish_time:
				return a.finish_time < b.finish_time
			return finish_order.find(a) < finish_order.find(b)
		return a.race_dist > b.race_dist)
	var lead_t := 0.0
	for k in live:
		if k.finished:
			lead_t = k.finish_time if lead_t == 0.0 else minf(lead_t, k.finish_time)
	var race_len := track.length * Game.laps
	var avg_speed := race_len / lead_t if lead_t > 0.0 else 24.0
	var rows: Array = []
	for i in live.size():
		var k: Kart = live[i]
		var t := k.finish_time if k.finished else race_time + (race_len - k.race_dist) / maxf(avg_speed, 1.0)
		rows.append({"place": i + 1, "name": k.display_name, "char": k.char_data["name"], "time": t,
			"player": k == player, "done": k.finished, "color": k.char_data["kart"]})
	var outs := _out_rows.duplicate()
	outs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["place"] < b["place"])
	rows.append_array(outs)
	return rows


func _show_starway_results() -> void:
	var rows: Array = []
	var record := false
	if free_drive:
		rows = [{"place": 1, "name": player.display_name, "char": player.char_data["name"], "time": player.finish_time,
			"player": true, "done": true, "color": player.char_data["kart"]}]
		record = Game.submit_time(player.finish_time)
	else:
		var all := _rally_rows()
		var pp := player.place
		for r in all:
			if r["player"]:
				pp = int(r["place"])
		# the final eight, and the player's own row when they went out earlier
		for r in all:
			if int(r["place"]) <= Game.RALLY_CUTS[-1] or r["player"]:
				rows.append(r)
		player.place = pp
		if player.finished:
			record = Game.submit_time(player.finish_time)
		Game.last_results = all
	if free_drive:
		Game.last_results = rows
	hud.show_results(rows, player.place, record)
	if Game.autotest:
		for r in (Game.last_results as Array):
			print("[autotest] %s %s %s%s" % [Game.ordinal(r["place"]), r["name"], Game.format_time(r["time"]), "" if r["done"] else " (out)" if rally and int(r["place"]) > Game.RALLY_CUTS[-1] else ""])
		var keys := stats.keys()
		keys.sort()
		for key in keys:
			print("[autotest] stat %s = %d" % [key, stats[key]])


## Free Drive: the player roams off the road; the twelve stars wait around the world.
func _setup_free_drive() -> void:
	player.roam = true
	var obstacles: Array = builder.get("obstacles") if builder.get("obstacles") != null else []
	for o in obstacles:
		var r: float = o.z + Kart.RADIUS
		for cx in range(floori((o.x - r) / 16.0), floori((o.x + r) / 16.0) + 1):
			for cz in range(floori((o.y - r) / 16.0), floori((o.y + r) / 16.0) + 1):
				var key := Vector2i(cx, cz)
				if not _roam_cells.has(key):
					_roam_cells[key] = []
				_roam_cells[key].append(o)
	var star_mesh := _star_mesh()
	var star_mat := U.emissive(Color(1.0, 0.82, 0.3), 3.0)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(1.0, 0.8, 0.35, 0.22)
	var beam := CylinderMesh.new()
	beam.top_radius = 0.9
	beam.bottom_radius = 1.4
	beam.height = 60.0
	beam.radial_segments = 12
	beam.cap_top = false
	beam.cap_bottom = false
	for t in StarwayRoute.TARGETS:
		var m := Node3D.new()
		m.name = "Star%d" % markers.size()
		m.position = Vector3(t.x, StarwayRoute.ground(t) + 1.7, t.y)
		var star := MeshInstance3D.new()
		star.name = "Star"
		star.mesh = star_mesh
		star.material_override = star_mat
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(star)
		var col := MeshInstance3D.new()
		col.name = "Beam"
		col.mesh = beam
		col.material_override = beam_mat
		col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		col.position = Vector3.UP * 29.0
		m.add_child(col)
		add_child(m)
		markers.append(m)
	if Game.autotest:
		player.controller = null   # driven by _roam_pilot instead


## A five-pointed star, 1.1 m across the points and 0.36 m thick, standing upright.
func _star_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	for j in 10:
		var a := PI * 0.5 + j * TAU / 10.0
		var r := 1.1 if j % 2 == 0 else 0.46
		rim.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	var front := Vector3(0, 0, 0.18)
	var back := Vector3(0, 0, -0.18)
	for j in 10:
		var a := rim[j]
		var b := rim[(j + 1) % 10]
		for tri in [[front, a, b], [back, b, a]]:
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				st.set_normal(n)
				st.add_vertex(v)
	return st.commit()


func _collect_stars() -> void:
	for m in markers:
		if not m.visible:
			continue
		var d := Vector2(m.position.x - player.position.x, m.position.z - player.position.z)
		if d.length() < 4.0 and absf(m.position.y - player.position.y) < 7.0:
			m.visible = false
			stars_found += 1
			stat("star_collected")
			burst(m.position, Color(1.0, 0.85, 0.35))
			Game.play_sfx("item_get", -1.0, 1.0 + 0.04 * stars_found)
			if Game.autotest:
				print("[autotest] star %d of %d at t=%.1f" % [stars_found, markers.size(), race_time])
			if stars_found < markers.size():
				hud.banner("STAR %d OF %d" % [stars_found, markers.size()], Color(1.0, 0.85, 0.35), 1.6)
			elif not player.finished:
				player.finished = true
				player.finish_time = race_time
				player.finished_race.emit(player)


## The obstacle circles (x, z, radius) that may touch a kart at p.
func roam_near(p: Vector2) -> Array:
	return _roam_cells.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), [])


## Ground point and normal under pos: the hills in Free Drive, the road elsewhere.
func _surface(pos: Vector3, hint: int) -> Array:
	if free_drive:
		var p := Vector2(pos.x, pos.z)
		return [Vector3(pos.x, StarwayRoute.ground(p), pos.z), StarwayRoute.normal(p)]
	var q := track.query(pos, hint)
	return [q["c"], q["up"]]


## Autotest driver for Free Drive: heads for the nearest star round the obstacles,
## backs off when it gets stuck.
var _pilot_stuck := 0.0
var _pilot_back := 0.0
var _pilot_from := Vector2.ZERO
var _pilot_detour := 0.0
var _pilot_side := 1.0

var _roam_log := 0.0


func _roam_pilot(k: Kart, dt: float) -> void:
	var p := Vector2(k.position.x, k.position.z)
	var best := INF
	var goal := p
	for m in markers:
		if m.visible:
			var t := Vector2(m.position.x, m.position.z)
			if p.distance_squared_to(t) < best:
				best = p.distance_squared_to(t)
				goal = t
	var want := (goal - p).normalized()
	var h := Vector2(k.heading.x, k.heading.z).normalized()
	# steer round obstacles in a 26 m cone ahead
	var seen := {}
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var key := Vector2i(floori(p.x / 16.0) + dx, floori(p.y / 16.0) + dz)
			for o in _roam_cells.get(key, []):
				if seen.has(o):
					continue
				seen[o] = true
				var rel := Vector2(o.x, o.y) - p
				var ahead := rel.dot(h)
				if ahead <= 0.0 or ahead > 26.0:
					continue
				var side := rel.dot(h.orthogonal())
				var clear: float = o.z + 3.2
				if absf(side) < clear and rel.length() < best:
					want += -h.orthogonal() * signf(side if absf(side) > 0.01 else 1.0) * (1.6 * (1.0 - ahead / 26.0))
	if p.length() > StarwayRoute.RADIUS - 25.0:
		want += -p.normalized()
	want = want.normalized()
	# after backing out of a pocket, swing wide to one side for a while
	# (alternating sides) so the next try takes another way round
	if _pilot_detour > 0.0 and _pilot_back <= 0.0:
		_pilot_detour -= dt
		want = (want + want.orthogonal() * _pilot_side * 1.6).normalized()
	var steer := clampf(h.angle_to(want) * 2.4, -1.0, 1.0)
	# stuck = barely moving, judged by distance covered (a kart pressed into a
	# corner between two obstacles can still show a little speed)
	if state == "race" and p.distance_to(_pilot_from) < 1.5 * dt:
		_pilot_stuck += dt
	else:
		_pilot_stuck = maxf(_pilot_stuck - dt * 2.0, 0.0)
	_pilot_from = p
	if _pilot_stuck > 1.2:
		_pilot_stuck = 0.0
		_pilot_back = 1.4
		_pilot_detour = 2.5
		_pilot_side = -_pilot_side
	if _pilot_back > 0.0:
		_pilot_back -= dt
		k.in_throttle = 0.0
		k.in_brake = 1.0
		k.in_steer = -steer
	else:
		k.in_throttle = 1.0 if absf(steer) < 0.9 or k.fspeed < 12.0 else 0.4
		k.in_brake = 0.0
		k.in_steer = steer
		# a star off to the side and close: ease off, or the kart circles it for good
		# (its turning circle at roaming speed is wider than the 4 m pick-up)
		var off := absf(h.angle_to(goal - p))
		if best < 40.0 * 40.0 and off > 0.45 and k.fspeed > 9.0:
			k.in_throttle = 0.0
			k.in_brake = 0.6
	_roam_log += dt
	if Game.autotest and _roam_log >= 5.0:
		_roam_log = 0.0
		print("[autotest] roam t=%.0f at %s, star %.0f m away at %s, %.1f m/s, steer %.2f" % [race_time, str(p.round()), sqrt(best), str(goal.round()), k.fspeed, k.in_steer])
	k.in_drift = false
	k.in_item = false
