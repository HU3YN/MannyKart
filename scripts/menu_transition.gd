class_name MenuTransition
extends Control
## The same course art appears in the optional preview and the race transition.
## Lives in a CanvasLayer owned by the Game autoload.
const Poster := preload("res://scripts/ui/course_poster.gd")
var _poster: Poster

var cover := 0.0   # 0 = open, 1 = fully covered
var leave := 0.0   # 0..1 the whole cover fades away
var card_a := 0.0
var card: Dictionary = {}
var busy := false
var progress := 0.0
var _loading := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_busy() -> bool:
	return busy


## Fade the cover in. card: {} for a plain fade, or {"track", "title", "mode"} for the loading screen.
func play_cover(c: Dictionary = {}) -> void:
	busy = true
	_set_card(c)
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	progress = 0.0
	_loading = true
	if _poster and card.has("preview_elapsed"):
		# The same image already fills the viewport. Carry the move across
		# the scene change without fading through black and restarting it.
		_poster.elapsed = card.preview_elapsed
		_poster.modulate.a = 1.
		cover = 1.
		card_a = 1.
		await get_tree().process_frame
		return
	MenuUI.ui_sfx("ui_whoosh", -14.0, 0.95)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "cover", 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not card.is_empty():
		tw.tween_callback(func() -> void: _poster.elapsed = 0.)
		tw.tween_property(self, "card_a", 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished


func play_uncover() -> void:
	_loading = false
	var tw := create_tween().set_ignore_time_scale(true)
	if not card.is_empty():
		tw.tween_property(self, "progress", 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.12)
	tw.tween_callback(MenuUI.ui_sfx.bind("ui_whoosh", -16.0, 1.1))
	tw.tween_property(self, "leave", 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	_clear_poster()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	busy = false


## Show the loading screen instantly (screenshots).
func show_now(c: Dictionary) -> void:
	_set_card(c)
	visible = true
	cover = 1.0
	leave = 0.0
	card_a = 1.0
	progress = 0.0
	_loading = true


func hide_now() -> void:
	_clear_poster()
	visible = false
	cover = 0.0
	leave = 0.0
	card_a = 0.0
	busy = false
	_loading = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _clear_poster() -> void:
	if _poster:
		_poster.hide()
		_poster.queue_free()
		_poster = null


func _set_card(c: Dictionary) -> void:
	_clear_poster()
	card = c
	if card.has("track"):
		_poster = Poster.new()
		_poster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_poster.modulate.a = 0.
		add_child(_poster)
		_poster.setup(card)


func _process(dt: float) -> void:
	if not visible:
		return
	if _poster:
		if _loading:
			# Hold the last part for the signal that the race has finished building.
			progress = lerpf(progress, .86, 1. - exp(-dt / 1.3))
		_poster.progress = progress
		_poster.modulate.a = card_a * (1. - MenuUI.ease_io(leave))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(MenuUI.BLACK, cover * (1. - MenuUI.ease_io(leave))))
