// Radial edge blur while boosting: the screen edges smear outward, the centre
// (kart and road ahead) stays sharp. Only drawn while a boost is on, and only
// on the medium and high graphics tiers (it reads the screen once).
shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7778;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

void fragment() {
	vec2 c = vec2(0.5, 0.56);
	vec2 d = SCREEN_UV - c;
	float r = length(d * vec2(aspect, 1.0));
	float m = smoothstep(0.38, 0.95, r) * strength;
	if (m < 0.004) {
		COLOR = vec4(0.0);
	} else {
		vec3 acc = vec3(0.0);
		float tot = 0.0;
		for (int i = 0; i < 6; i++) {
			float k = float(i) / 5.0;
			float wgt = 1.0 - k * 0.5;
			acc += textureLod(screen_tex, c + d * (1.0 - k * 0.06 * m), 0.0).rgb * wgt;
			tot += wgt;
		}
		COLOR = vec4(acc / tot, smoothstep(0.0, 0.35, m));
	}
}
