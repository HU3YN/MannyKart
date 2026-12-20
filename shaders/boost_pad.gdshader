// Insets are specified in metres on a 3.4 by 6 metre pad. +Y points downtrack.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 color_a : source_color = vec3(1.0, 0.40, 0.03);
uniform vec3 color_b : source_color = vec3(1.0, 0.93, 0.37);

void fragment() {
	vec2 p = (UV-.5)*vec2(3.4,6.);
	vec2 edge = abs(p)-vec2(1.39,2.69);
	float d = length(max(edge,0.)) + min(max(edge.x,edge.y),0.) - .30;
	float aa = clamp(fwidth(d),.006,.14);
	if (d > .0) { discard; }
	float u = abs(p.x);
	float y = p.y - TIME*3.6 + .71*u;
	float slope = clamp(fwidth(y),.012,.62);
	float chev = abs(fract(y/1.82)-.5)*1.82;
	float arrow = 1.-smoothstep(.31-slope,.31+slope,chev);
	float streak = 1.-smoothstep(.05,.09+slope,abs(chev-.5));
	float pulse = .5+.5*sin(3.14*UV.y-TIME*4.);
	vec3 plate = mix(vec3(.045,.022,.036), vec3(.33,.068,.006),
			smoothstep(-.058,.0,d));
	vec3 core = mix(vec3(.74,.026,.006), color_a*1.32, pulse*.52+u*.21);
	core = mix(core, color_b*1.84, arrow) + color_a*streak*.83;
	vec3 trim = mix(color_a*2.4,vec3(2.35,1.88,1.24),smoothstep(.015,.12,-d));
	plate = mix(plate,trim,1.-smoothstep(.043,.043+aa,abs(d+.13)));
	plate = mix(plate,core,1.-smoothstep(-.23-aa,-.23+aa,d));
	ALBEDO = plate;
}
