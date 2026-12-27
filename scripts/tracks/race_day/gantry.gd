extends RefCounted
## The arch and its lights share a coordinate system. Only scale across the road.
const CANOPY := "res://assets/tracks/race_day/gantry.glb"
const ENAMEL := preload("res://assets/tracks/race_day/enamel.gdshader")
const SILK := preload("res://assets/tracks/race_day/silk.gdshader")
const COLORS := {
	"tropical": [Color("028edc"), Color("00b8a6"), Color("e43b5b")],
	"night": [Color("7452ff"), Color("ef2a79"), Color("0877f4")],
	"snow": [Color("2461ce"), Color("8050ed"), Color("1088dc")],
	"canyon": [Color("e2401c"), Color("bc263e"), Color("ea6a11")],
}


static func install(parent: Node3D, span: float, theme: Dictionary, key: int,
		lights: Array[MeshInstance3D], countdown: bool) -> void:
	var palette: Array = COLORS.get(theme.scenery, COLORS.tropical)
	var color: Color = palette[posmod(key, palette.size())]
	var enamel := ShaderMaterial.new()
	enamel.shader = ENAMEL
	enamel.set_shader_parameter("livery", color)
	enamel.set_shader_parameter("glow", clampf(theme.glow, 0., 1.))
	var canopy := CANOPY
	if theme.get("sunburst", false) or (theme.scenery == "tropical" and theme.stars < .3):
		canopy = "res://assets/tracks/race_day/bay.glb"
		color = Color("cf4936")
		enamel.set_shader_parameter("livery", color)
		enamel.set_shader_parameter("sunburst", true)
	var scene := (load(canopy) as PackedScene).instantiate()
	parent.add_child(scene)
	for part in scene.find_children("*", "MeshInstance3D", true, false):
		part.material_override = enamel
	parent.scale.x = span / 15.2
	var lens := U.sphere(.447, 20, 12)
	var off := U.mat(Color("49151a"), .21)
	for i in 5:
		var lamp := U.mesh_node(lens, off, Vector3((i-2)*1.5,6.91,.957))
		lamp.scale.z = .43
		parent.add_child(lamp)
		lights.append(lamp)
	var cloth := ShaderMaterial.new()
	cloth.shader = SILK
	cloth.set_shader_parameter("twill", load("res://assets/tracks/race_day/twill.png"))
	cloth.set_shader_parameter("livery", color)
	var flags := MB.new()
	var gust := FastNoiseLite.new()
	gust.seed = key
	gust.frequency = .13
	for side in [-1., 1.]:
		var phase := Color(gust.get_noise_1d(side*15.)*.5+.5,0.,0.)
		for i in 25:
			var u := i / 24.
			var x: float = side * (15.2 + u*3.6)
			var a := flags.add(Vector3(x,11.27,0),Vector3.BACK,Vector2(u,0.),phase)
			flags.add(Vector3(x,9.52,0),Vector3.BACK,Vector2(u,1.),phase)
			if i:
				flags.quad(a-2,a-1,a+1,a)
	var silk := U.mesh_node(flags.commit(),cloth)
	silk.extra_cull_margin = .6
	parent.add_child(silk)
	if Game.graphics > 0 and countdown:
		var burst := preload("res://scripts/tracks/race_day/streamers.gd").new()
		burst.prepare(lights[4], key, 220 if Game.graphics == 2 else 124)
		parent.add_child(burst)
