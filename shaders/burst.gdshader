// Impact burst on a camera-facing quad (Starlight Circuit's own look): a white-hot
// pop, then a round, saturated body whose bright rim is cut into hooked teeth
// that curl around the edge, and a thin crisp shock ring racing out past it.
// It never fades to see-through: the body is eaten from the centre outward,
// so every frame has hard edges. `age` runs 0..1 and is animated from script.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 body_col : source_color = vec3(1.0, 0.5, 0.12);
uniform vec3 rim_col : source_color = vec3(1.0, 0.95, 0.65);
uniform vec3 hot_col : source_color = vec3(1.0, 0.98, 0.9);
uniform float age = 0.0;
uniform float seed = 0.0;

uniform float pull = 2.0;

void vertex() {
	// billboard, pulled toward the camera so a burst centred on a kart draws in
	// front of that kart instead of being swallowed by it; shrunk to match, so
	// its size on screen is unchanged
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - c;
	float d = max(length(to_cam), 0.001);
	float pd = min(pull, d * 0.5);
	vec3 cp = c + to_cam / d * pd;
	float k = (d - pd) / d;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(cp, 1.0));
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz) * k, 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz) * k, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

float cov_out(float r, float edge, float aa) { return 1.0 - smoothstep(edge - aa, edge + aa, r); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float aa = fwidth(r) * 0.75;
	// body: pops out fast (ease-out) with a lumpy round outline
	float e = 1.0 - pow(1.0 - clamp(age * 1.7, 0.0, 1.0), 3.0);
	float grow = 0.3 + 0.44 * e;
	float scal = 0.06 * sin(a * 7.0 + seed + age * 5.0) + 0.035 * sin(a * 3.0 - seed * 2.0);
	float outer = grow * (1.0 + scal);
	// hollowed from the centre by a wobbly hole that eats the whole body by the end
	float hole = outer * smoothstep(0.3, 1.0, age) * 1.08 * (1.0 + 0.1 * sin(a * 5.0 + seed * 3.0));
	float body = cov_out(r, outer, aa) * (1.0 - cov_out(r, hole, aa));
	// curling rim: a bright band along the outer edge whose inner edge is a
	// sawtooth slanted by depth, so each tooth reads as a hook curling round
	float depth = (outer - r) / max(grow, 0.01);
	float saw = fract(a * 7.0 / 6.2831853 + seed + depth * 2.2 + age * 0.7);
	float rw = grow * (0.04 + 0.17 * saw * saw);
	float rim = 1.0 - cov_out(r, outer - rw, aa);
	vec3 c = mix(body_col, rim_col * 1.15, rim);
	// white-hot first frames: a crisp core that shrinks away inside the body
	float hot = cov_out(r, outer * 0.72 * (1.0 - smoothstep(0.0, 0.24, age)), aa);
	c = mix(c, hot_col * 1.5, hot);
	// shock ring: thin, crisp, runs to the quad edge and thins out to nothing
	float ring_r = 0.25 + 0.72 * (1.0 - pow(1.0 - age, 2.0));
	float ring_w = max(0.05 * (1.0 - smoothstep(0.2, 0.85, age)), 0.0);
	float ring = (1.0 - smoothstep(ring_w - aa, ring_w + aa, abs(r - ring_r))) * step(0.04, age) * step(0.004, ring_w);
	ALBEDO = mix(c, rim_col * 1.3, ring * (1.0 - body));
	ALPHA = clamp(max(body, ring), 0.0, 1.0);
}
