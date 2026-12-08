extends SceneTree
# Renders one prize gem on a plain sky so its look can be checked.
func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	var root3 := Node3D.new()
	get_root().add_child(root3)
	var we := WorldEnvironment.new()
	var sm := ProceduralSkyMaterial.new()
	we.environment = get_root().get_node("Game").make_environment(sm)
	root3.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root3.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	ground.material_override = U.mat(Color(0.3, 0.31, 0.36), 0.6)
	root3.add_child(ground)
	for x in [-1.5, 1.5]:
		var b := ItemBox.new()
		b.position = Vector3(x, 1.2, 0)
		root3.add_child(b)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.position = Vector3(0, 1.8, 5.5)
	cam.look_at(Vector3(0, 1.1, 0))
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
