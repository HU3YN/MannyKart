shader_type spatial;
render_mode cull_disabled, unshaded;
void vertex() {
	float t = TIME*2.2 + MODEL_MATRIX[3].x*.25;
	float u = abs(UV.x);
	VERTEX.y += .27*sin(t) + u*u*1.65*sin(t-2.4*u-UV.y*.73);
	VERTEX.x += max(UV.y-1.1,0.)*.76*sin(t-UV.y*2.3);
}
void fragment() {
	float u = abs(UV.x);
	float belly = (1.-smoothstep(.08,.62,u))*smoothstep(.04,.36,UV.y);
	float edge = 1.-smoothstep(.012,.105,min(UV.y,1.-UV.y)*(1.2-u));
	float spots = 1.-smoothstep(.08,.16,length(fract(vec2(u*9.,UV.y*3.+u*3.))-.5));
	vec3 tint = mix(vec3(.014,.05,.18),vec3(.18,.58,.68),belly);
	tint += vec3(.24,.94,1.4)*(spots*smoothstep(.17,.45,u)+edge*.81);
	ALBEDO = UV.y>1. ? vec3(.12,.65,.82) : tint;
}
