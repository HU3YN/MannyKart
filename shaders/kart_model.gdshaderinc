// One material for every kart and racer part (scripts/kart_model.gd bakes
// them all into this vertex format).
// Per vertex: COLOR.rgb = sRGB albedo, COLOR.a = glow,
//   UV  = (highlight roughness, metallic + 2 * slot),
//   UV2 = (gloss coat + 2 * kind, sheen)   (tyres: UV2.y = radius / tyre radius).
// Slot 1-6 surfaces take their colour from slot_cols (the racer's kart paint,
// second colour, trim, rim, frame), so one cached mesh serves every paint job.
//
// Look: nothing is glossy all over; every material has its own light signature
// (the SHAPE of its highlight) and its own fine surface detail:
//   paint    clean colour, a broad satin sun highlight that travels
//            round the curves, a soft sky sheen on top surfaces only;
//   plastic  softer satin, in between paint and cloth;
//   metal    small sharp flashes tinted by the metal (silver, gold, brass);
//   rubber   absorbs light; tyres get shallow sipes on the tread, moulded rings
//            on the wall and a pale dusty band towards the ground;
//   fabric   broad soft light-to-shade, no hotspot, velvet sheen, fine weave;
//   skin     broad soft wrap with a warm terminator, faint mottling;
//   fur/hair soft wrap, gentle strands combed along the form with a faint
//            sheen band across them.
// Fine detail is procedural (object space, so it sticks to moving parts) and
// fades out by screen footprint, so far surfaces stay calm and never shimmer.

uniform vec4 slot_cols[8];
uniform bool showcase = false;
uniform int paint_finish = 0;
uniform float night_mix = 0.;
#include "res://assets/tracks/reflections/horizon.gdshaderinc"
uniform bool course_reflections = false;
uniform float immersion = 0.;
uniform float dusk = 0.;
uniform float rolling = 0.;
// colour richness (applied in linear light, greys and whites unchanged)
uniform float saturation : hint_range(0.0, 2.0) = 1.07;
uniform float slot_saturation : hint_range(0.0, 2.0) = .979;
uniform float soft_saturation : hint_range(0.0, 2.0) = .985;
// velvet: how far light wraps past the terminator and how strong the rim is
uniform float soft_wrap : hint_range(0.0, 1.0) = 0.45;
uniform float satin_wrap : hint_range(0.0, 1.0) = 0.16;
uniform float velvet_rim : hint_range(0.0, 2.0) = 0.95;
uniform float velvet_glow : hint_range(0.0, 1.0) = 0.12;
// sky fill: down-facing surfaces get less of it, so forms read and colours stay deep
uniform float fill_floor : hint_range(0.0, 1.0) = 0.6;
uniform float fill_all : hint_range(0.0, 1.0) = 0.9;
// fine surface detail (weave, strands, tread) strength; 0 turns it off
uniform float detail : hint_range(0.0, 2.0) = 1.0;
// paint: sun highlight strength and how much sky the tops reflect
uniform float paint_gloss : hint_range(0.0, 3.0) = .77;
uniform float paint_sky : hint_range(0.0, 1.0) = .245;
uniform vec3 dust_col : source_color = vec3(0.62, 0.57, 0.5);

// kinds (scripts/kart_model.gd K_*)
const int K_GEN = 0;
const int K_PAINT = 1;
const int K_PLASTIC = 2;
const int K_METAL = 3;
const int K_RUBBER = 4;
const int K_TREAD = 5;
const int K_WALL = 6;
const int K_FABRIC = 7;
const int K_SKIN = 8;
const int K_FUR = 9;
const int K_GLOSS = 10;
const int K_GLOW = 11;
const int K_MOUTH = 12;

varying vec4 v_m;      // highlight roughness, metallic, coat, sheen
varying float v_bounce;
varying float v_slot;
varying float v_kind;
varying float v_aux;   // tyres: radius / tyre radius
varying float v_soft;  // 1 = skin / fur / hair / fabric
varying vec3 v_op;     // object-space position and normal
varying vec3 v_on;
varying vec3 v_fib;    // fur: strand direction (view space), from fragment to light

void vertex() {
	float sl = floor(UV.y * 0.5 + 0.001);
	v_slot = sl;
	float kd = floor(UV2.x * 0.5 + 0.001);
	v_kind = kd;
	int k = int(kd + 0.5);
	bool tyre = k == K_TREAD || k == K_WALL;
	v_m = vec4(UV.x, UV.y - sl * 2.0, UV2.x - kd * 2.0, tyre ? 0.0 : UV2.y);
	v_aux = tyre ? UV2.y : 1.0;
	float soft_k = (k == K_FABRIC || k == K_SKIN || k == K_FUR) ? 1.0 : 0.0;
	// untyped looks: sheen >= 0.2 still means soft
	float soft_g = smoothstep(0.15, 0.25, v_m.w) * (1.0 - v_m.y) * (1.0 - step(0.5, v_m.z));
	v_soft = k == K_GEN ? soft_g : soft_k;
	v_op = VERTEX;
	v_on = NORMAL;
	// Only the long hair material has this sheen. Ease movement out at
	// the scalp and front hairline so the eyes and goggle band stay fixed.
	// Sample the groom in rest space so the fibres follow the moving locks.
	if (k == K_FUR && v_m.w < .31 && !showcase && rolling > 0.) {
		float free_end = smoothstep(.44,.78,VERTEX.y)*smoothstep(-.08,.25,VERTEX.z);
		float gust = TIME*10.7 - VERTEX.z*9. + VERTEX.x*6.;
		float flutter = sin(gust)*.68 + sin(gust*1.81+VERTEX.y*11.)*.32;
		VERTEX += vec3(.009*flutter,.018*flutter,.022)*free_end*rolling;
	}
}

vec3 rich(vec3 lin, float k) {
	float l = dot(lin, vec3(0.2126, 0.7152, 0.0722));
	return max(mix(vec3(l), lin, k), vec3(0.0));
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// smooth value noise, -1..1
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z) * 2.0 - 1.0;
}

// 1 while a pattern of this period (metres) spans enough pixels, 0 once it would alias
float keep(float period, float px) {
	return 1.0 - smoothstep(period * 0.12, period * 0.3, px);
}

// twill-like weave: thread grid plus a diagonal rib at half the frequency
float weave(vec2 q, float f) {
	return sin(q.x * f) * sin(q.y * f) * 0.55 + sin((q.x + q.y) * f * 0.5) * 0.45;
}

// perturbs view-space normal n by a height field h (metres) given in screen space
vec3 bump(vec3 n, vec3 p, float h) {
	vec3 dpx = dFdx(p);
	vec3 dpy = dFdy(p);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	vec3 nn = abs(det) * n - g;
	return abs(det) > 1e-14 ? normalize(nn) : n;
}

#ifdef DRIVER_SCATTER
// Single-pass approximation to subsurface diffusion on a curved surface.
// Integrate irradiance over a Gaussian arc in the plane of the light. Longer
// red scattering distance warms the light boundary. Five weights sum to one.
varying float skin_curve;
vec3 skin_diffusion(float cosine, float curvature) {
	vec3 sigma = vec3(.037, .021, .014) * curvature;
	vec3 c = cos(sigma);
	vec3 s = sin(sigma);
	float tangent = sqrt(max(0., 1. - cosine*cosine));
	vec3 one = max(c*cosine+s*tangent, vec3(0.)) + max(c*cosine-s*tangent, vec3(0.));
	vec3 c2 = 2.*c*c-1.;
	vec3 s2 = 2.*s*c;
	vec3 two = max(c2*cosine+s2*tangent, vec3(0.)) + max(c2*cosine-s2*tangent, vec3(0.));
	return vec3(.4026 * max(cosine,0.)) + .2442 * one + .0545 * two;
}
#endif

void fragment() {
	int k = int(v_kind + 0.5);
	#ifdef DRIVER_SCATTER
	// Estimate inverse radius from the smooth mesh before fine surface bump.
	float span = length(dFdx(VERTEX)) + length(dFdy(VERTEX));
	float bend = length(dFdx(NORMAL)) + length(dFdy(NORMAL));
	skin_curve = min(14., bend / max(span,.00001)) * (1. - smoothstep(5.,16.,length(VERTEX)));
	#endif
	vec3 c = COLOR.rgb;
	int si = int(v_slot + 0.5);
	float sat = mix(saturation, soft_saturation, v_soft);
	if (si > 0) {
		c *= slot_cols[si].rgb;
		sat = slot_saturation;
	}
	vec3 lin = mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	lin = rich(lin, mix(sat, 1.0, v_m.y));
	// real toy paint never reaches pure white-hot albedo: ease the brightest colours down so they stay deep, not neon
	float hi = max(max(lin.r, lin.g), lin.b);
	lin *= 1.0 - 0.14 * smoothstep(0.45, 0.95, hi) * (1.0 - v_m.y) * (1.0 - COLOR.a) * (1.0 - step(0.5, v_m.z));

	// ---- fine surface detail (object space, faded by screen footprint)
	vec3 op = v_op;
	vec3 on = normalize(v_on);
	float px = max(length(dFdx(op)), length(dFdy(op)));   // metres per pixel here
	float hgt = 0.0;      // bump height (metres)
	float tone = 0.0;     // albedo lift / darken
	float grain = 0.0;
	float cav = 1.0;      // cavity (ambient)
	vec3 fib = vec3(0.0);
	vec3 wt = pow(abs(on), vec3(4.0));
	wt /= wt.x + wt.y + wt.z;
	if (k == K_PAINT) {
		// Pigment suspended below a smooth coat. Object-space flecks disappear
		// before a cell becomes a pixel, including on the spinning rims.
		float mask = detail * keep(.022, px);
		if (mask > 0.) {
			float seed = vnoise(op * 116.);
			float flakes = smoothstep(.32, .82, seed);
			float amount = paint_finish == 1 ? .12 : (paint_finish == 2 ? 1. : .64);
			grain = (flakes - .14) * amount * mask;
			tone = .18 * grain;
			lin += (.042 * amount * mask * flakes) * (lin + vec3(.42));
		}
	} else if (k == K_METAL) {
		// Lathe lines follow the local axis of the fitting.
		grain = sin((op.y + .32*op.z) * 515.) * keep(.012,px) * detail;
		hgt = grain * .000055;
		tone = grain * .065;
	} else if (k == K_FABRIC) {
		float per = 0.019;
		float f = 6.2832 / per;
		float w = wt.x * weave(op.yz, f) + wt.y * weave(op.zx, f) + wt.z * weave(op.xy, f);
		float kf = keep(per, px) * detail;
		float mot = vnoise(op * 28.0) * keep(0.035, px);
		// Tailored panels. A recessed join with parallel rows of thread wraps
		// around the local vertical axis of the cap, jacket or sleeve.
		float angle = atan(op.z, op.x + .00001);
		float rad = length(op.xz);
		float seam = abs(sin(3. * angle + 1.5708)) * rad / 3.;
		float fade = smoothstep(.064,.115,rad) * keep(.039,px) * detail;
		float fold = (1. - smoothstep(.0008,.005,seam)) * fade;
		float stitch = (1. - smoothstep(.0006,.0028,abs(seam-.009))) * fade;
		stitch *= smoothstep(-.46,.1,cos((op.y + rad*.54)*365.)) * keep(.019,px);
		hgt = w * .00039 * kf - .001 * fold + .00065 * stitch;
		tone = w * .115 * kf + mot * .06 * detail - .25 * fold + .23 * stitch;
		lin += vec3(.066,.051,.035) * stitch;
		cav = 1. - .16 * max(-w, 0.) * kf - .19 * fold;
	} else if (k == K_FUR && v_m.w > .34) {
		// Groom in object space. Sweep down the nape, outwards over the
		// cheeks, then break up each wide lock with shorter guard hairs.
		float front = smoothstep(-.11,.14,-op.z);
		float fall = op.y + .52*op.x*op.x;
		vec3 groom = vec3(op.x, fall, op.z-.24*fall);
		float wave = vnoise(groom*vec3(12.,11.,10.));
		float x = mix(op.x + .19*op.y*op.x,fall,front);
		float y = mix(op.y,abs(op.x),front);
		// At the crown the part turns across the head. Use the same
		// noise samples for both directions so the fibres travel with the rig.
		float crest = smoothstep(.34,.449,op.y) * smoothstep(.02,.18,op.z);
		float arc = op.y - .19*op.x + .26*op.x*op.x + .022*sin(13.*op.x+op.y*6.);
		vec3 comb = mix(vec3(x,y,groom.z),vec3(arc,op.x,.53*op.z),crest);
		comb.xz += vec2(.009,.012)*wave;
		float tuft = vnoise(comb*vec3(49.,12.,39.));
		float split = vnoise(comb*vec3(119.,24.,83.) + .51*tuft);
		float silk = vnoise(comb*vec3(293.,47.,182.) + split*.66);
		float lock = tuft*keep(.054,px)*detail;
		float tip = split*keep(.023,px)*detail;
		// The fine ends fade first. Broader ridges remain at normal
		// pursuit distance, curving with the sweep of the crown.
		float ridge = sin(comb.x*443.+wave*3.+split*1.5);
		// Broad strands stay stable at chase distance when single hairs
		// drop below a pixel. Let the root darken into the collar.
		float parting = sin(comb.x*198.+wave*4.6+tuft*1.95);
		float wisp = parting*keep(.039,px)*detail*(1.-front);
		// Keep the short, fine muzzle coat distinct from the long
		// guard hairs. A repeating ridge here reads as stripes in portraits.
		float nap = 1. - .76*front;
		lock *= nap;
		tip *= nap;
		float strand = (silk + .64*ridge*(1.-front))*keep(.021,px)*detail*nap;
		// Light tips over shaded roots. Keep the fine relief below 1 mm.
		tone = .17*lock + .25*tip + .32*strand + .12*wisp;
		lin *= mix(vec3(.86,.77,.74),vec3(1.12,1.20,1.1),smoothstep(.04,.47,op.y));
		lin *= mix(vec3(1.),vec3(1.08,1.32,1.14),crest) * (1.+.22*strand);
		// Soft undercoat peeks through the darker partings in the long locks.
		lin *= mix(vec3(1.), vec3(.95,.83,.78), max(0.,-lock));
		hgt = .00063*lock + .00049*tip + .00027*strand;
		cav = 1. - .17*max(-lock,0.) - .10*max(-tip,0.);
		vec3 flow = mix(vec3(op.x*(.27+front), -.19+.05*wave, .083),
				vec3(.26,-.19*op.x+.03*wave,.046),crest);
		fib = normalize(mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*(flow - on*dot(flow,on)) + vec3(.00001));
	} else if (k == K_FUR) {
		// strands combed along the part's own up axis (radial from the crown on top)
		float th = atan(op.z, op.x);
		float rxz = max(length(op.xz), 0.02);
		float wav = vnoise(op * vec3(9.0, 4.0, 9.0));
		float s1 = sin(th * 120.0 + 2.6 * wav + 1.5 * sin(op.y * 30.0 + th * 3.0));
		float s2 = sin(th * 233.0 + 3.1 * vnoise(op * vec3(14.0, 5.0, 14.0)));
		float kf = keep(6.2832 * rxz / 120.0, px) * detail;
		float kf2 = keep(6.2832 * rxz / 233.0, px) * detail;
		// strands come in soft clumps: their strength varies over the surface
		float clump = vnoise(op * vec3(22.0, 8.0, 22.0));
		float amp = 0.35 + 0.65 * smoothstep(-0.4, 0.6, clump);
		float s = (s1 * kf * 0.55 + s2 * kf2 * 0.45) * amp;
		float lock = sin(th * 33. + 2.8 * wav) * keep(6.2832 * rxz / 33., px) * detail;
		// Broader, combed guard hairs stay readable from a chase camera.
		float nap = sin(th*55. + 4.*wav + 1.8*sin(2.*th+op.y*19.));
		nap *= keep(TAU*rxz/55.,px)*amp*detail;
		hgt = s * .00056 + lock * .00045 + nap*.00054;
		tone = s * .15 + nap*.16 + lock * .097 + clump * .089 * keep(.05, px) * detail;
		cav = 1.0 - 0.05 * max(-s, 0.0);
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 rad = normalize(vec3(op.x, 0.0, op.z) + vec3(1e-4, 0.0, 0.0));
		vec3 t = (up - on * on.y) + 0.25 * (rad - on * dot(rad, on));
		fib = normalize(mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * t) + vec3(1e-5));
	} else if (k == K_SKIN) {
		float mot = vnoise(op * 22.0) * 0.6 + vnoise(op * 61.0) * 0.4;
		tone = mot * 0.03 * keep(0.03, px) * detail;
	} else if (k == K_RUBBER) {
		lin += vec3(.008,.009,.012);
		float gr = vnoise(op * 140.0);
		tone = gr * 0.08 * keep(0.012, px) * detail;
	} else if (k == K_TREAD || k == K_WALL) {
		// wheel space: axis = X
		lin += vec3(.012,.014,.019);
		float th = atan(op.z, op.y);
		float rr = length(op.yz);
		float aux = max(v_aux, 0.3);
		float rt = rr / aux;                   // tyre radius
		if (k == K_TREAD) {
			// geometric grooves (radius below the outer face) collect shadow
			float groove = 1.0 - smoothstep(0.972, 0.993, v_aux);
			// shallow sipes across the face, slightly angled, between fine ribs
			float n_s = 45.0;
			float sp = 6.2832 * rt / n_s;
			float sip = pow(0.5 + 0.5 * cos(th * n_s + abs(op.x) / max(rt, 0.1) * 10.), 6.0);
			float rib = 0.5 + 0.5 * cos(op.x / max(rt, 0.1) * 30.0);
			float kf = keep(sp, px) * detail * (1.-rolling);
			float kr = keep(6.2832 * max(rt, 0.1) / 30.0, px) * detail;
			hgt = -(sip * 0.0013 * kf + rib * 0.00025 * kr);
			cav = 1.0 - 0.5 * groove - 0.2 * sip * kf;
			tone = 0.3 - 0.75 * groove - 0.34 * sip * kf + vnoise(op * 150.0) * 0.06 * keep(0.012, px) * detail;
		} else {
			// moulded concentric rings on the outer wall
			float ring = sin(rr / max(rt, 0.1) * 95.0);
			float kr = keep(6.2832 * max(rt, 0.1) / 95.0, px) * detail * smoothstep(0.66, 0.74, v_aux) * (1.0 - smoothstep(0.88, 0.94, v_aux));
			// Raised shoulder bead and a broken stripe stamped into the sidewall.
			float band = (1. - smoothstep(.008,.023,abs(v_aux-.805))) * keep(.061,px) * detail;
			float ticks = band * smoothstep(-.55,-.25,cos(th * 36. + v_aux*16.));
			ticks = mix(ticks,.36*band,rolling);
			lin += vec3(.105,.094,.075) * ticks;
			hgt = ring * .00036 * kr + ticks * .0008;
			tone = vnoise(op * 150.0) * 0.06 * keep(0.012, px) * detail;
		}
		// dust: a pale band on the outer wall and the tread shoulders, heavier near the ground
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float below = clamp((MODEL_MATRIX[3].y - wp.y) / max(rt, 0.05), 0.0, 1.0);
		float band = k == K_WALL ? smoothstep(0.78, 0.97, v_aux) : 0.25;
		float dn = 0.75 + 0.25 * vnoise(op * 40.0);
		float dust = (band * 0.055 + smoothstep(0.3, 0.95, below) * 0.095) * dn;
		lin = mix(lin, dust_col * 0.5, clamp(dust, 0.0, 0.6));
	}
	lin *= 1.0 + tone;
	// The Compatibility path accumulates light in sRGB. Convert the
	// finished linear base colour back once, after the fabric and paint details.
	if (OUTPUT_IS_SRGB) {
		lin = mix(12.92 * lin, 1.055 * pow(max(lin, vec3(0.0)), vec3(1.0 / 2.4)) - .055, greaterThan(lin, vec3(.0031308)));
	}
	ALBEDO = lin;
	if (detail > 0.0 && hgt != 0.0) {
		NORMAL = bump(NORMAL, VERTEX, hgt);
	}
	v_fib = fib;
	v_bounce = 1.-smoothstep(12.,36.,length(VERTEX));
	METALLIC = v_m.y;

	// environment reflection per material (the sun highlight is shaped in light())
	float ny = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float up = smoothstep(-0.1, 0.85, ny);
	float rough_env = v_m.x;
	float spec_env = 0.5;
	if (k == K_PAINT) {
		rough_env = .51;
		spec_env = mix(0.1, paint_sky, up);
		if (si > 0 && paint_finish == 1) {
			rough_env = 0.78;
			spec_env *= 0.33;
		} else if (si > 0 && paint_finish == 2) {
			rough_env = .37;
			METALLIC = 0.58;
			spec_env = .43;
		} else if (si > 0 && paint_finish == 3) {
			float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			ALBEDO = mix(lin, vec3(0.38, 0.7, 1.0), edge * 0.64);
			rough_env = .41;
		}
	} else if (k == K_PLASTIC || k == K_GEN) {
		rough_env = max(v_m.x + .16, .67);
		spec_env = mix(.08, .17, up);
	} else if (k == K_METAL) {
		rough_env = max(v_m.x * 1.46, .32);
	} else if (k == K_RUBBER || k == K_TREAD || k == K_WALL) {
		rough_env = 0.95;
		spec_env = 0.08;
	} else if (k == K_FABRIC || k == K_FUR) {
		rough_env = 0.92;
		spec_env = 0.08;
	} else if (k == K_SKIN) {
		rough_env = 0.8;
		spec_env = 0.12;
	} else if (k == K_MOUTH) {
		rough_env = 0.6;
		spec_env = 0.2;
	}
	ROUGHNESS = clamp(rough_env - grain * .075, .12, 1.);
	SPECULAR = spec_env;
	AO = mix(fill_floor, 1.0, smoothstep(-0.65, 0.55, ny)) * fill_all * cav;
	AO_LIGHT_AFFECT = 0.0;
	// velvet: grazing angles glow faintly with their own colour, like light caught in fuzz
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fr = pow(1.0 - nv, 3.0);
	EMISSION = lin * COLOR.a * 4.0 + lin * fr * v_soft * velvet_glow;
	// Use a prefiltered district panorama on nearby vehicles. The low preset
	// and studio retain the softbox highlights without a texture read.
	bool coated = k == K_PAINT && (si == 0 || paint_finish != 1);
	float reflection = 0.;
	if (course_reflections && (k == K_METAL || k == K_GLOSS || coated)) {
		reflection = 1. - smoothstep(9.,22.,length(VERTEX));
		if (reflection > .001) {
			vec3 dir = mat3(INV_VIEW_MATRIX) * reflect(-VIEW,NORMAL);
			// Filter the district reflection over a wider area on satin paint.
			float lod = clamp(log2(1.+px*167.) + (rough_env-.25)*3.4 + (coated ? .95 : .18), .7, 5.2);
			vec3 ray = dir;
			// Compress the sky toward the line of buildings in curved
			// enamel. Leave mirror-polished trim physically aligned.
			ray.y *= coated ? .48 + .52*dir.y*dir.y : .79 + .21*dir.y*dir.y;
			vec3 env_color = horizon_sample(ray,lod);
			float pole = smoothstep(.88,.997,abs(dir.y));
			vec3 zenith = mix(vec3(.59,.77,.99),vec3(.09,.08,.26),night_mix);
			if (!OUTPUT_IS_SRGB) zenith *= zenith;
			env_color = mix(env_color,dir.y > 0. ? zenith : vec3(.12),pole);
			float luma = dot(env_color, vec3(.24,.65,.11));
			float ground = smoothstep(-.48,.08,dir.y);
			// Suppress the road under the car. Draw a fine, warm glint
			// along the boundary where the enamel rolls into the light.
			vec3 radiance = env_color*(.40+.65*ground)*(.62+.75*luma);
			radiance *= mix(vec3(1.), vec3(.35,.56,.94), dusk);
			radiance = mix(radiance, vec3(.02,.22,.29)*(.33+.67*ground), immersion);
			if (k == K_METAL) {
				// Reserve the bright end of the metal response for reflected
				// windows and sky. Keep gold warm even in the shade.
				ALBEDO *= mix(1.,.38+.13*ground,reflection);
				SPECULAR *= 1.-.65*reflection;
				EMISSION += lin * radiance * (OUTPUT_IS_SRGB ? .62 : .88) * reflection;
			} else if (k == K_GLOSS) {
				EMISSION += radiance * (.067+.12*fr) * reflection;
				// A small sky catchlight travels over the cornea or visor.
				float gleam = dot(NORMAL,vec3(-.29,.38,.878));
				EMISSION += vec3(1.,.946,.84) * smoothstep(.982,.999,gleam) * .49 * reflection;
			} else {
				float pearl = paint_finish == 2 ? 1.32 : 1.;
				float amount = (.115+.214*fr+.022*up) * pearl;
				float light_band = smoothstep(.27,.84,luma);
				radiance *= mix(vec3(.58,.52,.48),vec3(1.16,1.09,.99),light_band);
				// Retain the paint hue under the skylight.
				radiance = mix(radiance,vec3(dot(radiance,vec3(.26,.62,.12))),.29);
				ALBEDO *= 1. - (.103+.121*fr)*reflection;
				SPECULAR *= 1.-.58*reflection;
				EMISSION += radiance * amount * reflection;
			}
		}
	}
	if (coated) {
		float horizon = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.)).y;
		float ribbon = smoothstep(.04,.18,horizon) * (1.-smoothstep(.19,.5,horizon));
		vec3 tint = mix(vec3(.68,.81,1.), lin, .39);
		float strength = showcase ? .053 : .037;
		EMISSION += tint * strength * (ribbon + .75*fr) * (.55+.45*up) * (1.+grain) * (1.-reflection);
	}
	{
		// Keep a warm reflected edge on the down-sun side. The bounce
		// is strongest on fibres and chrome, weakest on matte paint.
		float edge = 1. - nv;
		float near_kart = 1. - smoothstep(10.,23.,length(VERTEX));
		float lift = (1.-smoothstep(.22,.9,ny)) * smoothstep(-1.,-.42,ny);
		vec3 sand = mix(vec3(1.,.661,.39),vec3(.48,.51,.88),night_mix);
		if (k == K_FUR || k == K_FABRIC || k == K_SKIN) {
			float fibers = k == K_FUR ? .51 : .21;
			float velvet = edge*edge*near_kart*fibers*(.31+.69*up);
			EMISSION += sand*velvet*(.39+.5*lin) + lin*sand*lift*.053;
			ALBEDO *= mix(.84,1.,smoothstep(-.62,.47,ny));
			EMISSION += lin * near_kart * (.034+.032*up);
			if (course_reflections && k != K_FABRIC) {
				// Broad, warm bounce from the track on the camera side. Keep
				// white muzzles neutral and the silhouette distinct in shadow.
				float dark = 1.-smoothstep(.37,.91,max(c.r,max(c.g,c.b)));
				float fill = smoothstep(-.48,.89,dot(NORMAL,vec3(.49,.13,.86)));
				vec3 card = mix(vec3(1.,.82,.63),vec3(.58,.72,1.),max(dusk,night_mix));
				EMISSION += card * lin * (.016+.103*dark)*fill*near_kart*cav;
			}
		} else if (k == K_TREAD || k == K_WALL || k == K_RUBBER) {
			ALBEDO *= vec3(.92,.93,.965)*(.71+.39*up);
			// Dust on the ridges catches light off the pavement. Retain
			// dark grooves and a soft falloff towards the contact patch.
			float shoulder = smoothstep(-.95,.35,ny);
			float high = k == K_TREAD ? smoothstep(.969,.996,v_aux) : .42;
			float bounce = (.19+.81*shoulder)*(.46+.54*high)*cav;
			float road = (OUTPUT_IS_SRGB ? .149 : .032) * (1.-night_mix*.48) * (showcase ? .53 : 1.);
			if (k == K_TREAD) {
				// Circumferential wear on the rolling face, filtered at distance.
				float crown = keep(.019,px) * detail;
				float ribs = .5 + .5*cos(op.x*284.);
				bounce *= .95 + crown*(.18*ribs-.055) + rolling*(.18+.27*ribs)*crown;
			}
			EMISSION += near_kart*(vec3(1.,.913,.858)*road*bounce + vec3(.095,.09,.093)*edge*edge*up);
			ROUGHNESS = .77;
			SPECULAR = .21;
		} else if (k == K_METAL || k == K_PAINT) {
			// Curved surfaces see a narrow sky band above the dark road.
			vec3 ray = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
			float silver = smoothstep(-.16,.012,ray.y)*(1.-smoothstep(.075,.44,ray.y));
			vec3 sky_fill = mix(vec3(.78,.855,1.),vec3(.98,.72,.39),smoothstep(-.1,.39,ray.x));
			float strength = k == K_METAL ? .21 : (paint_finish == 1 ? 0. : .063);
			EMISSION += sky_fill*silver*strength*near_kart*(1.-.89*reflection)*(.54+.46*lin);
			float polish = k==K_METAL ? .32 : (paint_finish == 1 ? .0 : .068);
			float heel = smoothstep(.15,.51,edge)*(1.-smoothstep(.58,.95,edge));
			EMISSION += (sand * (.25*lift + heel*.47 + edge*edge*.64)) * polish * near_kart * (1.-.77*reflection);
		}
	}
	// At close range show the curved glass around the light. A headlamp
	// shouldn't read as a white disc when the camera catches its reflector.
	if (k == K_GLOW) {
		float core = smoothstep(.54, 1., nv);
		float level = OUTPUT_IS_SRGB ? .73 : 1.26;
		ALBEDO = lin * (.20 + .09 * core);
		EMISSION = lin * min(COLOR.a * 4., level) * (.55 + .45 * core);
	}
}

float ggx(float ndh, float a) {
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	return a2 / (PI * dd * dd);
}

void light() {
	int k = int(v_kind + 0.5);
	float soft = v_soft;
	float ndl = dot(NORMAL, LIGHT);
	float d_lam = clamp(ndl, 0.0, 1.0);
	// wrap: how far the light creeps past the terminator (wide = soft material)
	float w = satin_wrap;
	if (k == K_FABRIC) {
		w = soft_wrap + 0.08;
	} else if (k == K_FUR) {
		w = soft_wrap + 0.12;
	} else if (k == K_SKIN) {
		w = soft_wrap;
	} else if (k == K_METAL) {
		w = 0.0;
	} else if (k == K_RUBBER || k == K_TREAD || k == K_WALL) {
		w = 0.08;
	} else if (k == K_PAINT) {
		w = satin_wrap * 0.7;
	} else if (k == K_GEN) {
		w = mix(satin_wrap, soft_wrap, soft);
	}
	float d_wrap = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	// the wrapped part is light scattering under the surface, so a cast shadow only partly removes it
	float att_soft = mix(ATTENUATION, 1.0, 0.24 * soft);
	float norm = 1.0 / (1.0 + 0.35 * w);
	if (OUTPUT_IS_SRGB && LIGHT_IS_DIRECTIONAL) {
		norm *= 1. - .17*smoothstep(.44,.96,max(ALBEDO.r,max(ALBEDO.g,ALBEDO.b)));
	}
	vec3 lc = LIGHT_COLOR / PI;
	float diff = (d_lam * ATTENUATION + (d_wrap - d_lam) * att_soft) * norm;
	// colour-rich terminator: a deeper, slightly warmer version of the surface colour
	float mx = max(max(ALBEDO.r, ALBEDO.g), max(ALBEDO.b, 0.04));
	vec3 hue = mix(ALBEDO / mx, vec3(1.0, 0.55, 0.45), k == K_SKIN ? 0.32 : 0.2);
	float band = d_wrap * (1.0 - d_wrap) * 4.0 * (1.0 - d_lam * 0.6);
	DIFFUSE_LIGHT += lc * (diff + band * att_soft * mix(0.085, 0.215, soft) * hue);

	#ifdef DRIVER_SCATTER
	if (k == K_SKIN && skin_curve > .001 && LIGHT_IS_DIRECTIONAL) {
		// Replace a portion of the direct diffuse response. Keep the existing
		// shadow attenuation and the specular lobe separate from diffusion.
		DIFFUSE_LIGHT += lc * ATTENUATION * .52 * (skin_diffusion(ndl, skin_curve) - d_lam);
	}
	#endif

	// Soft, camera-side pavement bounce under the brow, chassis and
	// overhangs. Gate it with actual sun visibility so lit fur and cream
	// trim retain texture. No second directional light or shadow cascade.
	if (LIGHT_IS_DIRECTIONAL && !showcase && k != K_GLOW) {
		float daylight = 1. - max(night_mix,dusk);
		float shade = 1.-smoothstep(.04,.66,d_lam*ATTENUATION);
		float card = smoothstep(-.54,.93,dot(NORMAL, vec3(.57,.28,.77)));
		float bounce = mix(.071,.26,soft) * (.22+.78*card) * shade;
		bounce *= (1.-.49*smoothstep(.65,.97,mx)) * (.54+.46*daylight);
		vec3 sand = mix(vec3(.42,.49,.81),vec3(1.,.783,.548),daylight);
		float range_fade = v_bounce;
		DIFFUSE_LIGHT += sand * bounce * range_fade * (1.-.78*immersion);
		// The long warm edge is strongest on fur facing away from camera.
		float silhouette = 1.-clamp(dot(NORMAL,VIEW),0.,1.);
		float edge_light = smoothstep(.17,.91,dot(NORMAL,vec3(-.81,.58,-.05)));
		// Sky reflected along upper arcs and warm transmission through
		// fibres. Follow the actual sun and shadow map through each bend.
		float shoulder = smoothstep(-.17,.72,ndl);
		float edge = silhouette*silhouette;
		float reach = daylight*range_fade*(1.-immersion);
		if (k == K_FUR || k == K_FABRIC) {
			float facing = smoothstep(-.43,.56,ndl);
			float transmission = mix(.33,1.,ATTENUATION)*facing*edge;
			vec3 amber = vec3(1.,.58,.245);
			float fibre = (k == K_FUR ? .84 : .32);
			SPECULAR_LIGHT += amber*transmission*fibre*reach*(.92-.41*mx);
			DIFFUSE_LIGHT += vec3(.32,.23,.17)*reach*shoulder*(1.-mx*.65);
		} else if (k == K_PAINT) {
			float sky = smoothstep(-.11,.76,NORMAL.y);
			DIFFUSE_LIGHT += vec3(.19,.26,.32)*sky*reach*(1.-.65*mx);
		}
		SPECULAR_LIGHT += sand * edge_light * silhouette * silhouette
				* range_fade * (.048+.22*soft) * (1.-.75*immersion);
	}

	// A soft bounce for moonlit courses. Use the directional key to scale
	// it out at daylight levels. No extra light or shadow pass per kart.
	if (LIGHT_IS_DIRECTIONAL && !showcase) {
		float night = 1. - smoothstep(.68, 1.45, dot(lc, vec3(.21,.72,.07)));
		night *= smoothstep(1.02, 1.36, lc.b / max(lc.r, .001));
		float lift = .5 + .5 * clamp(dot(NORMAL,vec3(-.45,.65,.6)), -1.,1.);
		float edge = pow(1. - clamp(dot(NORMAL, VIEW),0.,1.), 3.);
		DIFFUSE_LIGHT += vec3(.84,.9,1.) * night * (.11+.29*lift);
		SPECULAR_LIGHT += vec3(.06,.12,.21) * night * edge * lift;
	}

	vec3 H = normalize(LIGHT + VIEW);
	float ndh = clamp(dot(NORMAL, H), 0.0, 1.0);
	float ndv = clamp(dot(NORMAL, VIEW), 0.001, 1.0);
	float ldh = clamp(dot(LIGHT, H), 0.0, 1.0);
	float fw = pow(1.0 - ldh, 5.0);
	vec3 spec = vec3(0.0);
	float sun = d_lam * ATTENUATION;
	if (k == K_FABRIC) {
		// velvet sheen (Charlie): a soft glow towards grazing angles, never a hotspot
		float r = 0.55;
		float inv = 1.0 / r;
		float sin2 = max(1.0 - ndh * ndh, 0.0078125);
		float dc = (2.0 + inv) * pow(sin2, inv * 0.5) / (2.0 * PI);
		float vis = 1.0 / (4.0 * (d_lam + ndv - d_lam * ndv) + 1e-3);
		spec = dc * vis * mix(vec3(0.04), ALBEDO / mx * 0.12, 0.6) * sun;
	} else if (k == K_FUR) {
		// strands: a faint sheen band across the fibres (Kajiya-Kay), tinted by the fur
		vec3 t = normalize(v_fib - NORMAL * dot(v_fib, NORMAL) + vec3(1e-5));
		float th = dot(t, H);
		float sh = pow(max(1.0 - th * th, 0.0), 18.0);
		spec = sh * .065 * mix(vec3(1.0), ALBEDO / mx, 0.5) * smoothstep(0.0, 0.3, ndl) * ATTENUATION;
	} else if (k == K_SKIN) {
		// very broad, faint skin sheen
		float a = 0.62;
		float D = ggx(ndh, a);
		float kk = a * 0.5;
		float vis = 0.25 / ((d_lam * (1.0 - kk) + kk) * (ndv * (1.0 - kk) + kk));
		spec = vec3(D * vis * (0.022 + 0.978 * fw) * sun);
	} else {
		// GGX lobe; roughness (and so the highlight's size) per material
		float r = v_m.x;
		float f0s = 0.04;
		float gain = 1.0;
		if (k == K_PAINT) {
			r = clamp(r*1.27, .384, .54);
			f0s = 0.05;
			gain = paint_gloss;
			if (v_slot > 0.5 && paint_finish == 1) { r = 0.68; gain *= 0.4; }
			if (v_slot > 0.5 && paint_finish >= 2) { r = .304; gain *= 1.18; }
		} else if (k == K_PLASTIC || k == K_GEN) {
			r = max(r, .61);
			f0s = 0.035;
		} else if (k == K_METAL) {
			r = clamp(r*1.13, .245, .43);
		} else if (k == K_RUBBER || k == K_TREAD || k == K_WALL) {
			r = 0.8;
			f0s = 0.014;
		} else if (k == K_MOUTH) {
			r = 0.5;
			f0s = 0.03;
		}
		float a = max(r * r, 0.004);
		float D = ggx(ndh, a);
		float kk = a * 0.5;
		float vis = 0.25 / ((d_lam * (1.0 - kk) + kk) * (ndv * (1.0 - kk) + kk));
		vec3 f0 = mix(vec3(f0s), ALBEDO, METALLIC);
		vec3 F = f0 + (vec3(1.0) - f0) * fw;
		spec = D * vis * F * sun * gain;
	}

	// soft rim: strongest when the light is behind the racer, tinted by the surface colour
	float fr = pow(1.0 - ndv, 3.0);
	float back = clamp(dot(-VIEW, LIGHT), 0.0, 1.0);
	float rim = fr * (0.32 + 0.82 * back) * smoothstep(-0.35, 0.45, ndl) * att_soft;
	vec3 rim_col = mix(vec3(1.0), ALBEDO / mx, 0.55);
	spec += rim * v_m.w * velvet_rim * rim_col;
	// Retain the contour of a polished panel at grazing sun angles.
	// Compress direct highlights before the LDR framebuffer can clip them.
	if (OUTPUT_IS_SRGB) {
		spec /= 1. + max(spec.r,max(spec.g,spec.b))*1.52;
	}
	SPECULAR_LIGHT += LIGHT_COLOR * spec * SPECULAR_AMOUNT;
}
