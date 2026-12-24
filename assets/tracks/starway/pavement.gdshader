shader_type spatial;
#include "res://shaders/pavement.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment(){
	float m=UV.y*8.;
	float lane=abs(UV.x);
	float aa=clamp(fwidth(UV.x)*.66,.001,.06);
	float near=1.-smoothstep(10.,76.,length(VERTEX));
	float snow=smoothstep(114.,201.,-world.z);
	float city=smoothstep(156.,250.,-world.x);
	float grain=texture(noise_tex,world.xz*.77).r;
	float patch=texture(noise_tex,world.xz*.061).r;
	float glaze=texture(noise_tex,vec2(UV.x*1.7,m*.015)).r;
	vec3 surface=mix(vec3(.145,.091,.075),vec3(.055,.162,.25),snow);
	surface=mix(surface,vec3(.028,.018,.069),city);
	float shoulder=smoothstep(.67,.99,lane+.06*(patch-.5));
	surface*=.71+.39*patch+.29*grain;
	surface+=shoulder*vec3(.31,.46,.58)*snow;
	float stripe=1.-smoothstep(.012-aa,.012+aa,abs(lane-.929));
	float trim=1.-smoothstep(.005-aa,.005+aa,abs(lane-.894));
	float dash=1.-smoothstep(.008-aa,.008+aa,abs(lane-.363));
	dash*=1.-smoothstep(.13,.16,abs(fract(m/9.)-.5));
	float chev=abs(fract((m-lane*7.)/6.)-.5);
	float run=(1.-smoothstep(.04,.064,chev))*smoothstep(.78,.8,lane)*(1.-smoothstep(.86,.875,lane));
	vec3 paint=mix(vec3(1.,.63,.15),vec3(.13,.88,1.),snow);
	paint=mix(paint,mix(vec3(.03,1.,.85),vec3(1.,.08,.53),.5+.5*sin(m*.05+UV.x)),city);
	ALBEDO=mix(surface,vec3(.96,.94,.87),clamp(stripe+dash*near*.43,0.,1.));
	ALBEDO+=paint*(trim+run*near*.77);
	EMISSION=paint*(.41*snow+city)*(stripe+trim+run*.82*near+shoulder*.064*glaze);
	ROUGHNESS=mix(.78,.15+.31*glaze,max(city,snow));
	SPECULAR=.44;
	pavement_detail(world.xz, mat3(VIEW_MATRIX), near * (1. - .72 * max(city,snow)), NORMAL, ROUGHNESS, AO);
}
