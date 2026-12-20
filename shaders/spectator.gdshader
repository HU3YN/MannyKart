// Standing fans: vertex colour is the base (skin / clothes), INSTANCE_CUSTOM.rgb tints
// only the clothes (UV.x = 1 on clothes). Each instance hops with its own phase.
shader_type spatial;

varying vec3 shirt;

void vertex() {
	float ph = float(INSTANCE_ID) * 1.618;
	VERTEX.y += max(sin(TIME * (5.0 + fract(ph) * 3.0) + ph * 6.0), 0.0) * 0.16;
	shirt = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = mix(COLOR.rgb, COLOR.rgb * shirt, step(0.5, UV.x));
	// The mesh library stores linear skin and cloth colours. The OpenGL
	// renderer needs display-space values for the shaded rows under the roof.
	if (OUTPUT_IS_SRGB) {
		ALBEDO = sqrt(max(ALBEDO, vec3(.0)));
		EMISSION = ALBEDO*.19;
	}
	ROUGHNESS = 0.65;
}
