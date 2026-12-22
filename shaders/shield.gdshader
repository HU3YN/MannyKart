// Thin iridescent film. The rim shifts to amber as the charge runs down.
// The centre stays nearly clear so the player can still see the road.
shader_type spatial;
render_mode blend_mix, cull_back, unshaded, depth_draw_never, shadows_disabled;
uniform float remaining = 10.;

void fragment() {
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0., 1.);
	float edge = 1. - nv;
	float age = 10. - remaining;
	float a = atan(NORMAL.y, NORMAL.x + .0001);
	float warning = (1. - smoothstep(1.55,2.,remaining)) * (.93+.07*sin(age*11.));
	float top = smoothstep(-.75,.86,NORMAL.y);
	vec3 film = mix(vec3(.14,.35,1.),vec3(.15,.97,1.),top);
	film = mix(film,vec3(.75,.32,1.),.36+.33*sin(3.*a+age*1.7));
	film = mix(film,vec3(1.,.48,.03),warning);
	float fres = pow(edge, 1.85);
	float lip = smoothstep(.66,.86,edge);
	float inside = 1.-smoothstep(.006,.033,abs(edge-.53));
	float light = smoothstep(.52,.98,cos(a*3.+age*1.75));
	float ripple = (1.-smoothstep(.0,.065,abs(nv-age*2.3))) * (1.-smoothstep(.34,.48,age));
	float band = inside*(.14+.86*light)+ripple;
	vec2 p = NORMAL.xy;
	float spec = (1.-smoothstep(.012,.046,abs(length(p)-.82))) * smoothstep(.86,.99,dot(p,vec2(-.58,.815))/.82);
	spec += 1.-smoothstep(.03,.057,length(p-vec2(-.21,.74)));
	vec3 c = mix(film, vec3(1.), clamp(lip*.72 + spec + band*.4,0.,1.));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
	ALPHA = clamp(.027 + fres*.8 + lip*.63 + band*.52 + spec*.78,0.,.96) * smoothstep(0.,.13,remaining);
}
