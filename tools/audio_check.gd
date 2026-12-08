extends SceneTree
## Checks the mixer buses and that every looping sound (WAV loops and Ogg music) is set to
## loop and keeps playing past its length.

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var names := []
	for i in AudioServer.bus_count:
		var fx := []
		for e in AudioServer.get_bus_effect_count(i):
			fx.append(AudioServer.get_bus_effect(i, e).get_class())
		names.append("%s(%.1f dB -> %s %s)" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i), AudioServer.get_bus_send(i), ",".join(fx)])
	print("buses: ", ", ".join(names))
	for b in ["Music", "SFX", "Engine", "UI", "Ambience"]:
		if AudioServer.get_bus_index(b) < 0:
			print("MISSING BUS ", b)
	for n in ["music_title", "music_menu", "music_race", "music_race_final", "music_results"]:
		var p := ""
		for ext in ["ogg", "wav"]:
			if ResourceLoader.exists("res://assets/audio/%s.%s" % [n, ext]):
				p = "res://assets/audio/%s.%s" % [n, ext]
				break
		if p == "":
			print("%s MISSING" % n)
			continue
		var s: AudioStream = load(p)
		if s is AudioStreamOggVorbis:
			print("%s ogg loop=%s offset=%.2f len=%.2fs" % [n, s.loop, s.loop_offset, s.get_length()])
		else:
			var w := s as AudioStreamWAV
			print("%s wav loop_mode=%d len=%.2fs" % [n, w.loop_mode, w.get_length()])
	for n in ["engine", "engine_low", "engine_high", "skid", "wind", "dirt", "waves"]:
		var w: AudioStreamWAV = load("res://assets/audio/%s.wav" % n)
		print("%s loop_mode=%d begin=%d end=%d frames=%d fmt=%d len=%.2fs" % [n, w.loop_mode, w.loop_begin, w.loop_end, int(round(w.get_length() * w.mix_rate)), w.format, w.get_length()])
	for n in ["menu_move", "menu_select", "menu_back", "ui_toggle", "ui_start", "ui_whoosh", "whoosh", "boot_sting", "ident"]:
		var p2 := "res://assets/audio/%s.wav" % n
		print("%s %s" % [n, ("%.2fs" % (load(p2) as AudioStream).get_length()) if ResourceLoader.exists(p2) else "MISSING"])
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
	var res: AudioStream = load("res://assets/audio/music_results.ogg") if ResourceLoader.exists("res://assets/audio/music_results.ogg") else null
	if res:
		p.stream = res
		p.play(maxf(res.get_length() - 1.0, 0.0))
		await create_timer(2.5).timeout
		print("music_results after its end: playing=%s pos=%.2f (looped if small)" % [p.playing, p.get_playback_position()])
	quit()
