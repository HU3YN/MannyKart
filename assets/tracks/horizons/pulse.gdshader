shader_type spatial;
render_mode unshaded;
varying float intensity;

void vertex() {
	// Use the window centre so a whole segment changes brightness as one.
	vec3 p = MODEL_MATRIX[3].xyz;
	float wave = sin(p.x * .063 + p.z * .07 + TIME * 3.5);
	float beat = .5 + .5 * cos(TIME * 12.566);
	float bar = smoothstep(.0, .14, .58 + wave * .28 + beat * .22 - INSTANCE_CUSTOM.x);
	intensity = mix(.28, 1.25, bar);
}
void fragment() {
	ALBEDO = COLOR.rgb * intensity;
}
