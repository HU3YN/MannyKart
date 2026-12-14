shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void vertex(){
	VERTEX.y += 7.0 * sin(TIME * 0.38 + UV.x*15.0);
}
void fragment(){
	float t = UV.x + 0.025 * sin(UV.x*11.0+TIME*0.47) + UV.y*.026;
	float feather = smoothstep(0.,.095,UV.y)*pow(1.-UV.y,2.);
	float beams = .65+.18*sin(360.*t)+.17*sin(143.*t+TIME*.5);
	ALBEDO = mix(vec3(.016,1.0,.61),vec3(.52,.15,1.),smoothstep(.12,.73,UV.y));
	ALPHA = feather*beams;
}
