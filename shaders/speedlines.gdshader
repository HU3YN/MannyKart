// Full-screen speed feel: thin radial wind streaks from the screen edges and a
// soft cool vignette. Faint at top speed, strong while boosting. No screen
// reads, so it costs one cheap full-screen pass.
shader_type canvas_item;

uniform float amount : hint_range(0.0, 1.0) = 0.0;   // boost strength
uniform float speed : hint_range(0.0, 1.0) = 0.0;    // high-speed feel
uniform float aspect = 1.7778;
uniform vec3 tint : source_color = vec3(0.72, 0.95, 1.0);

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.56)) * vec2(aspect, 1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	// wind streaks: 110 angular lanes, about a third of them carry a dash at a time
	float lanes = 110.0;
	float a = (ang / 6.28318 + 0.5) * lanes;
	float id = floor(a);
	float f = fract(a);
	float slot = floor(TIME * 3.0 + hash(id) * 7.0);
	float rnd = hash(id * 1.37 + slot * 0.71);
	float on = step(0.66, rnd);
	float w = 0.1 + 0.16 * hash(id + 3.1);
	float prof = 1.0 - smoothstep(w * 0.35, w, abs(f - 0.5));
	float flow = fract(r * 1.3 - TIME * (2.4 + rnd * 2.4) + rnd * 5.0);
	float dash = smoothstep(0.0, 0.12, flow) * (1.0 - smoothstep(0.22, 0.5, flow));
	float reach = smoothstep(0.42 - amount * 0.1, 0.95, r);
	float streak = on * prof * dash * reach;
	float line_a = streak * (amount * 0.62 + speed * 0.2);
	// cool vignette that tightens with speed: frames the kart, adds tunnel feel
	float vig = smoothstep(0.62, 1.25, r) * (speed * 0.22 + amount * 0.26);
	vec3 vig_c = vec3(0.03, 0.05, 0.16);
	float oa = line_a + vig * (1.0 - line_a);
	vec3 col = (mix(vec3(1.0), tint, amount) * line_a + vig_c * vig * (1.0 - line_a)) / max(oa, 0.0001);
	COLOR = vec4(col, oa);
}
