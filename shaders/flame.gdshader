// Exhaust boost flame on an open tube that widens away from the pipe
// (exhaust end at -Y, trailing end at +Y). Bold, flat colour bands with hard
// edges: a concentrated white-violet core at the pipe, then hot pink and
// orange, breaking up into loose yellow-orange tongues at the trailing end.
// The middle of the tube (where it faces the camera) carries a lighter hot
// streak, so the flame reads as a solid body with a bright heart.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 core : source_color = vec3(1.0, 0.96, 1.0);
uniform vec3 violet : source_color = vec3(0.74, 0.42, 1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.16, 0.58);
uniform vec3 orange : source_color = vec3(1.0, 0.4, 0.05);
uniform vec3 tongue : source_color = vec3(1.0, 0.7, 0.12);
uniform float power = 1.0;
uniform float height = 1.0;

varying float along;
varying float ang;

float band(float x, float at) {
	float w = max(fwidth(x) * 0.8, 0.004);
	return smoothstep(at - w, at + w, x);
}

void vertex() {
	along = clamp(VERTEX.y / height + 0.5, 0.0, 1.0); // 0 at the exhaust, 1 at the trailing end
	ang = atan(VERTEX.z, VERTEX.x);
}

void fragment() {
	float t = TIME;
	// tongue length varies around the tube and flickers, so the end is ragged
	float wob = 0.5 + 0.5 * sin(ang * 3.0 + t * 31.0);
	float wob2 = 0.5 + 0.5 * sin(ang * 5.0 - t * 23.0 + 1.7);
	float len = 0.62 + 0.26 * wob + 0.12 * wob2;
	float body = 1.0 - band(along, len);
	// loose tongues: the back half splits into strips that scroll outward
	float strips = fract(ang * 3.0 / 6.2831 + along * 0.5 - t * 2.0);
	float split = step(0.5, along);
	float tongues = mix(1.0, band(strips, 0.08) * (1.0 - band(strips, 0.62)), split);
	float a = body * tongues;
	// how squarely this bit of the tube faces the camera: the tube's middle
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// colour bands from the pipe outward; the middle of the tube runs one band behind
	// (hotter) than its edges, so the bands curve back into a pointed hot heart
	float s = along - 0.12 * smoothstep(0.55, 0.95, facing);
	vec3 c = core;
	c = mix(c, violet, band(s, 0.07));
	c = mix(c, pink, band(s, 0.2));
	c = mix(c, orange, band(s, 0.38));
	c = mix(c, tongue, band(s, 0.56));
	float hot = 1.0 - band(s, 0.07);
	ALBEDO = c * (1.0 + 0.6 * hot) * power;
	ALPHA = a;
}
