shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;
varying vec2 pos;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	VERTEX.y+=.16*sin(pos.x*.54+TIME*1.6)+.12*sin(pos.y*.78-TIME);
}
void fragment(){
	vec2 p=pos*.43;
	float a=sin(p.x+sin(p.y*.73+TIME))+sin(p.y*1.34+sin(p.x+TIME*.71))+sin(p.x*.49+p.y*.61+TIME);
	float foam=1.-smoothstep(.04,.22,abs(a));
	float fade=1.-smoothstep(.72,1.,abs(UV.x));
	ALBEDO=mix(vec3(.01,.46,.62),vec3(.64,1.,.95),foam*.72+.11*sin(a));
	ALPHA=(.49+.26*foam)*fade;
}
