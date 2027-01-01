extends SceneTree
## godot --headless --fixed-fps 60 -s tools/shutdown_check.gd
## Exercise the window-close path with active music, a sound effect and a paused tree.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = root.get_node("Game")
	game.play_music("music_menu")
	game.play_sfx("menu_move")
	await process_frame
	if auto_accept_quit or not game._music.playing:
		push_error("Window close handler or menu audio unavailable")
		quit(1)
		return
	paused = true
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	# The first request must win even if the user closes the window twice.
	game.request_quit(1)
	await process_frame
	await process_frame
	if game._music.playing:
		push_error("Music still playing during exit")
		quit(1)
		return
	print("Paused window close stopped playback")
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		await process_frame
	push_error("Quit did not complete")
	quit(1)
