extends SceneTree
## Pack Material Maker's pattern and thread roughness into one small mipmapped texture.
## godot --headless --path . -s tools/tracks/race_day/pack_twill.gd -- /absolute/export/folder
func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var weave := Image.load_from_file(folder.path_join("twill_albedo.png"))
	var orm := Image.load_from_file(folder.path_join("twill_orm.png"))
	for source in [weave, orm]:
		source.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	var packed := Image.create(128,128,false,Image.FORMAT_RGB8)
	for x in 128:
		for y in 128:
			packed.set_pixel(x,y,Color(weave.get_pixel(x,y).r,orm.get_pixel(x,y).g,0.))
	quit(packed.save_png("res://assets/tracks/race_day/twill.png"))
