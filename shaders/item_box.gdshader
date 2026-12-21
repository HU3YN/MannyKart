// Enamel prize die. The badge, rolled edges and moving reflection share one draw.
shader_type spatial;
render_mode unshaded, cull_back;

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	return length(p - a - v * clamp(dot(p - a, v) / dot(v,v), 0., 1.));
}

float question(vec2 p) {
	p.x -= .12 * p.y;
	vec2 q = p - vec2(0., .235);
	float hook = max(abs(length(q) - .215), min(-q.y, -q.x));
	hook = min(hook, length(q + vec2(.215, 0.)));
	hook = min(hook, segment(p, vec2(.163, .095), vec2(-.018, -.062)));
	hook = min(hook, segment(p, vec2(-.018, -.062), vec2(-.018, -.133)));
	return min(hook - .117, length(p - vec2(-.018, -.424)) - .133);
}

float glint(vec2 p) {
	vec2 d = abs(p);
	return d.x + d.y * .73 + 26. * d.x * d.y;
}

void fragment() {
	vec2 p = UV;
	float aa = clamp(.52 * length(fwidth(p)), .002, .12);
	float edge = length(max(abs(p)-.46, vec2(0.))) - .225;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.)).y;
	float nv = clamp(dot(NORMAL, VIEW), 0., 1.);
	// Indigo to lagoon gradient behind a sunburst.
	vec3 col = mix(vec3(.28,.13,.68), vec3(.02,.84,.94), smoothstep(-.72,.63,p.y-.24*p.x));
	float rays = cos(12.*atan(p.y, p.x + .0001) - TIME*.9);
	col += (.035 + rays*.045) * smoothstep(.24,.52,length(p)) * (1.-smoothstep(.035,.09,aa));
	float sparkle = min(glint(p-vec2(.44,-.15)),glint(p+vec2(.43,.31)));
	col = mix(col,vec3(1.,1.,.84),1.-smoothstep(.075-aa,.075+aa,sparkle));
	float d = question(p);
	float shadow = question(p+vec2(-.012,.064));
	col = mix(col, vec3(.055,.045,.23), 1.-smoothstep(.041-aa,.041+aa,min(d,shadow)));
	col = mix(col, vec3(.98,.39,.05),1.-smoothstep(-aa,aa,shadow));
	vec3 foil = mix(vec3(1.,.73,.06),vec3(1.,1.,.91),smoothstep(-.34,.36,p.y));
	foil += .20 * smoothstep(-.038,0.,d);
	col = mix(col,foil,1.-smoothstep(-aa,aa,d));
	// Recessed pinstripe, then a thick pearlescent bumper around the corners.
	col = mix(col,vec3(.66,1.,1.),1.-smoothstep(.009-aa,.009+aa,abs(edge+.045)));
	vec3 shell = mix(vec3(.14,.16,.63), vec3(.21,.94,1.), .5+.5*up);
	shell += vec3(.65,.48,.52) * smoothstep(.64,.96,abs(up));
	shell += .55 * pow(1.-nv,2.);
	shell += .35 * (1.-smoothstep(0.,.052,abs(edge-.064)));
	col = mix(col,shell,smoothstep(-aa,aa,edge));
	float streak = abs(p.x - .44*p.y - fract(TIME*.39)*4.5 + 2.25);
	col += .24 * (1.-smoothstep(.015,.22,streak));
	col += .13 * smoothstep(.28,.37,p.y+.12*p.x-.28*p.x*p.x);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}
