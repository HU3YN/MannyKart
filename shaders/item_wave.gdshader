// Flux draws broken chevrons in. Pulse sends a pair of crests out.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color;
uniform bool inward = false;
uniform float opacity = 1.;

void fragment() {
	float y = inward ? 1.-UV.y : UV.y;
	float u = UV.x * 24.;
	float aa = clamp(fwidth(y),.008,.13);
	float crest = 1.-smoothstep(.048,.065+aa,abs(y-.88));
	float echo = 1.-smoothstep(.015,.029+aa,abs(y-.28));
	float ray = abs(fract(u)-.5);
	float arrow = 1.-smoothstep(.048,.073+aa,abs(y-.67+ray*.95));
	arrow *= 1.-smoothstep(.32,.41,ray);
	float detail = inward ? arrow : echo;
	float shimmer = .5 + .5*cos(TAU*(u*.25-TIME*1.3));
	float glow = smoothstep(0.,.92,y)*(1.-smoothstep(.83,1.,y));
	ALBEDO = mix(tint,vec3(1.), .55*crest + .22*detail);
	ALPHA = opacity*clamp(.85*crest + .62*detail + glow*(.22+.34*shimmer),0.,.98);
}
