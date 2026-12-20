shader_type spatial;
uniform vec3 light_tone : source_color;
uniform vec3 edge_tone : source_color;
uniform vec3 paint : source_color;
uniform float spin;
uniform vec2 hubs[4];
uniform bool bike;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
float line(float d, float w, float aa) {
	return 1. - smoothstep(w - aa, w + aa, abs(d));
}
void fragment() {
	vec2 p = local.xz;
	float r = length(p);
	float a = atan(p.y, p.x + .00001);
	float aa = max(fwidth(r), .001);
	float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711,.00584))));
	float lip = smoothstep(2.025,2.035,r);
	float brush = .5 + .5*sin(320.*r) * (1.-smoothstep(.003,.013,aa));
	float lobe = pow(abs(sin(a+.86)), 7.);
	vec3 base = mix(vec3(.086,.097,.137), vec3(.036,.042,.068),smoothstep(.6,2.,r));
	base += vec3(.01*grain+.005*brush);
	base += light_tone*.08*pow(max(0.,-p.y/2.4),2.);
	base = mix(base, vec3(.03) + vec3(.27,.28,.31)*lobe, lip);
	float tick = abs(fract((a+spin)*30.557749)-.5);
	float scale = (1.-smoothstep(.025,.085,tick))*line(r-1.947,.035,aa);
	base = mix(base,vec3(.35),.42*scale+.36*line(r-2.0,.006,aa));
	float c = cos(spin), s = sin(spin);
	vec2 q = mat2(vec2(c,s),vec2(-s,c))*p;
	vec2 shadow = q * (bike ? vec2(2.8,1.15) : vec2(1.32,.97));
	float occlusion = 1. - .85 * exp(-dot(shadow,shadow));
	for (int i=0; i<4; i++) {
		vec2 d = (q - hubs[i]) * vec2(3.9,3.4);
		occlusion *= 1. - .92*exp(-dot(d,d));
	}
	vec3 glow = mix(edge_tone, paint, .55);
	float sweep = pow(max(0.,cos(a + spin - .8)),18.);
	EMISSION = glow * (line(r-1.874,.011,aa)*(.48 + sweep) + .105*exp(-21.*abs(r-1.874)));
	EMISSION += edge_tone*line(r-2.11,.012,aa);
	ALBEDO = (OUTPUT_IS_SRGB ? pow(base,vec3(.63)) : base)*occlusion;
	METALLIC = mix(.32,.72,lip);
	ROUGHNESS = mix(.32,.21,lip);
	SPECULAR = .48*occlusion;
}
