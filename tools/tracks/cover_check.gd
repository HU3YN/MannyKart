extends SceneTree
## Run with godot --headless --path . -s tools/tracks/cover_check.gd
## Exercise the real track picker, including the four-race Starway Cup.

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)

func _run() -> void:
	var game = root.get_node("Game")
	var ui = load("res://scripts/menu_ui.gd")
	var covers := {}
	var destinations := []
	game.title_shot = true
	game.menu_screen = "track"
	game.mode = "single"
	game.track_index = 0
	change_scene_to_file("res://scenes/title.tscn")
	await scene_changed
	var menu = current_scene
	for mode in ["single", "time_trial", "gp", "duel", "pure", "sprint", "turbo"]:
		game.mode = mode
		for page in game.CUPS.size():
			var ids: Array = game.cup_tracks(page)
			var count: int = game.CUPS[page].tracks.size()
			_check(ids.size() == count, "Wrong page size on %s %d" % [mode, page])
			game.track_index = ids[0]
			menu._goto("track", 1, true)
			_check(menu.items.size() == count, "Missing cards on %s %d" % [mode, page])
			# The preceding page turn briefly locks input while it slides in.
			while menu._lock > 0.:
				await process_frame
			menu._select(0)
			menu._toggle_preview()
			for slot in ids.size():
				var id: int = ids[slot]
				if slot > 0:
					menu._move("ui_right")
				var art_view = menu._poster
				_check(art_view != null and art_view.course == id, "Preview mismatch on %s %d" % [mode, id])
				if not art_view:
					quit(1)
					return
				_check(art_view.spans.size() == game.track_def(id).get("crossings", []).size(), "Missing feature on %d" % id)
				_check(art_view.route.size() > 2 and art_view.route[0] == art_view.route[-1], "Broken route on %d" % id)
				if mode == "gp":
					_check(game.track_index == ids[0], "Preview changed starting round")
				if mode != "gp":
					_check(game.track_index == id, "Wrong selection on %s %d" % [mode, id])
				if mode != "single":
					continue
				destinations.append(id)
				_check(game.cup_of(id) == page, "Wrong cup for %d" % id)
				var art = ui.track_still(id)
				_check(art != null, "Missing cover for %d" % id)
				if art:
					covers[art.resource_path] = true
				_check(ui._stills.size() <= 12, "Cover cache exceeded three pages")
			menu._move("ui_right")
			_check(menu.sel == 0, "Preview did not wrap within the cup")
			menu._move("ui_left")
			menu._back()
			_check(not menu._poster and menu.sel == ids.size() - 1, "Lost preview focus")
			menu._move("ui_right")
			_check(game.cup_of(game.track_index) == (page + 1) % game.CUPS.size(), "Next page failed")
			menu._move("ui_left")
			_check(game.cup_of(game.track_index) == page, "Previous page failed")
			await process_frame
			await process_frame
	# Elimination and Free Drive reach their own courses from the Arcade menu
	destinations.append_array(game.FIXED_COURSE.values())
	destinations.sort()
	_check(destinations == range(game.TRACK_NAMES.size()), "Missing or repeated destination")
	_check(covers.size() == destinations.size() - game.FIXED_COURSE.size(), "Repeated artwork")
	game.start_cup(game.CUPS.size() - 1)
	_check(game.cup_tracks(game.cup_index) == [30, 31, 32, 33], "Incorrect Starway race order")
	_check(game.cup_field.size() == 8, "Wrong GP field size")
	print("cover_check: %d covers, %d failure(s)" % [covers.size(), failures])
	game.request_quit(1 if failures else 0)
