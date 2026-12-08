// Cheering spectators: each MultiMesh instance bounces with its own phase.
shader_type spatial;

void vertex() {
	float ph = float(INSTANCE_ID) * 1.618;
	VERTEX.y += max(sin(TIME * (5.0 + fract(ph) * 3.0) + ph * 6.0), 0.0) * 0.18;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
}
