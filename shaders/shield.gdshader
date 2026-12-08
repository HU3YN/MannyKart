// Bubble shield: a clear shell with a bold, clean rim band and one crisp
// glossy highlight, so it reads as a simple shape over a busy road.
shader_type spatial;
render_mode blend_add, cull_back, unshaded, depth_draw_never, shadows_disabled;

void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = 1.0 - nv;
	// crisp rim band instead of a soft haze
	float rim = smoothstep(0.62, 0.7, edge);
	// the film colour slides slowly around the rim
	float h = fract(UV.x * 2.0 + UV.y * 0.5 + TIME * 0.15);
	vec3 film = 0.6 + 0.4 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67)));
	vec3 c = mix(vec3(0.45, 0.85, 1.0), film, 0.45) * rim * 0.9;
	// a faint body tint so the bubble has volume
	c += vec3(0.03, 0.06, 0.09) * (1.0 - rim);
	// one flat highlight: a clean oval toward the upper left of the view
	vec2 hp = (NORMAL.xy - vec2(-0.42, 0.48)) * vec2(1.0, 1.7);
	float hl = 1.0 - smoothstep(0.17, 0.2, length(hp));
	c += vec3(0.75) * hl;
	ALBEDO = c;
}
