shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
varying float intensity;
void vertex() {
	float phase = fract(INSTANCE_CUSTOM.x + TIME*(.09+.08*INSTANCE_CUSTOM.y));
	vec3 pos = MODEL_MATRIX[3].xyz;
	pos.y += phase*12.;
	pos.x += .34*sin(phase*13.+pos.z);
	float size = .06+.28*INSTANCE_CUSTOM.z*INSTANCE_CUSTOM.z;
	POSITION = PROJECTION_MATRIX*(VIEW_MATRIX*vec4(pos,1.)+vec4(VERTEX.xy*size,0.,0.));
	intensity = smoothstep(.0,.1,phase)*(1.-smoothstep(.8,1.,phase));
}
void fragment() {
	float d = length(UV-.5);
	float rim = smoothstep(.29,.44,d)*(1.-smoothstep(.44,.5,d));
	float shine = 1.-smoothstep(.024,.12,length(UV-vec2(.32,.27)));
	ALBEDO = vec3(.44,.91,1.);
	ALPHA = intensity*(rim*.53+shine);
}
