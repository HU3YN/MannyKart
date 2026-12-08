// Self-lit props tinted by vertex x instance colour (night buoys, neon bits).
shader_type spatial;
render_mode unshaded;

uniform float boost = 2.5;

void fragment() {
	ALBEDO = COLOR.rgb * boost;
}
