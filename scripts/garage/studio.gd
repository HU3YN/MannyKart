extends Node3D
## A small set rendered by the menu camera only. No race or track resources
## are edited when the player switches lighting.
const LIGHTS := [
	["Gallery", Color("626ae9"), Color("90dfff"), Color("fff4e8"), Color("aac4ff")],
	["Sunset", Color("bd485f"), Color("ffb658"), Color("ffe4c9"), Color("ff8586")],
	["Midnight", Color("274397"), Color("57f5db"), Color("e8f1ff"), Color("72c2ff")],
]
var environment := Environment.new()
var deck := ShaderMaterial.new()
var wall := ShaderMaterial.new()
var floor_mat := ShaderMaterial.new()
var key := DirectionalLight3D.new()
var kicker := OmniLight3D.new()
var fill := OmniLight3D.new()
var lighting := 0
var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _surface(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _drum(radius: float, height: float, y: float, mat: Material) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = radius
	drum.bottom_radius = radius
	drum.height = height
	drum.radial_segments = 144
	_surface(drum, mat, Vector3(0, y, 0))


func build() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://scripts/garage/softboxes.gdshader")
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_mat
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("cddaff")
	environment.ambient_light_energy = .64
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 5.
	environment.glow_enabled = Game.graphics > 0
	environment.glow_intensity = .25
	environment.glow_bloom = .018
	if Game.graphics == 2 and not Game.light_gpu():
		environment.ssao_enabled = true
		environment.ssao_radius = .48
		environment.ssr_enabled = true
		environment.ssr_max_steps = 42

	deck.shader = preload("res://scripts/garage/plinth.gdshader")
	_drum(2.14, .09, -.046, deck)
	var base := StandardMaterial3D.new()
	base.albedo_color = Color("24273a")
	base.metallic = .76
	base.roughness = .31
	_drum(2.09, .15, -.16, base)
	floor_mat.shader = preload("res://scripts/garage/floor.gdshader")
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(42, 42)
	_surface(floor_mesh, floor_mat, Vector3(0,-.225,0))
	wall.shader = preload("res://scripts/garage/gallery.gdshader")
	var backdrop := QuadMesh.new()
	backdrop.size = Vector2(40, 6)
	_surface(backdrop, wall, Vector3(0,2.76,-5.6))

	add_child(key)
	key.rotation_degrees = Vector3(-46,-32,0)
	key.light_energy = .91 if compatibility else 1.32
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 13.
	key.shadow_blur = 2.0
	key.light_specular = .46
	add_child(kicker)
	kicker.position = Vector3(1.86,2.45,-2.34)
	kicker.omni_range = 6.
	kicker.light_energy = 2.55 if compatibility else 3.4
	add_child(fill)
	fill.position = Vector3(2.45,2.25,3.2)
	fill.omni_range = 6.7
	fill.light_energy = 1.85 if compatibility else 2.0
	fill.light_specular = .44
	set_lighting(0)


func set_lighting(i: int) -> void:
	lighting = wrapi(i, 0, LIGHTS.size())
	var palette: Array = LIGHTS[lighting]
	for mat in [deck, wall, floor_mat]:
		mat.set_shader_parameter("light_tone", palette[1])
		mat.set_shader_parameter("edge_tone", palette[2])
	key.light_color = palette[3]
	kicker.light_color = palette[4]
	fill.light_color = palette[3]
	# The compatibility path accumulates studio light in sRGB.
	environment.ambient_light_energy = [.46,.4,.33][lighting] if compatibility else [.64,.57,.42][lighting]
	environment.adjustment_enabled = compatibility
	environment.adjustment_contrast = .93 if compatibility else 1.0


func display(kart: KartModel, col: Color) -> void:
	deck.set_shader_parameter("paint", col)
	deck.set_shader_parameter("bike", kart._bike)
	var points: Array[Vector2] = []
	for wheel in kart._wheel_defs:
		var pos: Vector3 = wheel[0]
		points.append(Vector2(pos.x,pos.z))
	if points.size() == 4:
		deck.set_shader_parameter("hubs", points)
