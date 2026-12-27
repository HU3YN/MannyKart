// Stylised asphalt with painted lines. UV.x = lateral (-1..1), UV.y = metres / 8.
// Round 8: a believable surface up close that calms down with distance.
//  - near the camera (first ~15 m): individual aggregate stones in dark binder, pale and
//    dark flecks, hairline cracks, paint that sits on the stones and chips off in the pits;
//  - mid range: tar-sealed seams and joints, resurfaced patches, rubbered racing line,
//    tyre marks, dusty / frosty edges;
//  - far: one smooth calm ribbon (all high-frequency detail is faded by distance AND by the
//    pixel footprint, so it never shimmers).
// COLOR carries corner data from the builder (r = sharpness, g = inside side) for skid marks.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/caustics.gdshaderinc"
#include "res://shaders/pavement.gdshaderinc"
#include "res://assets/tracks/reflections/asphalt.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 base_color : source_color = vec3(0.30, 0.31, 0.36);
uniform vec3 line_color : source_color = vec3(0.97, 0.96, 0.92);
uniform vec3 edge_tint : source_color = vec3(.3,.52,.65);
uniform bool polished = false;
uniform float glow = 0.0;
uniform bool riviera = false;
uniform bool vale = false;
uniform bool palace = false;
uniform vec3 glow_a : source_color = vec3(0.2, 1.0, 0.9);
uniform vec3 glow_b : source_color = vec3(1.0, 0.3, 0.8);
uniform float frost = 0.0;   // frost and grit at the edges (snow track)
uniform float dust = 0.0;    // sandy drift at the edges (desert track)
uniform vec3 dust_color : source_color = vec3(0.9, 0.62, 0.38);
uniform float edge_dust = 0.25;   // a little dust where road meets verge on every track
uniform float grain_amount = 1.0;
uniform float bleach = 0.0;       // sun-bleached, dried-out binder (desert)
uniform float crack_amount = 1.0; // how many sealed cracks
uniform vec3 stone_warm : source_color = vec3(0.62, 0.58, 0.54);
uniform vec3 stone_cool : source_color = vec3(0.42, 0.43, 0.47);
uniform float lamp_pools = 0.0;   // night: warm light pools under the lamp arms
uniform vec3 lamp_color : source_color = vec3(1.0, 0.72, 0.42);
uniform float lamp_spacing = 40.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash22(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// aggregate stones: rounded pebbles of varied size set in the binder.
// x = stone coverage (1 on a stone top, 0 in the binder), y = stone id (random tone)
vec2 stones(vec2 p) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float cov = 0.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(ip + g);
			vec2 r = g + o * 0.7 + 0.15 - fp;
			// slightly elongated, randomly turned stones
			float h = hash2(ip + g + 7.31);
			float an = h * 6.2831;
			vec2 rr = vec2(dot(r, vec2(cos(an), sin(an))), dot(r, vec2(-sin(an), cos(an))));
			rr.x *= 0.8 + 0.4 * h;
			float rad = 0.3 + 0.2 * fract(h * 13.7);
			float s = 1.0 - smoothstep(rad * 0.6, rad, length(rr));
			if (s > cov) {
				cov = s;
				id = h;
			}
		}
	}
	return vec2(cov, id);
}

// anti-aliased band between a and b on x
float band(float x, float a, float b, float aa) {
	return smoothstep(a - aa, a + aa, x) * (1.0 - smoothstep(b - aa, b + aa, x));
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	// size of one pixel on the road (metres): detail finer than ~2 pixels is faded out
	float fpx = max(length(dFdx(p)), length(dFdy(p)));
	float close = (1.0 - smoothstep(4.0, 22.0, dist)) * (1.0 - smoothstep(0.005, 0.022, fpx));   // individual stones
	float near = (1.0 - smoothstep(14.0, 55.0, dist)) * (1.0 - smoothstep(0.02, 0.07, fpx));    // flecks, grain
	float mid = 1.0 - smoothstep(45.0, 150.0, dist);     // paint wear, patches, marks
	float lat = abs(UV.x);
	float sx = UV.x;
	float y = UV.y * 8.0;   // metres along the track
	float aa = fwidth(lat) * 0.9;

	float n1 = nz(p * 0.045);
	float n2 = nz(p * 0.33);
	float g1 = nz(p * 2.9 + vec2(0.13, 0.71));
	float g2 = nz(p * 9.3 + vec2(0.57, 0.29));

	// ---- asphalt body: broad soft tonal drift, lighter crown, darker shoulders
	vec3 bc = mix(base_color, base_color * vec3(1.16, 1.12, 1.06) + vec3(0.03), bleach);
	vec3 c = bc * (0.93 + 0.12 * n1) * (0.97 + 0.07 * (n2 - 0.5) * mid);
	c *= 1.04 - 0.09 * smoothstep(0.25, 0.95, lat);
	// rubbered racing line: a soft darker band that wanders across the road
	float rl = 0.42 * sin(y * 0.013 + 1.7) + 0.18 * sin(y * 0.041);
	float rline = exp(-pow((sx - rl) / 0.22, 2.0));
	c *= 1.0 - (0.08 - 0.03 * bleach) * rline * mid;
	// wheel tracks either side of the racing line: faint, streaky polished rubber
	float wt = exp(-pow((abs(sx - rl) - 0.24) / 0.05, 2.0));
	float wstreak = smoothstep(0.35, 0.65, nz(vec2(y * 0.035, sx * 3.0 + 0.4)));
	c *= 1.0 - 0.06 * wt * wstreak * mid;

	// ---- resurfaced patches: soft-edged rectangles, newer (darker, finer) asphalt
	vec2 pc = vec2(floor(y / 23.0), floor((sx + 1.0) * 1.5));
	float ph = fract(sin(dot(pc, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 pf = vec2(fract(y / 23.0), fract((sx + 1.0) * 1.5));
	float pedge = (n2 - 0.5) * 0.04;
	float prect = smoothstep(0.0, 0.02, pf.x + pedge) * smoothstep(0.62, 0.6, pf.x - pedge) * smoothstep(0.05, 0.08, pf.y + pedge) * smoothstep(0.95, 0.92, pf.y - pedge);
	float patch = prect * step(0.78, ph) * mid;
	c = mix(c, bc * vec3(0.84, 0.84, 0.88), patch * 0.85);
	// a thin tar seal line around each patch
	float pring = prect * (1.0 - smoothstep(0.0, 0.035, min(min(pf.x + pedge, 0.62 - pf.x + pedge), min(pf.y - 0.05, 0.95 - pf.y) * 2.4)));
	float seal = pring * step(0.78, ph) * mid;

	// ---- cracks: long tar-sealed seams (mid range) and fine hairline cracks (near)
	float cn = nz(p * 0.11 + vec2(0.31, 0.77));
	float seam = 1.0 - smoothstep(0.0, 0.007 + fwidth(cn) * 1.2, abs(cn - 0.5));
	seam *= smoothstep(0.71 - 0.04 * crack_amount, 0.75 - 0.04 * crack_amount, nz(p * 0.021 + vec2(0.8, 0.1))) * (1.0 - smoothstep(0.82, 0.92, lat));
	// transverse joints every so often, sealed with tar (slightly wavy)
	float jy = fract(y / 37.0 + (nz(vec2(sx * 0.6, y * 0.01)) - 0.5) * 0.004);
	float joint = (1.0 - smoothstep(0.0, 0.0012 + fwidth(y / 37.0) * 1.2, abs(jy - 0.5))) * step(0.45, hash2(vec2(floor(y / 37.0), 3.1)));
	seal = max(seal, max(seam, joint) * mid);
	c = mix(c, bc * vec3(0.6, 0.6, 0.64), seal * 0.45);
	float hn = nz(p * 0.37 + vec2(0.11, 0.53));
	float hair = 1.0 - smoothstep(0.0, 0.004 + fwidth(hn) * 1.0, abs(hn - 0.5));
	hair *= smoothstep(0.74 - 0.04 * crack_amount, 0.78 - 0.04 * crack_amount, nz(p * 0.05 + vec2(0.2, 0.9))) * near;
	// broken into short runs instead of long contour-like loops
	hair *= smoothstep(0.4, 0.6, nz(p * 0.9 + vec2(0.6, 0.15)));
	c *= 1.0 - hair * 0.28;

	// ---- skid marks through corners (COLOR.r = corner sharpness, COLOR.g = inside side)
	float corner = COLOR.r;
	float inside = COLOR.g > 0.5 ? -1.0 : 1.0;
	float sc = inside * (0.38 + 0.22 * sin(y * 0.031 + 2.0));
	float sd = abs(sx - sc);
	float streak = smoothstep(0.035, 0.012, abs(sd - 0.075));
	float sbreak = smoothstep(0.42, 0.6, nz(vec2(y * 0.02, 0.37)));
	c *= 1.0 - streak * sbreak * corner * 0.32 * mid;

	// ---- aggregate: stones in binder (close), flecks and grain (near)
	float pit = 0.0;      // 1 in the binder gaps between stones
	float stone_h = 0.0;  // height of the stone tops
	if (close > 0.002) {
		vec2 st = stones(p * 24.0);           // ~4 cm stones
		vec2 st2 = stones(p * 57.0 + 3.7);    // fine chippings between them
		float top = max(st.x, st2.x * 0.7);
		pit = (1.0 - top) * close;
		vec3 sc2 = mix(stone_cool, stone_warm, st.y);
		sc2 = mix(sc2, c * 1.12, 0.5 - 0.1 * bleach);     // most stones keep a bitumen coat
		float bare = smoothstep(0.7, 0.95, st.y) * (0.5 + 0.5 * wt);
		// stone tops lighter, binder darker; the average stays at the far-away tone
		vec3 stone_c = mix(c * 1.1, sc2, 0.3 + 0.7 * bare);
		vec3 binder = c * 0.8;
		vec3 cl = mix(binder, stone_c, top);
		c = mix(c, cl, close * grain_amount);
		stone_h = (st.x * 0.8 + st2.x * 0.3) * close;
	}
	float gk = near * grain_amount;
	float grain = (g1 - 0.5) * 0.08 + (g2 - 0.5) * 0.12;
	c *= 1.0 + grain * gk;
	// pale flecks (light stone chips) and dark specks (bitumen, oil)
	float fa = nz(p * 6.3 + vec2(0.41, 0.17));
	float fb = nz(p * 4.9 + vec2(0.83, 0.61));
	float fl_l = smoothstep(0.73, 0.76, fa) * gk;
	float fl_d = smoothstep(0.30, 0.265, fb) * gk;
	c = mix(c, mix(stone_warm, vec3(0.86, 0.85, 0.82), 0.4 + 0.4 * bleach), fl_l * 0.55);
	c *= 1.0 - fl_d * 0.32;

	// ---- painted lines: uneven edges, worn, chipped; paint sits on the stones and is
	// missing in the pits between them
	float wob = (nz(vec2(y * 0.6, sx * 0.5 + 0.13)) - 0.5) * 0.005 + (g1 - 0.5) * 0.003 * near;
	float latp = lat + wob;
	float edge = band(latp, 0.905, 0.96, aa);
	float dash = step(0.5, fract(y / 6.0 + (g1 - 0.5) * 0.004 * near)) * band(latp, 0.83, 0.852, aa);
	float brk = smoothstep(0.6, 0.72, nz(vec2(y * 0.09, sx * 0.4 + 0.37)));
	float chip = smoothstep(0.62, 0.7, g2 * 0.6 + g1 * 0.4) * (0.4 + 0.6 * near);
	// wheels crossing the dashes wear them more
	float wear = clamp(brk * 0.6 + chip * 0.75 + wt * 0.25, 0.0, 1.0) * (0.25 + 0.75 * mid);
	float cover = 1.0 - pit * 0.45;
	float paint = edge * (1.0 - wear * 0.75) * cover;
	float dpaint = dash * (1.0 - wear * 0.8) * 0.88 * cover;
	vec3 lc = line_color * (0.93 + 0.08 * g1 * near) * (1.0 - 0.06 * bleach);
	// dirt greys the paint a little where it is worn
	lc = mix(lc, c * 1.6, clamp(wear * 0.25 + fl_d * 0.3, 0.0, 0.5));
	vec3 col = mix(c, lc, paint);
	col = mix(col, lc * 0.94, dpaint);
	// A painted inner pinstripe breaks into angled notches on the approach to a turn.
	float bars = fract((y + 5.0 * lat) / 3.0);
	float notch = smoothstep(0.06, 0.16, bars) * (1.0 - smoothstep(.62, .74, bars));
	float stripe = band(latp, .869, .904, aa);
	float apex = smoothstep(.24,.70,corner) * step(0.0,inside*sx);
	float marks = band(latp, .72, .808, aa) * notch * apex * mid;
	col = mix(col,edge_tint * 1.18, stripe * cover * .93);
	col = mix(col,mix(edge_tint, lc, .46), marks * cover * .9);

	// gutter darkening right at the edge
	col *= 1.0 - smoothstep(0.97, 1.0, lat) * 0.3;

	// ---- dust / frost creeping in from the edges, settling in the pits first
	float dn = (n2 - 0.5) * 0.3 + (g1 - 0.5) * 0.1 * mid + pit * 0.05;
	float drift = smoothstep(0.8, 1.0, lat + dn);
	float edge_film = smoothstep(0.7, 1.0, lat + dn) * edge_dust;
	vec3 dcol = dust > 0.0 ? dust_color : mix(bc * 2.2, vec3(0.62, 0.58, 0.5), 0.5);
	// desert sand drifts in deeper, but thins over the painted lines so they still read
	float dsand = smoothstep(0.84, 1.0, lat + dn) * dust * (0.45 - 0.2 * max(paint, dpaint));
	col = mix(col, dcol, clamp(edge_film * 0.3 + dsand + pit * edge_film * 0.3, 0.0, 0.75));
	vec3 icy = vec3(0.84, 0.9, 0.98);
	float fdrift = drift * frost;
	col = mix(col, icy, fdrift * (0.5 - pit * 0.2));
	// grit thrown on the frost: dark specks
	col *= 1.0 - fdrift * smoothstep(0.28, 0.22, fb) * 0.5 * near;

	// ---- bump from screen-space derivatives (no extra texture taps)
	float hgt = (g2 * 0.6 + g1 * 0.4) * near * 0.6 + stone_h * 0.9 - hair * 0.4 - seal * 0.15 + paint * 0.15;
	vec3 surface_normal = NORMAL;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float hx = dFdx(hgt);
	float hy = dFdy(hgt);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (hx * r1 + hy * r2);
	// Scale the relief with the aggregate. Fine asphalt should not catch
	// the same sharp, noisy highlights as the old four-centimetre chips.
	float bs = (0.006 + 0.03 * near) * grain_amount * grain_amount;
	NORMAL = normalize(abs(det) * NORMAL - grad * bs);

	// ---- night: warm light pools under the lamp arms, with a soft sheen only there
	float pool = 0.0;
	if (lamp_pools > 0.0) {
		float dy = abs(fract(y / lamp_spacing + 0.5) - 0.5) * lamp_spacing;
		pool = exp(-dy * dy / 150.0) * (0.35 + 0.65 * smoothstep(0.1, 1.0, lat)) * lamp_pools;
	}

	ALBEDO = col;
	// matte, dry asphalt; stone tops a touch smoother; tar seals and paint satin
	float rough = 0.86 + (g1 - 0.5) * 0.08 * near - rline * 0.06 * mid;
	rough -= stone_h * 0.08;
	rough = mix(rough, 0.6, seal * 0.8);
	rough = mix(rough, 0.68, max(paint, dpaint));
	rough = mix(rough, 0.5, fdrift);
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.35;

	if (!riviera && glow > 0.0) {
		// original "light current" pattern: flowing chevrons between glowing rails
		float chev = fract((y - abs(UV.x) * 6.0) / 7.0 - TIME * 0.6);
		// thin accents only (well under a tenth of the road glows) so karts read against it
		float bnd = smoothstep(0.0, 0.015, chev) * (1.0 - smoothstep(0.035, 0.055, chev)) * (1.0 - smoothstep(0.5, 0.62, lat));
		vec3 gc = mix(glow_a, glow_b, 0.5 + 0.5 * sin(y * 0.02 + TIME * 0.5));
		float grid = smoothstep(0.96, 1.0, abs(fract(y / 4.0) * 2.0 - 1.0)) * 0.25;
		EMISSION = (line_color * edge * (1.0 - wear * 0.5) * cover * 2.4 + gc * bnd * 0.5 + glow_a * grid * 0.15) * glow;
		ALBEDO = col * 0.8 + gc * 0.02;
		// deep slate, matte away from the lamps; a soft sheen only inside the pools
		ROUGHNESS = clamp(mix(rough, rough - 0.38, pool) + (g2 - 0.5) * 0.1 * near, 0.32, 1.0);
		SPECULAR = mix(0.3, 0.55, pool);
		EMISSION += lamp_color * pool * (0.08 + col * 2.0);
	}

	if (!riviera && !vale && COLOR.b > 0.0) {
		vec2 p=vec2(UV.x*7.,UV.y*5.);
		float a=sin(p.x+sin(p.y*.73+TIME))+sin(p.y*1.34+sin(p.x+TIME*.71))+sin(p.x*.49+p.y*.61+TIME);
		float crest=1.-smoothstep(.025,.29,abs(a));
		ALBEDO *= mix(vec3(1.),vec3(.36,1.,1.14),COLOR.b);
		EMISSION += COLOR.b*vec3(.024,.31,.39)*(.16+.44*crest);
	}

	// Rain film breaks up over the aggregate. SSR supplies the moving
	// reflections. Local colour along the kerbs survives off-screen lights.
	if (riviera) {
		float water = COLOR.b;
		float rain = nz(p * vec2(.078,.124))*.58 + n2*.32 + g1*.10;
		float film = smoothstep(.31,.63,rain);
		float grain_mask = mix(1.,.67 + .53*g2,near);
		NORMAL = normalize(abs(det)*surface_normal - grad * (.0008 + .003*(1.-film))*near);
		ROUGHNESS = mix(mix(.29,.085,film),.52,water);
		SPECULAR = mix(.69,.32,water);
		ALBEDO = col * mix(.69,1.,water);
		float border = smoothstep(.22,1.,lat+.11*(n2-.5));
		float edge_light = border * (.28 + .72*pool);
		vec3 neon = mix(glow_a,glow_b,.5+.46*sin(y*.079+sx*2.5));
		float guide = smoothstep(.96,.99,fract((y - lat*5.)/9.-TIME*.33))*(1.-smoothstep(.41,.52,lat));
		EMISSION = (edge*cover*(1.-wear*.49)*line_color*1.5 +
			neon * (edge_light * .22 * grain_mask + guide*.043*mid)) * (1.-water*.68);
	}
	// Honeycomb paving with shallow bevels. Fade the joints before they alias.
	if (vale) {
		vec2 pitch = vec2(1.,1.73205);
		vec2 a = mod(p,pitch)-pitch*.5;
		vec2 b = mod(p+pitch*.5,pitch)-pitch*.5;
		vec2 h = dot(a,a)<dot(b,b) ? a : b;
		float seam = max(abs(h.x),dot(abs(h),vec2(.5,.866025)));
		float grout = smoothstep(.465,.5,seam)*near;
		float tint = (hash2(floor((p-h)*2.+.5))-.5)*.1*mid;
		float rim = band(lat,.856,.875,aa);
		ALBEDO = col*(.87+tint-.26*grout) + vec3(.44,.24,.05)*rim;
		ROUGHNESS = .54+.23*grout+g1*.08;
		SPECULAR = .39;
	}
	// Satin ice, crosswind scuffs and soft powder at the shoulders.
	if (palace) {
		float frostline = smoothstep(.55,.97,lat+(n2-.5)*.18+(g1-.5)*.07);
		float scuff = nz(vec2(sx*5.+y*.007,y*.034));
		float brushed = smoothstep(.29,.69,scuff)*(.4+.6*near);
		float film = mix(.14,.31,brushed);
		float flake = smoothstep(.77,.85,g2)*near;
		float side = band(lat,.857,.876,aa);
		float diamond = 1.-smoothstep(.024,.033,abs(fract(y/5.)-.5)*.31+abs(lat-.84));
		vec3 ice = mix(vec3(.019,.067,.134),vec3(.11,.22,.36),.38*n2+.24*n1+.11*brushed);
		ALBEDO = mix(ice,col,.19+.81*frostline);
		ALBEDO = mix(ALBEDO,line_color,.73*max(edge,dpaint));
		NORMAL = normalize(abs(det)*surface_normal-grad*(.001+.0025*near+.014*frostline));
		SPECULAR = mix(.63,.28,frostline);
		ROUGHNESS = mix(film,.78,frostline);
		EMISSION = vec3(.12,.54,.72)*(.045+side*.91+flake*.54) + vec3(1.25,.63,.18)*diamond*mid;
	}
	// Let Ultra reflections catch the smooth binder between stones, the
	// compacted frost and the painted lines. The shoulders stay matte.
	if (polished && !riviera && !palace && !vale) {
		float finish = smoothstep(.32,.72,.68*n2+.32*n1) * (1.-smoothstep(.72,.98,lat));
		float film = max(frost*.68,glow) * finish;
		ROUGHNESS = mix(ROUGHNESS,.19+.08*g1,film*.88);
		ROUGHNESS = mix(ROUGHNESS,.32,max(paint,dpaint)*.64);
		SPECULAR = mix(SPECULAR,.58,film);
	}
	if (road_sheen && mid > .001) {
		vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW,NORMAL);
		float strength = mid * (polished ? .52 : 1.) * (1.-.71*max(paint,dpaint));
		EMISSION += strength * (1.-COLOR.b) * road_glints(reflected, clamp(glow,0.,1.), frost, n2, g1, pool, lat);
	}
	// Tie the asphalt to the passing shade on the adjacent banks. Keep
	// painted route lights independent from the diffuse skylight.
	ALBEDO *= mix(passing_cloud(noise_tex,wpos.xz,TIME),vec3(1.),clamp(glow,0.,1.));
	ALBEDO *= 1. - .19*smoothstep(.86,1.,lat);
	pavement_detail(wpos.xz, mat3(VIEW_MATRIX), grain_amount * near * (1. - .68 * max(paint,dpaint)) * (1. - .6 * frost), NORMAL, ROUGHNESS, AO);
	// Blue vertex channel carries submersion for every dive course.
	if (COLOR.b > .001) {
		float light = caustics(wpos.xz,TIME) * (1. - smoothstep(20.,75.,dist));
		ALBEDO *= mix(vec3(1.), vec3(.28,.84,.96), COLOR.b);
		EMISSION += COLOR.b * vec3(.17,.83,1.) * (.023 + light * (.14 + n2*.21));
	}
}
