// Tyre marks laid behind drifting or spinning karts. One MultiMesh holds every
// mark in a ring buffer; each segment fades out over `life` seconds of race time.
// Alpha blend the rubber tint to keep road detail visible under overlapping marks.
// INSTANCE_CUSTOM: r = birth time, g = strength. COLOR = mark colour.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float now = 0.0;
uniform float life = 7.0;

varying float fade;
varying vec3 mark_col;

void vertex() {
	float age = now - INSTANCE_CUSTOM.r;
	fade = INSTANCE_CUSTOM.g * (1.0 - smoothstep(life * 0.4, life, age)) * step(-0.5, age) * step(age, life);
	mark_col = COLOR.rgb;
}

void fragment() {
	// soft edges across the tyre, with faint tread grooves
	float x = UV.x;
	float edge = smoothstep(0.0, 0.2, x) * (1.0 - smoothstep(0.8, 1.0, x));
	float tread = 0.82 + 0.18 * sin(x * 6.2831853 * 3.0);
	float k = clamp(fade * edge * tread, 0.0, 1.0);
	ALBEDO = mark_col * (OUTPUT_IS_SRGB ? .66 : .18);
	ALPHA = .47*k;
}
