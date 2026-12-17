extends "res://scripts/race.gd"
## Playable reference for the optional festival layers, without registering a
## course or taking over the production race scene.
func _ready() -> void:
	# The normal --autotest switch changes to the stock scene on startup.
	if OS.get_cmdline_user_args().has("--festival-test"):
		Game.autotest = true
		Game.laps = 1
		Game.track_index = 0
	await super()

func _build() -> void:
	super()
	preload("res://scripts/tracks/festival/sky_show.gd").new().build(builder)

func _warm_up() -> void:
	preload("res://scripts/tracks/festival/telemetry.gd").new().install(hud)
	if OS.get_cmdline_user_args().has("--festival-test"):
		_check_festival()
	await super()

# Exercise the add-on in an actual race and report the combined geometry,
# including the flypast that is added after TrackBuilder.build() returns.
func _check_festival() -> void:
	var layer: Control = hud.root.get_node("FestivalTelemetry")
	var count: int = builder._stats(builder.root)[2]
	var key := InputEventKey.new()
	key.keycode = KEY_F4
	key.pressed = true
	layer._unhandled_key_input(key)
	var disabled: bool = not layer.enabled
	layer._unhandled_key_input(key)
	if not disabled or not layer.enabled or count >= 2000000:
		push_error("Festival toggle or course budget failed")
		get_tree().quit(1)
		return
	print("PASS festival toggle and geometry budget, %d triangles" % count)
