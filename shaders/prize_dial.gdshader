shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float ready_fraction = 1.;

void fragment() {
	vec2 p = UV * 2. - 1.;
	float r = length(p);
	float aa = max(fwidth(r), .012);
	float ring = 1. - smoothstep(.025-aa,.025+aa,abs(r-.78));
	float theta = atan(p.x, -p.y+.0001);
	float lit = step(fract(theta/TAU), ready_fraction);
	float arc = smoothstep(-.55,-.25,cos(theta*3.-TIME*2.5));
	float ready = step(1.,ready_fraction);
	float shine = ring * mix(.14+.72*lit, .42+.58*arc, ready);
	vec3 ink = mix(vec3(1.,.57,.08),vec3(.22,.98,1.),ready);
	ALBEDO = mix(vec3(.015,.025,.07),ink,shine);
	ALPHA = max(.37*(1.-smoothstep(.2,.94,r)), .84*ring);
}
