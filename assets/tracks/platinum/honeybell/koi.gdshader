shader_type spatial;
varying vec3 local;
varying vec2 style;
void vertex(){
	local=VERTEX;
	style=INSTANCE_CUSTOM.zw;
	float a=TIME*.28+INSTANCE_CUSTOM.x*6.283185;
	float beat=sin(TIME*5.2+VERTEX.x*1.61+INSTANCE_CUSTOM.w*6.);
	VERTEX.z+=beat*.39*(1.-smoothstep(-2.45,.29,VERTEX.x));
	vec2 tangent=normalize(vec2(7.8*cos(a),-3.7*sin(a)));
	mat2 turn=mat2(tangent,vec2(-tangent.y,tangent.x));
	VERTEX.xz=turn*VERTEX.xz;
	NORMAL.xz=turn*NORMAL.xz;
	VERTEX+=vec3(7.8*sin(a),.43*sin(2.*a),3.7*cos(a))/INSTANCE_CUSTOM.y;
}
void fragment(){
	vec3 col=COLOR.rgb;
	if (col.g>.99){
		float mark=sin(local.x*5.8+local.y*1.8+style.y*5.)+.56*sin(local.z*7.+local.x*4.);
		vec3 patch=mix(vec3(1.,.065,.012),vec3(1.,.41,.018),style.x);
		col=mix(vec3(1.,.91,.69),patch,smoothstep(-.54,-.28,mark));
	}
	ALBEDO=col;
	EMISSION=col*.39;
	ROUGHNESS=.33;
}
