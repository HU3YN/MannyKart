shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec2 hubs[4];
uniform bool bike;

void fragment() {
	vec2 p = (UV - .5) * vec2(3.6, 4.2);
	vec2 q = p * (bike ? vec2(2.9,1.1) : vec2(1.3,.98));
	float light = 1. - .74 * exp(-dot(q,q));
	for (int i = 0; i < 4; i++) {
		vec2 d = (p - hubs[i]) * vec2(4.3,3.5);
		light *= 1. - .88 * exp(-dot(d,d));
	}
	ALBEDO = vec3(.009,.012,.025);
	ALPHA = 1. - light;
}
