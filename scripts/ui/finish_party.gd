extends Node3D
## Trackside bursts follow the road after the timing line. One opaque batch
## reuses the shader from the starting grid. Never sample the simulation RNG.
const COLORS := [Color("ffbc31"), Color("fff4bc"), Color("ff714e"), Color("26dfcf"), Color("ffcb44")]
var material := ShaderMaterial.new()
var fill := OmniLight3D.new()
var flypast: Node3D
var line_frame: Transform3D


func setup(track: TrackData, k: Kart) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42017
	var paper := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var piece := QuadMesh.new()
	piece.size = Vector2(.113, .267)
	batch.mesh = piece
	batch.instance_count = 216 if Game.graphics == 0 else 416
	var line := track.widx(k.track_idx - roundi(k.fspeed * .9))
	for i in batch.instance_count:
		var sample := track.widx(line + rng.randi_range(2, 88))
		var side := 1. if i % 2 else -1.
		var at := track.point_at(sample, side * rng.randf_range(3.9, 8.6))
		var scale := rng.randf_range(.68, 1.35)
		batch.set_instance_transform(i, Transform3D(track.basis_at(sample).scaled(Vector3.ONE*scale), at))
		batch.set_instance_color(i, COLORS[i % COLORS.size()])
	paper.multimesh = batch
	paper.extra_cull_margin = 14.
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.shader = preload("res://shaders/grid_paper.gdshader")
	material.set_shader_parameter("finish", true)
	paper.material_override = material
	add_child(paper)
	# A warm bounce on the eyes and fairing, with no extra shadow pass.
	fill.light_color = Color("ffefd9")
	fill.light_energy = .78
	fill.omni_range = 4.5
	fill.shadow_enabled = false
	add_child(fill)
	if k.race and k.race.builder:
		flypast = k.race.builder.root.get_node_or_null("BayFlypast")
		if flypast:
			fill.light_color = Color("ffdfbe")
			fill.light_energy = .49
			fill.light_specular = .32
			flypast.reparent(self)
			line_frame = Transform3D(track.basis_at(0), track.point_at(0, 0.))
			flypast.show()


func pose(k: Kart, seconds: float, forward: Vector3, up: Vector3) -> void:
	material.set_shader_parameter("clock", seconds)
	fill.position = k.position + forward * 1.65 + up * 2.65
	if flypast:
		var bank := Basis(Vector3.BACK, .15 - .16 * seconds) * Basis(Vector3.RIGHT, .24)
		var pos := Vector3(-21. + 10. * seconds, 8.45 + 1.9 * seconds, -7.)
		flypast.global_transform = line_frame * Transform3D(bank.scaled(Vector3.ONE * .19), pos)
