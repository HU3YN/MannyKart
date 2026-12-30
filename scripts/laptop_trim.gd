extends RefCounted
## Laptop path (Game.light_gpu(): the OpenGL renderer or integrated graphics).
## After a course is built, draw scattered scenery over a shorter distance. Only
## nodes that already fade out at a set distance are touched, so roads, walls,
## landmarks and anything a kart can hit keep exactly what they had. Discrete
## graphics cards never run this, so their look is unchanged.

## Share of each visibility range kept: Low, High, Ultra.
const KEEP := [0.5, 0.7, 0.85]
const MIN_RANGE := 60.0


static func apply(root: Node) -> int:
	if not Game.light_gpu():
		return 0
	var keep: float = KEEP[clampi(Game.graphics, 0, 2)]
	return _walk(root, keep)


static func _walk(n: Node, keep: float) -> int:
	var c := 0
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		if gi.visibility_range_end > MIN_RANGE:
			gi.visibility_range_end = maxf(MIN_RANGE, gi.visibility_range_end * keep)
			gi.visibility_range_end_margin = minf(gi.visibility_range_end_margin, gi.visibility_range_end * 0.1)
			c += 1
	for ch in n.get_children():
		c += _walk(ch, keep)
	return c
