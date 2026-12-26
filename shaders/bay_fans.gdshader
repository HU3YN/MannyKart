shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// Each group shares one mesh and one draw, including waving paws.
void vertex() {
	float seed = float(INSTANCE_ID)*2.39996;
	float beat = TIME*(4.6+.85*sin(seed)) + seed;
	VERTEX.y += .13*max(0.,sin(beat)) + .07*UV.y*cos(beat);
	VERTEX.z += .185*sin(beat*1.47)*UV.y + .044*VERTEX.y*cos(beat*.5);
	COLOR.rgb *= mix(vec3(1.),INSTANCE_CUSTOM.rgb,UV.x);
}

void fragment() {
	vec3 color = OUTPUT_IS_SRGB ? sqrt(max(COLOR.rgb,vec3(.0))) : COLOR.rgb;
	ALBEDO = color;
	float edge = 1.-clamp(dot(VIEW,NORMAL),0.,1.);
	EMISSION = color*.093 + vec3(1.,.64,.3)*.14*edge*edge;
	ROUGHNESS = .81;
}
