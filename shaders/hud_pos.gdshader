shader_type canvas_item;
// Position number face: anything drawn in pure white gets a warm vertical
// gradient with a crisp glossy band; darker passes (the offset edge and the
// outline) keep their own colour.

uniform vec3 top_col : source_color = vec3(1.0, 0.97, 0.62);
uniform vec3 mid_col : source_color = vec3(1.0, 0.76, 0.12);
uniform vec3 bot_col : source_color = vec3(1.0, 0.42, 0.08);
uniform float y_top = 0.0;
uniform float y_bot = 100.0;

varying vec2 lp;
varying vec4 vcol;

void vertex() {
	lp = VERTEX;
	vcol = COLOR;
}

void fragment() {
	float face = step(0.97, min(vcol.r, min(vcol.g, vcol.b)));
	float t = clamp((lp.y - y_top) / max(y_bot - y_top, 1.0), 0.0, 1.0);
	vec3 g = mix(top_col, mid_col, smoothstep(0.0, 0.5, t));
	g = mix(g, bot_col, smoothstep(0.5, 1.0, t));
	// glossy band: the top part is a touch lighter, split by a clean line
	g += vec3(0.12, 0.1, 0.05) * (1.0 - step(0.42, t));
	COLOR.rgb = mix(COLOR.rgb, g, face);
}
