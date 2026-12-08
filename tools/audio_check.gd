extends SceneTree
## Checks that the looping sounds are set to loop and keep playing past their length.

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	for n in ["music_race", "music_race_final", "music_results", "music_title", "engine", "engine_low", "engine_high", "skid", "wind", "dirt", "waves"]:
		var w: AudioStreamWAV = load("res://assets/audio/%s.wav" % n)
		print("%s loop_mode=%d begin=%d end=%d frames=%d fmt=%d len=%.2fs" % [n, w.loop_mode, w.loop_begin, w.loop_end, int(round(w.get_length() * w.mix_rate)), w.format, w.get_length()])
	var p := AudioStreamPlayer.new()
	root.add_child(p)
	p.stream = load("res://assets/audio/engine.wav")
	p.play()
	await create_timer(2.6).timeout
	print("engine after 2.6s (clip 1.0s): playing=%s pos=%.2f" % [p.playing, p.get_playback_position()])
	p.stream = load("res://assets/audio/waves.wav")
	p.play()
	await create_timer(7.2).timeout
	print("waves after 7.2s (clip 6.0s): playing=%s pos=%.2f" % [p.playing, p.get_playback_position()])
	quit()
