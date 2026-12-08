// Drift-spark flare that sits at a rear wheel: a small white-hot core with
// four crisp rays and a faint tinted halo. Additive, camera-facing, kept small
// so it reads clearly without covering the road. Colour comes per kart.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform vec4 tint : source_color = vec4(0.3, 1.0, 0.45, 1.0);
instance uniform float pop = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float seed = NODE_POSITION_WORLD.x * 3.1 + NODE_POSITION_WORLD.z * 1.7;
	float spin = TIME * 9.0 + seed;
	float flick = 0.8 + 0.2 * sin(TIME * 53.0 + seed * 5.0);
	float aa = fwidth(r) * 1.2;
	float core = 1.0 - smoothstep(0.17 - aa, 0.17 + aa, r);
	// long rays and short rays, slowly turning, ray length flickers
	float ray_len = 0.72 + 0.22 * sin(TIME * 41.0 + seed);
	float rays = pow(abs(cos(a * 2.0 + spin * 0.1)), 40.0) * (1.0 - smoothstep(0.15, ray_len, r));
	float rays2 = pow(abs(cos(a * 2.0 + 0.785 + spin * 0.1)), 50.0) * (1.0 - smoothstep(0.1, ray_len * 0.55, r));
	float halo = (1.0 - smoothstep(0.0, 0.62, r));
	halo *= halo * 0.28;
	vec3 hot = vec3(1.0, 1.0, 0.96);
	vec3 col = tint.rgb * (halo + rays2 * 0.9) + mix(tint.rgb, hot, 0.65) * rays + hot * core;
	ALBEDO = col * flick * (1.0 + pop * 0.8);
	ALPHA = 1.0;
}
