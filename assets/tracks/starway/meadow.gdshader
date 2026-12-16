shader_type spatial;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 p=world.xz;
	float fields=texture(noise_tex,p*.0037).r;
	float grain=texture(noise_tex,p*.089).r;
	float ice=smoothstep(92.,175.,-p.y+42.*fields);
	float city=smoothstep(175.,255.,-p.x+29.*fields);
	vec3 garden=mix(vec3(.042,.26,.071),vec3(.46,.72,.074),fields);
	vec3 snow=mix(vec3(.35,.56,.85),vec3(.96,.98,1.),fields);
	vec3 dusk=mix(vec3(.021,.04,.137),vec3(.21,.19,.39),fields);
	vec3 c=mix(mix(garden,snow,ice),dusk,city);
	float verge=smoothstep(9.,16.,length(p));
	c=mix(vec3(.36,.27,.18),c,verge);
	ALBEDO=c*(.88+.22*grain);
	ROUGHNESS=.84;
}
