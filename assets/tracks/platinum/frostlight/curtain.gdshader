// Animate the aurora above the mountains without regenerating sky reflections.
shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;
varying vec3 direction;
void vertex(){
	direction = VERTEX;
	VERTEX += CAMERA_POSITION_WORLD;
}
float curtain(vec2 v,float y,float t){
	float bottom = .21 + .083*sin(v.x*4.7 + t) + .048*sin(v.y*8.1 - t*.48) + .017*sin(13.*v.x+9.*v.y+t);
	float h = y-bottom;
	float rays = .77+.12*sin(v.x*88.+v.y*64.+2.*t)+.07*sin(v.x*204.-v.y*147.-t*2.)+.04*sin(v.x*412.+t);
	float env = smoothstep(-.025,.034,h)*exp(-max(0.,h)*8.2);
	return (.55+.43*sin(v.y*7.+v.x*2.-t*.6))*rays*env;
}
void fragment(){
	vec3 d = direction/max(length(direction),.001);
	vec2 v = d.xz/max(length(d.xz),.0001);
	float t = TIME*.17;
	float a = curtain(v,d.y,t);
	float b = curtain(vec2(-v.y,v.x),d.y-.09,t+.9);
	vec3 light = mix(vec3(.01,.93,.67),vec3(.14,.36,.97),smoothstep(.19,.42,d.y));
	ALBEDO = (light*a + vec3(.42,.19,.84)*b*.79)*smoothstep(.055,.2,d.y);
	ALPHA = .66;
}
