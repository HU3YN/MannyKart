// Animated chevron boost pad. UV.x across (0..1), UV.y along (0..1, forward = 1).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 color_a : source_color = vec3(1.0, 0.55, 0.05);
uniform vec3 color_b : source_color = vec3(1.0, 0.95, 0.3);

void fragment() {
	vec2 uv = UV;
	float x = abs(uv.x - 0.5) * 2.0;
	float chev = fract(uv.y * 3.0 - x * 0.55 - TIME * 2.2);
	float band = smoothstep(0.0, 0.08, chev) * (1.0 - smoothstep(0.45, 0.55, chev));
	float border = step(0.88, x) + step(0.95, uv.y) + step(uv.y, 0.05);
	vec3 c = mix(color_a * 0.55, color_b, band);
	c = mix(c, vec3(1.0), clamp(border, 0.0, 1.0) * 0.8);
	ALBEDO = c * 2.2;
}
