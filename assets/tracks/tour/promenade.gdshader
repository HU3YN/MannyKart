shader_type spatial;
render_mode specular_disabled;

varying vec3 location;
varying float glass;

void vertex() {
	location = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	// Deep marine blue is reserved for the glazed arches and stair towers.
	glass = step(.043,COLOR.b-COLOR.r)*step(COLOR.r,.06);
}

void fragment() {
	vec3 p = COLOR.rgb;
	if (OUTPUT_IS_SRGB) p = mix(p,sqrt(p),.78);
	float sky = clamp((mat3(INV_VIEW_MATRIX)*NORMAL).y*.5+.5,0.,1.);
	float warm = .5+.5*sin(location.x*.34+location.z*.17+location.y*.22);
	ALBEDO = p * (.79+.15*sky+.064*warm);
	ROUGHNESS = .91;
	// Soft reflected daylight on plaster beneath the rows of balconies.
	EMISSION = p*(vec3(.126,.079,.061)*(1.-sky)+vec3(.036,.042,.06));
	if (glass>.5) {
		vec3 ray = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		float horizon = smoothstep(-.12,.24,ray.y);
		float band = smoothstep(.61,.97,cos(ray.x*14.+ray.z*9.));
		EMISSION += mix(vec3(.074,.048,.041),vec3(.09,.19,.27),horizon)*(.6+.4*band);
	}
}
