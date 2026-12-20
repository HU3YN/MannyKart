shader_type spatial;
render_mode cull_disabled, unshaded;

uniform float elapsed;

void vertex() {
	// Each fleck starts at a side launcher. Quadratic drag limits the throw
	// and lets the strips drift down outside the centre of the racing line.
	float a = INSTANCE_CUSTOM.x;
	float b = INSTANCE_CUSTOM.y;
	float c = INSTANCE_CUSTOM.z;
	float side = INSTANCE_CUSTOM.w;
	float t = max(0., elapsed - a*.24);
	float travel = 1. - exp(-1.95*t);
	vec3 p = vec3(side*(14.2-(3.+6.8*b)*travel),
			3.6+(7.+8.*c)*travel - 3.9*t,
			(13.*a-6.5)*travel);
	float angle = 6.28*b + (5.+a*7.)*t;
	p.xz += vec2(sin(angle*.72),cos(angle*.51))*t*.29;
	vec3 strip = VERTEX;
	strip.xy = mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*strip.xy;
	strip.z = strip.x*sin(angle*.83);
	strip.x *= cos(angle*.83);
	float life = smoothstep(.0,.082,t)*(1.-smoothstep(2.22,2.9,t));
	VERTEX = p + strip*life;
	COLOR.rgb *= 1.2 + .7*pow(abs(cos(angle*.83)),8.);
}
void fragment() {
	ALBEDO = COLOR.rgb;
}
