shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D twill : filter_linear_mipmap, repeat_enable;
uniform vec3 livery : source_color;
varying float fold;
void vertex() {
	float u = UV.x;
	float phase = u*8.0 - TIME*4.8 + COLOR.r*6.28 + UV.y*.65;
	fold = sin(phase);
	VERTEX.z += u * (.36 * fold + .11*sin(phase*1.74));
	VERTEX.y += u * (.092 * cos(phase) - .21*u);
	NORMAL = normalize(vec3(-cos(phase)*.81*u*sign(VERTEX.x),.0,1.));
}
void fragment() {
	vec2 grid = UV * vec2(8.,4.);
	float check = mod(floor(grid.x)+floor(grid.y),2.);
	vec3 base = mix(vec3(.01,.025,.06), vec3(.94,.98,1.), check);
	if (UV.x < .25) {
		base = UV.x < .20 ? livery : vec3(1.,.61,.01);
	}
	vec2 fiber = texture(twill,UV*vec2(6.,2.)).rg;
	ALBEDO = base * (.87+.09*fold+.09*fiber.r);
	EMISSION = base*.22;
	ROUGHNESS = .62+.2*fiber.g;
}
