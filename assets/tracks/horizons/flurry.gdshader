shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color;
uniform float speed;
uniform float radius;
uniform float length_ratio;
uniform float rise;

void vertex() {
	float phase = INSTANCE_CUSTOM.r * 6.283185;
	float cycle = fract(INSTANCE_CUSTOM.g + TIME * speed * (0.75 + 0.4 * INSTANCE_CUSTOM.b));
	float spin = phase + 5.0 * cycle;
	vec3 center = MODEL_MATRIX[3].xyz;
	center.y += mix(1.2, 17.0, mix(1.0 - cycle, cycle, rise));
	center.xz += vec2(sin(phase + cycle * 8.0), cos(phase - cycle * 6.0)) * 2.2;
	float fade = smoothstep(0.0, 0.12, cycle) * smoothstep(0.0, 0.14, 1.0 - cycle);
	fade *= 1.0 - smoothstep(45.0, 86.0, distance(center, CAMERA_POSITION_WORLD));
	vec2 xy = VERTEX.xy * vec2(1.0, length_ratio) * radius * fade;
	xy = mat2(vec2(cos(spin),sin(spin)), vec2(-sin(spin),cos(spin))) * xy;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(center, 1.0) + vec4(xy,0.0,0.0));
}
void fragment() {
	if (distance(UV, vec2(.5)) > .49) discard;
	ALBEDO = tint * 1.35;
}
