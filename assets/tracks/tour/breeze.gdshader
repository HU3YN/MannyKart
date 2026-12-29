shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform bool palm = false;
varying float blade;
varying float tip;

void vertex() {
	// The same moving front crosses the flowers and the palm crowns.
	vec2 root = MODEL_MATRIX[3].xz;
	float phase = dot(root,vec2(.117,.047)) - TIME*1.87;
	float gust = sin(phase) + .38*sin(2.37*phase + 1.3);
	blade = palm ? step(COLOR.r,COLOR.g) : 1.;
	float h = smoothstep(0.,17.,VERTEX.y);
	float span = length(VERTEX.xz-vec2(1.87,-.033));
	tip = palm ? smoothstep(.12,6.3,span)*blade : smoothstep(-.2,.7,VERTEX.y);
	vec3 wave = vec3(.78,.0,.46) * gust * (palm ? h*.23 : tip*.028);
	wave.y += tip*(palm ? .34 : .017)*sin(phase*1.6+dot(VERTEX.xz,vec2(.39,.47)));
	VERTEX += transpose(mat3(MODEL_MATRIX))*wave;
	if (palm) {
		NORMAL = normalize(NORMAL+vec3(.18,0.,.09)*tip*gust);
	}
}

void fragment() {
	// The generator stores linear vertex colours. OpenGL shades in display space.
	vec3 pigment = OUTPUT_IS_SRGB ? sqrt(COLOR.rgb) : COLOR.rgb;
	float facing = clamp(dot(VIEW,NORMAL),0.,1.);
	float petal = smoothstep(.05,.4,pigment.r-pigment.g)*blade;
	ALBEDO = pigment*mix(.84,1.04,tip);
	ROUGHNESS = .92;
	EMISSION = pigment*(.038+blade*(.086+.067*tip)+.081*petal);
	EMISSION += vec3(1.,.54,.18)*blade*tip*(1.-facing)*.044;
}

void light() {
	// Lit edges stay yellow-green when the camera is under a frond.
	float cosine = dot(NORMAL,LIGHT);
	float front = max(0.,(cosine+.23)/1.23);
	float through = max(-cosine,0.)*blade*(.48+.32*tip);
	DIFFUSE_LIGHT += LIGHT_COLOR/PI*ATTENUATION*(front+through*vec3(1.22,.99,.58));
}
