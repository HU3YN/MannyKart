extends RefCounted
## A small travelling fan section and paper streamers at the starting line.
## All placement is seeded locally and the race clock drives the paper.
const Props := preload("res://scripts/scenery_props.gd")
const PALETTE := [Color("ff4554"), Color("ffd545"), Color("00bfef"), Color("fff6df"), Color("45e6b6")]
var paper: MultiMeshInstance3D
var material: ShaderMaterial


func build(race) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(race.def.seed) + 517
	if not race.def.get("starway", false):
		_supporters(race.builder, race.track, rng)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var slip := QuadMesh.new()
	slip.size = Vector2(.086, .205)
	mm.mesh = slip
	mm.instance_count = 180 if Game.graphics == 0 else 360
	var track: TrackData = race.track
	for i in mm.instance_count:
		var index := track.widx(rng.randi_range(-58, 2))
		var side := 1. if i % 2 else -1.
		var pos := track.point_at(index, side * rng.randf_range(4., track.hw[index] + 2.))
		pos.y += rng.randf_range(0., 4.)
		mm.set_instance_transform(i, Transform3D(track.basis_at(index), pos))
		mm.set_instance_color(i, PALETTE[i % PALETTE.size()])
	paper = MultiMeshInstance3D.new()
	paper.multimesh = mm
	paper.extra_cull_margin = 12.
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/grid_paper.gdshader")
	paper.material_override = material
	paper.hide()
	race.add_child(paper)


func update(state: String, t: float) -> void:
	# Hide under the countdown numbers. A second short burst marks GO.
	if state == "done" or (state == "race" and t >= 2.5):
		paper.queue_free()
		paper = null
		material = null
		return
	paper.visible = state == "intro" or state == "race"
	if paper.visible:
		material.set_shader_parameter("launch", state == "race")
		material.set_shader_parameter("clock", t)


func _supporters(builder: TrackBuilder, track: TrackData, rng: RandomNumberGenerator) -> void:
	var deck := MB.new()
	var poses := Props.spectator_variants()
	var groups := []
	for i in poses:
		groups.append({"xforms": [], "colors": []})
	# Leave aisles between the risers. Each short block follows the bend.
	for section in [-51, -39, -27, -15, -4]:
		var i := track.widx(section)
		var basis := builder._flat_frame(i)
		var near_side := track.point_at(i, -track.hw[i] - TrackData.SHOULDER - 3.3)
		# Skip any stand that would overhang an adjacent part of the circuit.
		if builder.track_dist_at(near_side.x, near_side.z) < track.hw[i] + TrackData.SHOULDER + 1.:
			continue
		for row in 2:
			var base := near_side - basis.x * row * 1.45
			var h := .85 + row * 1.03
			builder._box(deck, base + Vector3.UP * (h-1.6), basis.x * .74, Vector3.UP * 1.6, basis.z * 4.65, Color("17306b").srgb_to_linear())
			builder._box(deck, base + Vector3.UP * h, basis.x * .78, Vector3.UP * .095, basis.z * 4.7, Color("ffca34").srgb_to_linear())
			for j in 7:
				var size := rng.randf_range(.92, 1.12)
				var p := base + Vector3.UP * (h+.095) + basis.z * ((j-3)*1.29 + rng.randf_range(-.09,.09))
				var facing := basis * Basis(Vector3.UP, PI*.5 + rng.randf_range(-.26,.26))
				var group: Dictionary = groups[(j+row*3+i) % poses]
				group.xforms.append(Transform3D(facing.scaled(Vector3.ONE * size), p))
				group.colors.append(PALETTE[rng.randi_range(0, PALETTE.size()-1)].srgb_to_linear())
	if deck.is_empty():
		return
	var stands := builder._add_mesh(deck.commit(), builder._vmat(.64), "FanSection")
	stands.visibility_range_end = 155.
	var crowd := ShaderMaterial.new()
	crowd.shader = preload("res://shaders/spectator.gdshader")
	for v in poses:
		var group: Dictionary = groups[v]
		if not group.xforms.is_empty():
			var fans := builder._multi(Props.spectator(v), group.xforms, group.colors, crowd, false, true)
			fans.visibility_range_end = 145.
