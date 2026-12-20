shader_type spatial;
render_mode unshaded;
uniform vec3 light_tone : source_color;
uniform vec3 edge_tone : source_color;
varying vec3 p;
varying vec3 camera_local;
void vertex() {
	p = VERTEX;
	camera_local = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.)).xyz;
}
void fragment() {
	// Project the light bars onto the floor along the reflected view ray.
	// Broaden and attenuate the reflection as it travels from the back wall.
	vec3 ray = reflect(normalize(p-camera_local), vec3(0.,1.,0.));
	float dist = max(0., (5.6+p.z)/max(.01, -ray.z));
	vec3 hit = p + ray*dist;
	float spread = .08 + dist*.054;
	float flank = abs(hit.x - hit.y*.44 + 1.2);
	float bars = 0.;
	for (int i=0; i<3; i++) {
		float d = (flank - 5.1 - float(i)*.36)/spread;
		bars += exp(-d*d)*(i==0 ? .091 : .035);
	}
	float g = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711,.00584))));
	float r = length(p.xz);
	vec3 col = vec3(.012,.014,.028) + light_tone*(.16*exp(-.26*dist)+.024);
	col += edge_tone*bars/(1.+dist*.36);
	col += edge_tone*.026*exp(-5.*abs(r-2.35));
	col *= smoothstep(1.8,2.65,r);
	col += g * .0025;
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(col,vec3(0.)),vec3(.55)) : col;
}
