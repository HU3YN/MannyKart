// Painted concrete for kerbs and barrier blocks (round 8). Vertex colour = paint colour.
// kind 0 (kerb):    UV.x = 0 at the road edge .. 1 at the outer lip, UV.y = metres along.
// kind 1 (barrier): UV.x = metres along, UV.y = height up the block (0 = ground, 1 = top).
// Satin paint with a broad soft sheen, chipped and scuffed to show grey concrete underneath,
// tyre rubber on the kerb's road edge, dust and splash low on the blocks. All fine detail
// fades with distance and pixel footprint so far kerbs / walls read as clean colour.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D regatta_paint : source_color, repeat_enable, filter_linear_mipmap;
uniform bool regatta = false;
uniform int kind = 0;
uniform vec3 concrete : source_color = vec3(0.62, 0.61, 0.58);
uniform vec3 grime : source_color = vec3(0.55, 0.5, 0.44);   // dust / splash colour (per track)
uniform float wear = 1.0;
uniform float glow = 0.0;      // night: paint lit from within (neon blocks), kept moderate

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	float dist = length(VERTEX);
	vec3 an = abs(wnrm);
	// planar projection on the dominant axis (blocks have flat sides / tops)
	vec2 pp = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	float fpx = max(length(dFdx(wpos)), length(dFdy(wpos)));
	float near = (1.0 - smoothstep(10.0, 45.0, dist)) * (1.0 - smoothstep(0.015, 0.05, fpx));
	float mid = 1.0 - smoothstep(35.0, 120.0, dist);
	float g1 = nz(pp * 2.7 + vec2(0.31, 0.12));
	float g2 = nz(pp * 8.3 + vec2(0.77, 0.45));
	float m1 = nz(pp * 0.35 + vec2(0.5, 0.9));

	vec3 paint = OUTPUT_IS_SRGB ? sqrt(COLOR.rgb) : COLOR.rgb;
	// The sign follows the banked block UVs, keeping tight-corner hazard colours.
	if (regatta) {
		vec3 enamel = texture(regatta_paint, vec2(UV.x / 6.0 + 0.25, 1.22 - UV.y * 1.21)).rgb;
		float face = smoothstep(.23, .29, UV.y) * (1.0 - smoothstep(.87, .92, UV.y));
		// Only the ivory blocks have a blue channel above .5 in both renderers.
		float ivory = smoothstep(.46, .58, paint.b);
		paint = mix(paint, enamel, face * ivory * mid);
	}
	// paint is never perfectly flat: soft mottling and brush-roll streaks
	paint *= 0.95 + 0.08 * m1 + (g1 - 0.5) * 0.05 * near;
	float h = kind == 0 ? UV.x : UV.y;

	// chips: noise blobs that cut through the paint to the concrete; more on exposed edges
	float edge_bias = kind == 0 ? smoothstep(0.75, 1.0, UV.x) * 0.12 + (1.0 - smoothstep(0.0, 0.2, UV.x)) * 0.16
		: smoothstep(0.88, 1.0, UV.y) * 0.14;
	float chipn = g2 * 0.55 + g1 * 0.45 + edge_bias + (m1 - 0.5) * 0.15;
	float chip = smoothstep(0.7, 0.73, chipn) * wear * (0.3 + 0.7 * mid);
	vec3 conc = concrete * (0.88 + 0.2 * g2);
	vec3 c = mix(paint, conc, chip);

	// grime: dust low on the blocks / in the kerb's dips, and dark tyre rubber
	if (kind == 0) {
		// tyres ride up the road-side half of the kerb: rubber smears and dulled paint
		float ride = (1.0 - smoothstep(0.15, 0.6, UV.x)) * (0.5 + 0.5 * smoothstep(0.3, 0.7, nz(vec2(UV.y * 0.08, 0.3))));
		float smear = smoothstep(0.35, 0.75, nz(vec2(UV.y * 0.25, UV.x * 1.5 + 0.2)) * 0.6 + g1 * 0.4) * ride;
		c = mix(c, vec3(0.08, 0.08, 0.09), smear * 0.4 * wear);
		float dusty = smoothstep(0.55, 1.0, UV.x) * (0.4 + 0.6 * m1);
		c = mix(c, grime, dusty * 0.3 * wear);
	} else {
		float low = 1.0 - smoothstep(0.0, 0.45 + 0.15 * m1, UV.y);
		c = mix(c, grime, low * 0.45 * wear);
		// horizontal tyre scuffs at bumper height, in a few places
		float scuff = smoothstep(0.62, 0.8, nz(vec2(UV.x * 0.09, 0.71))) * exp(-pow((UV.y - 0.42) / 0.12, 2.0));
		scuff *= smoothstep(0.35, 0.7, nz(vec2(UV.x * 1.3, UV.y * 6.0)));
		c = mix(c, vec3(0.07, 0.07, 0.08), scuff * 0.55 * wear);
		// rain streaks running down from the top lip
		float streak = smoothstep(0.55, 0.85, nz(vec2(UV.x * 1.7, 0.2))) * smoothstep(0.3, 0.95, UV.y) * 0.12;
		c *= 1.0 - streak * wear * mid;
	}

	// surface bump: concrete pores and the chip edges (derivative bump, no extra taps)
	float hgt = (g2 * 0.5 + g1 * 0.5) * near * (0.4 + 0.6 * chip) - chip * 0.35;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float hx = dFdx(hgt);
	float hy = dFdy(hgt);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (hx * r1 + hy * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * 0.03);

	ALBEDO = c;
	// satin paint (broad soft sheen), raw concrete matte
	ROUGHNESS = mix(.69 + (g1 - 0.5) * 0.08 * near, 0.9, max(chip, 0.0));
	SPECULAR = mix(.24, .15, chip);
	if (glow > 0.0) {
		EMISSION = paint * glow * (1.0 - chip * 0.7);
	}
}
