shader_type canvas_item;
// The living ground behind the menu panels, over the 3D set. One full-screen draw:
//  side  - a night-sky band from the left with a slanted edge, twinkling stars,
//          slow light streaks and an accent-coloured rim; a soft pool of the accent
//          colour on the floor where the kart stands (the racer's colour on racer select)
//  full  - the whole screen dimmed to a deep night gradient, stars, an accent glow rising
//          from the bottom (class, track, standings)
//  title - a pool of night under the wordmark and a light top vignette
//  dip   - black, for camera cuts
// Animated by TIME only: no CPU redraws.

uniform vec2 res = vec2(1920.0, 1080.0);
uniform float side = 0.0;
uniform float full = 0.0;
uniform float title = 0.0;
uniform float dip = 0.0;
uniform vec4 accent : source_color = vec4(1.0, 0.76, 0.24, 1.0);
uniform vec4 night_a : source_color = vec4(0.035, 0.224, 0.255, 1.0);
uniform vec4 night_b : source_color = vec4(0.015, 0.059, 0.093, 1.0);
uniform float edge_x = 0.6;     // where the side band ends (0..1 of width)
uniform float floor_glow = 0.0; // the accent pool under the kart (side views)

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float stars(vec2 px, float cell, float density) {
	vec2 g = px / cell;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float h = hash(id);
	vec2 off = (vec2(hash(id + 3.1), hash(id + 7.7)) - 0.5) * 0.6;
	float r = length(f - off) * cell;
	float tw = 0.45 + 0.55 * sin(TIME * (0.8 + h * 2.2) + h * 40.0);
	float big = step(0.93, h);
	float sz = mix(1.2, 2.4, big);
	return step(1.0 - density, h) * (1.0 - smoothstep(0.0, sz, r)) * tw * mix(0.7, 1.0, big);
}

vec4 over(vec4 dst, vec4 src) {
	float a = src.a + dst.a * (1.0 - src.a);
	vec3 c = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / max(a, 1e-4);
	return vec4(c, a);
}

void fragment() {
	vec2 uv = UV;
	vec2 px = uv * res;
	vec4 o = vec4(0.0);
	vec3 night = mix(night_a.rgb, night_b.rgb, smoothstep(0.0, 1.0, uv.y));
	// Subtle embossed rays echo the sun on the brass finish arch.
	vec2 offset = (uv-vec2(.095,.24))*vec2(1.7778,1.);
	float radial = length(offset);
	float arc = atan(offset.y,offset.x+.00001)*21.;
	float beams = smoothstep(.37,.41,cos(arc))*smoothstep(.12,.22,radial);
	night += vec3(.48,.68,.55)*beams*.037*(1.-smoothstep(.33,.74,radial));
	if (side > 0.001) {
		// slanted edge: the band leans forward like a speed line
		float e = uv.x + (uv.y - 0.5) * 0.16 * (res.y / res.x) * 1.78;
		float m = 1.0 - smoothstep(edge_x - 0.2, edge_x, e);
		vec3 c = night;
		c += stars(px, 46.0, 0.10) * vec3(1.,.83,.51) * .23;
		// slow light streaks drifting right, faint
		float sy = px.y / 7.0;
		float lane = floor(sy);
		float hl = hash(vec2(lane, 2.0));
		float sx = fract(px.x / res.x * (0.6 + hl) - TIME * (0.025 + hl * 0.04) + hl * 7.0);
		float streak = step(0.86, hl) * smoothstep(0.0, 0.25, sx) * (1.0 - smoothstep(0.25, 0.5, sx)) * (1.0 - abs(fract(sy) - 0.5) * 2.0);
		c += streak * mix(accent.rgb, vec3(1.0), 0.4) * 0.09;
		// accent wash low in the band
		c = mix(c, accent.rgb * 0.5, smoothstep(0.55, 1.0, uv.y) * 0.18);
		o = vec4(c, m * 0.96 * side);
		// the rim: a bright accent line riding the slanted edge, with a soft glow
		float rd = (e - (edge_x - 0.2 + 0.2 * 0.62)) * res.x;
		float rim = exp(-rd * rd / (2.0 * 1.6 * 1.6)) * 0.62 + exp(-rd * rd / (2.0 * 30.0 * 30.0)) * 0.16;
		// a travelling pulse of light down the edge, fading out at the top and bottom
		rim *= (0.45 + 0.55 * pow(0.5 + 0.5 * sin(uv.y * 5.0 - TIME * 1.3), 2.0)) * smoothstep(0.0, 0.25, uv.y) * (1.0 - smoothstep(0.75, 1.0, uv.y));
		o = over(o, vec4(mix(accent.rgb, vec3(1.0), 0.25), clamp(rim, 0.0, 1.0) * side));
		// floor pool of accent light where the kart stands
		if (floor_glow > 0.001) {
			vec2 fp = (uv - vec2(0.745, 0.71)) * vec2(1.0, 3.2);
			float pool = exp(-dot(fp, fp) / (2.0 * 0.11 * 0.11));
			o = over(o, vec4(accent.rgb, pool * 0.28 * floor_glow * side));
		}
		// a little ink at the very bottom for the key hints
		o = over(o, vec4(night_b.rgb, smoothstep(0.84, 1.0, uv.y) * 0.5 * side));
	}
	if (full > 0.001) {
		vec3 c = night;
		c += stars(px, 52.0, 0.14) * 0.75;
		float g = exp(-pow((uv.y - 1.08) * 2.6, 2.0)) * (0.6 + 0.4 * sin(uv.x * 5.0 + TIME * 0.5));
		c = mix(c, accent.rgb * 0.62, clamp(g * 0.42, 0.0, 1.0));
		o = over(o, vec4(c, mix(0.7, 0.9, uv.y) * full));
	}
	if (title > 0.001) {
		float left = 1.0 - smoothstep(.28, .62, uv.x);
		float a = smoothstep(.46, .85, uv.y) * (.08 + left * .78);
		a += (1.0 - a) * smoothstep(.87, 1.0, uv.y) * .46;
		o = over(o, vec4(vec3(.027, .104, .122), a * title));
	}
	if (dip > 0.001) {
		o = over(o, vec4(0.02, 0.02, 0.06, dip));
	}
	COLOR = o;
}
