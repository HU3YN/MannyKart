extends RefCounted
## One screen read before transparent glass, spray, the HUD and menu text.
## Use the existing screen/depth buffers. Low stays on the material-only path.
static func install(camera: Camera3D, stars: float) -> ShaderMaterial:
	# Integrated graphics skip it too: a full-screen pass with depth and mipmapped
	# screen reads costs more there than the rest of the post chain.
	if Game.graphics == 0 or Game.light_gpu() or DisplayServer.get_name() == "headless":
		return null
	var pass_mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	pass_mesh.name = "DaylightLens"
	pass_mesh.mesh = quad
	pass_mesh.position.z = -.25
	pass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass_mesh.ignore_occlusion_culling = true
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/race_lens.gdshader")
	mat.render_priority = -127
	mat.set_shader_parameter("night", clampf(stars,0.,1.))
	mat.set_shader_parameter("fine", Game.graphics == 2)
	pass_mesh.material_override = mat
	camera.add_child(pass_mesh)
	return mat
