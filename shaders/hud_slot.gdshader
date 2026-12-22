shader_type canvas_item;
// Item slot, drawn in three passes from one shape so they line up exactly:
//   layer 0  back:  soft drop shadow + a rich jewel-blue well with a slow
//                   satin sheen and a fine diamond weave
//   layer 1  mask:  the well's shape only (parent of the icon with
//                   clip_children, so the reel is clipped to the rounded well)
//   layer 2  front: a thick cream bevelled rim, a chasing light while the
//                   roulette spins, a flash on pop-in and a glass gloss that
//                   sits over the icon.

uniform int layer = 0;
uniform float pulse = 0.0;      // 0..1 flash when an item lands
uniform float spin = 0.0;       // 0..1 while the roulette runs
uniform float empty = 1.0;      // 1 when there is no item
uniform vec3 accent : source_color = vec3(0.35, 0.9, 1.0);
uniform float shape = 0.8;      // half size of the slot inside the rect (UV*2-1 space)
uniform float radius = 0.26;
uniform float rim = 0.125;

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = rbox(p, vec2(shape), radius);
	float aa = fwidth(d) * 1.1;
	float inner = d + rim;              // < 0 inside the well
	vec4 o = vec4(0.0);
	if (layer == 0) {
		// drop shadow, offset down and a little right
		float ds = rbox(p - vec2(0.03, 0.07), vec2(shape), radius);
		float sh = (1.0 - smoothstep(-0.04, 0.16, ds)) * 0.42;
		// well: deep jewel blue, lighter in the upper middle
		float r = length((p - vec2(0.0, -0.25)) * vec2(1.0, 1.25));
		vec3 well = mix(vec3(.115,.22,.5), vec3(.023,.033,.13), smoothstep(.1,.98,r));
		// A pool of reflected colour behind the miniature.
		well += accent * (.19 * (1. - empty)) * exp(-2.8 * dot(p,p));
		// fine diamond weave, very faint
		vec2 w = p * 9.0;
		float weave = abs(fract(w.x + w.y) - 0.5) + abs(fract(w.x - w.y) - 0.5);
		well += vec3(.019,.025,.045) * smoothstep(0.55, 0.9, weave);
		// slow satin sheen sweeping across
		float sweep = fract(TIME * 0.18);
		float band = p.x + p.y * 0.6 - (sweep * 5.0 - 2.5);
		well += vec3(0.25, 0.3, 0.45) * exp(-band * band * 26.0) * 0.12;
		// spinning: the well lights up in the accent colour
		well = mix(well, well + accent * 0.25, spin);
		well *= mix(1.0, 0.78, empty);
		// inner shadow under the rim
		well *= 1. - .63 * smoothstep(-.18, 0., inner);
		float a_well = 1.0 - smoothstep(-aa, 0.0, d);
		o = mix(vec4(0.0, 0.0, 0.05, sh), vec4(well, 1.0), a_well);
	} else if (layer == 1) {
		o = vec4(1.0, 1.0, 1.0, 1.0 - smoothstep(-aa, 0.0, inner + 0.01));
	} else {
		// bevelled cream rim: lit from the top-left, warm toward the bottom
		float in_rim = smoothstep(-aa, aa, inner) * (1.0 - smoothstep(-aa, 0.0, d));
		float across = clamp(inner / rim, 0.0, 1.0);           // 0 at the well, 1 at the outer edge
		float bevel = sin(across * 3.14159);                   // rounded tube profile
		float light = dot(normalize(p + 0.0001), normalize(vec2(-0.6, -0.8)));
		vec3 rimc = mix(vec3(1.0, 0.84, 0.58), vec3(1.0, 0.99, 0.94), 0.5 + 0.5 * light);
		rimc *= .68 + .34 * bevel;
		float lip = smoothstep(.04,.19,across) * (1.-smoothstep(.24,.38,across));
		rimc = mix(rimc, mix(vec3(.64,.77,1.),accent,1.-empty),lip);
		rimc *= 1.-.38 * exp(-pow(abs(across-.34)*19.,2.));
		rimc += vec3(0.22) * pow(max(bevel,0.), 6.0) * max(light, 0.0);
		// chasing light while spinning
		float ang = atan(p.y, p.x);
		float chase = pow(0.5 + 0.5 * cos(ang - TIME * 9.0), 10.0) + pow(0.5 + 0.5 * cos(ang - TIME * 9.0 + 3.14159), 10.0);
		rimc = mix(rimc, accent * 1.2 + 0.2, chase * spin * 0.9);
		rimc = mix(rimc, vec3(1.0), pulse * 0.7);
		// dark keyline on both edges so the rim holds on bright sky and on the icon
		float key_out = smoothstep(-0.032 - aa, -0.032, d);
		float key_in = 1.0 - smoothstep(0.0, 0.022 + aa, inner);
		rimc = mix(rimc, vec3(0.05, 0.05, 0.16), max(key_out, key_in) * 0.92);
		// glass gloss over the well (top part), cut by a soft curve
		float in_well = 1.0 - smoothstep(-aa, 0.0, inner);
		float g = (1.0 - smoothstep(-0.03, 0.03, p.y + 0.18 - p.x * 0.22)) * smoothstep(-0.95, -0.5, p.y);
		vec3 gc = vec3(1.0);
		float ga = g * .068 * in_well;
		// flash on pop-in fills the well briefly
		gc = mix(gc, mix(vec3(1.0), accent, 0.35), pulse);
		ga = mix(ga, in_well * 0.85, pulse * pulse);
		float oa = in_rim + ga * (1.0 - in_rim);
		o = vec4((rimc * in_rim + gc * ga * (1.0 - in_rim)) / max(oa, 0.0001), oa);
	}
	COLOR = o;
}
