shader_type spatial;
render_mode cull_disabled,unshaded;
void fragment() {
	float u = UV.x+.008*sin(UV.y*28.-TIME*5.);
	float fall = UV.y*16.-TIME*7.;
	float streak = sin(u*55.+sin(fall*.23))*.25+sin(u*107.+fall*.4)*.15+.49;
	float foam = smoothstep(.83,.99,UV.y+.06*sin(u*28.+TIME*3.));
	ALBEDO=mix(vec3(.025,.4,.49),vec3(.68,1.,.92),.61*streak+foam*.46);
}
