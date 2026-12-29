shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// Each group shares one mesh and one draw, including waving paws.
void vertex() {
	// A cheer rolls down the rail as the race camera approaches. Keep
	// hands, face and torso on the same beat even during shadow passes.
	vec3 at = MODEL_MATRIX[3].xyz;
	float seed = float(INSTANCE_ID)*2.39996 + dot(at.xz,vec2(.31,.14));
	float cheer = 1.-smoothstep(12.,61.,distance(at,MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	float beat = TIME*(4.6+.85*sin(seed)) + seed;
	float jump = max(0.,sin(beat));
	float arc = (.06+.22*cheer)*jump*jump;
	VERTEX.y += arc + (.045+.086*cheer)*UV.y*cos(beat);
	VERTEX.x += (.044+.075*cheer)*VERTEX.y*sin(beat*.51);
	VERTEX.z += (.09+.14*cheer)*sin(beat*1.47)*UV.y + .044*VERTEX.y*cos(beat*.5);
	COLOR.rgb *= mix(vec3(1.),INSTANCE_CUSTOM.rgb,UV.x);
}

void fragment() {
	vec3 color = OUTPUT_IS_SRGB ? sqrt(max(COLOR.rgb,vec3(.0))) : COLOR.rgb;
	ALBEDO = color;
	float edge = 1.-clamp(dot(VIEW,NORMAL),0.,1.);
	EMISSION = color*.093 + vec3(1.,.64,.3)*.14*edge*edge;
	ROUGHNESS = .81;
}
