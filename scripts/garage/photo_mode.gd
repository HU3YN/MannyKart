extends Control
## Garage camera controls. The selected model stays on the same turntable
## when the menu moves in for a close-up.
const ALBUM := "user://photos"
const LIGHT_ROW := Rect2(1160, 62, 662, 76)
const PLAY := Rect2(100, 940, 248, 72)
const SNAP := Rect2(1326, 940, 290, 72)
const BACK := Rect2(1638, 940, 184, 72)
const NOTICE := Rect2(655, 844, 610, 62)
var stage: MenuStage
var car: Dictionary
var moving := true
var capturing := false
var zoom_target := 0.
var lift_target := 0.
var notice := ""
var notice_time := 0.
var saved := false
var dragging := false
var age := 0.
signal closed


func setup(set_stage: MenuStage) -> void:
	stage = set_stage
	car = Game.CHASSIS[Game.Fleet.index(Game.player_cdata().chassis)]
	size = Vector2(1920,1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.spin_mode = "inspect"
	stage.zoom = 0.


func _button(r: Rect2, label: String, active := false) -> void:
	var fill := MenuUI.GOLD if active else Color(MenuUI.NIGHT, .93)
	MenuUI.panel(self, r, fill, MenuUI.HAIR, 16)
	MenuUI.text(self, r.position + Vector2(0, r.size.y * .5 + 9), label, 25, MenuUI.INK if active else MenuUI.PAPER, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, "strong")


func _draw() -> void:
	var driver: String = Game.player_cdata().name
	var tag := ("Studio    /    " + driver).to_upper()
	MenuUI.pill(self, Rect2(94,51,MenuUI.text_width(tag,19,"caps")+72,44), Color(MenuUI.NIGHT,.94))
	MenuUI.star(self, Vector2(117,74), 15, MenuUI.GOLD)
	MenuUI.text(self, Vector2(145,82), tag, 19, MenuUI.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1, "caps")
	MenuUI.pop_text(self, Vector2(96,154), car.name, 63, MenuUI.PAPER)
	MenuUI.panel(self, LIGHT_ROW, Color(MenuUI.NIGHT, .89), MenuUI.HAIR, 20)
	for i in stage.studio.LIGHTS.size():
		var r := Rect2(1170 + 215*i, 72, 210, 56)
		_button(r, stage.studio.LIGHTS[i][0], stage.studio.lighting == i)
	_button(PLAY, "Pause spin" if moving else "Auto spin")
	_button(SNAP, "P    Save photo", true)
	_button(BACK, "Esc    Back")
	MenuUI.pill(self, Rect2(414,948,838,56),Color(MenuUI.NIGHT,.83))
	MenuUI.text(self, Vector2(353,985), "Drag to orbit     /     Scroll to zoom     /     L for lighting", 23, MenuUI.PAPER2, HORIZONTAL_ALIGNMENT_CENTER, 960, "strong")
	if notice_time > 0:
		_button(NOTICE, notice)


func toggle_spin() -> void:
	moving = not moving
	queue_redraw()


func set_light(index: int) -> void:
	stage.studio.set_lighting(index)
	Game.play_sfx("ui_toggle", -5.0)
	queue_redraw()


func handle(e: InputEvent, pos: Vector2) -> void:
	if capturing:
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			dragging = false
		if not e.pressed:
			return
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				zoom_target = clampf(zoom_target + (2.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -2.0), -7., 17.)
			MOUSE_BUTTON_LEFT:
				if BACK.has_point(pos):
					closed.emit()
				elif PLAY.has_point(pos):
					toggle_spin()
				elif SNAP.has_point(pos):
					save_photo()
				elif LIGHT_ROW.has_point(pos):
					set_light(clampi(int((pos.x - 1165) / 215), 0, 2))
				elif notice_time > 0 and saved and NOTICE.has_point(pos):
					OS.shell_open(ProjectSettings.globalize_path(ALBUM))
				else:
					dragging = true
	elif e is InputEventMouseMotion and dragging and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if moving:
			toggle_spin()
		stage.spin += e.relative.x * .007
		lift_target = clampf(lift_target + e.relative.y * .007, -.74, 2.35)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_L: set_light(stage.studio.lighting + 1)
			KEY_P: save_photo()
			KEY_V: closed.emit()
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_X: set_light(stage.studio.lighting + 1)
			JOY_BUTTON_Y: save_photo()


func _process(dt: float) -> void:
	age += dt
	if capturing:
		return
	if notice_time > 0:
		notice_time -= dt
		if notice_time <= 0:
			queue_redraw()
	var turn := Input.get_axis("ui_left", "ui_right")
	var zoom := Input.get_axis("ui_down", "ui_up")
	for device in Input.get_connected_joypads():
		var stick := Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
		if absf(stick) > .2:
			lift_target = clampf(lift_target + stick * dt * 1.8, -.74, 2.35)
			break
	stage.camera_lift = lerpf(stage.camera_lift, lift_target, 1. - exp(-12. * dt))
	if absf(turn) > .05:
		if moving:
			toggle_spin()
		stage.spin += turn * dt * 1.9
	elif moving and age > .65:
		stage.spin += dt * .32
	zoom_target = clampf(zoom_target + zoom * dt * 18., -7., 17.)
	stage.zoom = lerpf(stage.zoom, zoom_target, 1. - exp(-10. * dt))


func save_photo() -> void:
	if capturing or DisplayServer.get_name() == "headless":
		return
	capturing = true
	# Let the camera settle and the previous screen fade out before capturing.
	while age < 1.0:
		await get_tree().process_frame
	visible = false
	await RenderingServer.frame_post_draw
	var shot := get_viewport().get_texture().get_image()
	visible = true
	capturing = false
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := ALBUM.path_join("%s-%s-%d.png" % [car.id, stamp, Time.get_ticks_msec()])
	var dir_ok := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ALBUM)) == OK
	saved = dir_ok and shot != null and not shot.is_empty() and shot.save_png(path) == OK
	notice = "Photo saved    /    Open folder" if saved else "Couldn't save the photo"
	notice_time = 4.0
	Game.play_sfx("ui_toggle", -4.0)
	queue_redraw()
