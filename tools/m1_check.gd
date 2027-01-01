extends SceneTree
## godot --headless -s tools/m1_check.gd
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var g = root.get_node("Game")
	print("OS ", OS.get_name(), " CPU ", OS.get_processor_name(), " GPU ", RenderingServer.get_video_adapter_name())
	_check(g.is_base_m1("Apple M1", ""), "CPU detection")
	_check(g.is_base_m1("", "Apple M1"), "GPU detection")
	for model in ["Apple M1 Pro", "Apple M1 Max", "Apple M1 Ultra", "Apple M2", "Intel"]:
		_check(not g.is_base_m1(model, model), model)
	var original = g._base_m1
	var preset = g.graphics
	g.height_limit = 0
	g._base_m1 = true
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1600), Vector2i(3840, 2160)]:
		for quality in 3:
			var scale: float = g.m1_scale(quality, size)
			var area: float = size.x * size.y * scale * scale
			_check(area <= [1024001,1600001,10000000][quality], "pixel budget")
			_check(quality != 2 or scale == 1.0, "Ultra")
			print(size, " preset ", quality, " scale ", scale, " pixels ", roundi(area))
	for quality in 3:
		g.graphics = quality
		g.apply_graphics(Environment.new())
		_check(is_equal_approx(root.scaling_3d_scale, g.m1_scale(quality,root.size)), "viewport scale")
		_check(g.minimum_3d_scale() <= root.scaling_3d_scale, "guard floor")
		if quality < 2:
			_check(root.msaa_3d == Viewport.MSAA_DISABLED, "MSAA")
			_check(not g.screen_effects(), "screen effects")
	if DisplayServer.get_name() == "headless":
		g.graphics = 1
		root.size = Vector2i(2560, 1600)
		await process_frame
		_check(is_equal_approx(root.scaling_3d_scale, 0.625), "Retina resize")
		for i in range(1, g.HEIGHT_LIMITS.size()):
			g.height_limit = i
			g.apply_graphics(Environment.new())
			var expected := minf(0.625, float(g.HEIGHT_LIMITS[i]) / 1600)
			_check(is_equal_approx(root.scaling_3d_scale, expected), "manual cap %d" % i)
			_check(g.minimum_3d_scale() <= expected, "manual guard floor")
		g.height_limit = 0
		root.size = Vector2i(3840, 2160)
		await process_frame
		_check(is_equal_approx(root.scaling_3d_scale, g.m1_scale(1,root.size)), "external display")
	g.graphics = preset
	g._base_m1 = original
	print("m1_check: %d failure(s)" % failures)
	quit(int(failures > 0))
