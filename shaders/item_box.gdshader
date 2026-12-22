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
	// Outside the arc sector, measure to its rounded tips.
	vec2 end = vec2(.163, -.140);
	float hook = abs(length(q) - .215);
	if (q.y < 0. && dot(q, vec2(.140,.163)) < 0.) {
		hook = min(length(q + vec2(.215, 0.)), length(q - end));
	}
	hook = min(hook, segment(p, vec2(.163,.095), vec2(.016,-.021)));
	hook = min(hook, segment(p, vec2(.016,-.021), vec2(-.018,-.088)));
	hook = min(hook, segment(p, vec2(-.018,-.088), vec2(-.018,-.133)));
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
	// A dark enamel seat under the relief keeps the silhouette legible at speed.
	float seat = min(question(p),question(p+vec2(-.008,.032)));
	col = mix(col, vec3(.055,.045,.23), 1.-smoothstep(.026-aa,.026+aa,seat));
	// Recessed pinstripe, then a thick pearlescent bumper around the corners.
	col = mix(col,vec3(.66,1.,1.),1.-smoothstep(.009-aa,.009+aa,abs(edge+.045)));
	vec3 shell = mix(vec3(.14,.16,.63), vec3(.21,.94,1.), .5+.5*up);
	shell += vec3(.65,.48,.52) * smoothstep(.64,.96,abs(up));
	shell += .55 * pow(1.-nv,2.);
	shell += .35 * (1.-smoothstep(0.,.052,abs(edge-.064)));
	col = mix(col,shell,smoothstep(-aa,aa,edge));
	if (COLOR.r < .5) {
		// The raised gold moves through broad softbox reflections as it turns.
		float light = dot(NORMAL, normalize(vec3(-.44,.66,.61)));
		vec3 gold = mix(vec3(.94,.32,.016),vec3(1.,.87,.13),smoothstep(-.76,.43,light));
		float gleam = smoothstep(.72,.99,light) + .55*pow(1.-nv,3.);
		float strip = 1.-smoothstep(.015,.17,abs(reflect(-VIEW,NORMAL).y-.24));
		col = mix(gold,vec3(1.,1.,.91),clamp(gleam+.36*strip,0.,1.));
	}
	float streak = abs(p.x - .44*p.y - fract(TIME*.39)*4.5 + 2.25);
	col += .24 * (1.-smoothstep(.015,.22,streak));
	col += .13 * smoothstep(.28,.37,p.y+.12*p.x-.28*p.x*p.x);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}
