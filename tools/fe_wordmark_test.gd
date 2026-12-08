extends SceneTree
## Dev tool: renders the wordmark for several candidate names (layout check for the
## rename), mid light sweep, over ink and over a bright still.
##   xvfb-run -a $G --path . --resolution 1600x900 -s tools/fe_wordmark_test.gd -- --out=FILE.png [--names=A|B C|...]

var _out := ""
var _names: Array = ["STARLIGHT CIRCUIT", "APEX", "VELOCITY GRAND PRIX", "TURBO SUMMIT"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--names="):
			_names = Array(a.substr(8).split("|"))
	_go()


func _go() -> void:
	await process_frame
	var WM = load("res://scripts/ui/wordmark.gd")
	var UI = load("res://scripts/menu_ui.gd")
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var vs := root.get_visible_rect().size
	var bg := ColorRect.new()
	bg.color = UI.BLACK
	bg.size = vs
	layer.add_child(bg)
	var still: Texture2D = UI.track_still(0)
	if still:
		var tr := TextureRect.new()
		tr.texture = still
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(vs.x * 0.5, 0)
		tr.size = Vector2(vs.x * 0.5, vs.y)
		layer.add_child(tr)
	var n := _names.size()
	for i in n:
		for side in 2:
			var wm = WM.new(168, 1500.0, _names[i])
			var cw := vs.x * 0.5 - 40.0
			var s := minf(0.9, cw / wm.size.x)
			wm.scale = Vector2.ONE * s
			var cy := vs.y * (i + 0.5) / n
			wm.position = Vector2(vs.x * 0.25 + side * vs.x * 0.5, cy) - wm.size * 0.5
			wm.sweep = 0.45 if side == 0 else -1.0
			layer.add_child(wm)
	for f in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out)
	print("[wordmark] saved ", _out)
	quit(0)
