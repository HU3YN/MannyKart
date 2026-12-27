// Terrain, grass verges and distant land. Base colour (soil / grass / sand / snow) comes
// from linear vertex colours; this shader adds slope-based rock with optional strata,
// macro colour variation, fine ground detail and a perturbed normal so the ground
// reads as lit 3D surface instead of flat paint.
shader_type spatial;
render_mode diffuse_burley;

#include "res://shaders/cloud_shadow.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_a : source_color = vec3(0.62, 0.58, 0.54);
uniform vec3 rock_b : source_color = vec3(0.48, 0.45, 0.43);
uniform vec3 tint_warm : source_color = vec3(1.10, 1.05, 0.88);
uniform vec3 tint_cool : source_color = vec3(0.84, 0.95, 0.82);
uniform vec3 fleck_color : source_color = vec3(1.0, 0.95, 0.6);
uniform float fleck_amount = 0.0;      // tiny flowers / pebbles on flat ground
uniform float slope_lo = 0.60;          // normal.y where rock is full
uniform float slope_hi = 0.84;          // normal.y where rock starts
uniform float strata = 0.0;             // horizontal rock bands (canyon)
uniform float snow = 0.0;               // sparkle + cool shading
uniform float bump = 1.0;
uniform float blade = 1.0;              // directional grass streaks on soft ground
uniform vec3 rock_c : source_color = vec3(0.55, 0.5, 0.46);   // accent hue for exposed rock
uniform float rock_var = 0.0;           // how much rock drifts toward rock_c in broad patches
uniform vec3 dust_color : source_color = vec3(0.9, 0.85, 0.75); // pale drift on flat ground
uniform float dust_amount = 0.0;
uniform float mute = 0.0;               // pull soft ground toward grey so racers pop
uniform float ripples = 0.0;            // wind ripples on sandy ground (round 8)
uniform float shelves = 0.0;            // stepped ledges on rock faces (round 8)
uniform vec3 dry_color : source_color = vec3(0.62, 0.6, 0.36);  // dry patches in grass
uniform float dry_amount = 0.0;
uniform float near_detail = 1.0;        // fine close-up texture on soft ground

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// verge ground cover (UV.x = 2 + height fraction, UV.y = 0): sway the tips
	if (UV.x > 1.5 && UV.y < 0.5) {
		float t = UV.x - 2.0;
		float ph = wpos.x * 0.35 + wpos.z * 0.27;
		float gust = 0.6 + 0.4 * sin(TIME * 0.7 + wpos.x * 0.02);
		float s = sin(TIME * 2.1 + ph) * 0.05 * t * t * gust;
		VERTEX.x += s;
		VERTEX.z += s * 0.6;
	}
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

float hgt(vec2 p) {
	return nz(p * 0.06) * 0.9 + nz(p * 0.31) * 0.45 + nz(p * 1.7) * 0.12;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(60.0, 220.0, dist);

	float m1 = nz(p * 0.0021 + vec2(0.37, 0.11));
	float m2 = nz(p * 0.011);
	float d1 = nz(p * 0.06);
	float d2 = nz(p * 0.31);
	float d3 = nz(p * 1.7);

	// ---- bumpy normal from a small height field (finite differences)
	float e = 0.03;
	float h0 = hgt(p);
	float hx = hgt(p + vec2(e, 0.0));
	float hz = hgt(p + vec2(0.0, e));
	vec3 n = normalize(wnrm);
	float slope_y = n.y;

	// ---- soft ground (vertex colour) with macro + micro variation
	vec3 base = COLOR.rgb;
	base *= mix(tint_cool, tint_warm, smoothstep(0.28, 0.72, m1));
	base *= 0.9 + 0.18 * m2;
	base *= 0.95 + 0.08 * d1;
	float streak = nz(vec2(p.x * 2.6, p.y * 0.55) + vec2(d1 * 2.0)) * nz(vec2(p.x * 0.6, p.y * 2.4));
	base *= 1.0 + (streak - 0.25) * 0.15 * blade * near;
	base *= 0.97 + 0.05 * d3;
	// mown stripes on the track-side verges (UV.x = 1 marks verge vertices)
	if (UV.x > 0.5) {
		float stripe = step(0.5, fract(UV.y / 7.0));
		base *= mix(1.0, 0.9 + 0.16 * stripe, blade);
	}
	// flecks: tiny bright dots (flowers, pebbles, sparkle)
	float fl = smoothstep(0.78, 0.83, nz(p * 2.3 + vec2(0.5, 0.2)) * nz(p * 0.9));
	base = mix(base, fleck_color, fl * fleck_amount * 0.5 * near);

	// ---- round 8: fine close-up texture that calms down with distance / pixel footprint
	float fpx = max(length(dFdx(p)), length(dFdy(p)));
	float close = (1.0 - smoothstep(8.0, 40.0, dist)) * (1.0 - smoothstep(0.01, 0.04, fpx)) * near_detail;
	float sandy = smoothstep(0.0, 0.1, base.r - base.g) * (1.0 - smoothstep(0.02, 0.1, base.b - base.r));
	float leafy = smoothstep(0.02, 0.1, base.g - base.r);
	// dry, straw-coloured patches in the grass and greener damp hollows
	float dryn = smoothstep(0.55, 0.72, m2 * 0.6 + d1 * 0.4);
	base = mix(base, dry_color * (0.9 + 0.2 * d2), dryn * dry_amount * leafy);
	if (close > 0.003) {
		float f1 = nz(p * 5.3 + vec2(0.71, 0.33));
		float f2 = nz(p * 13.1 + vec2(0.27, 0.91));
		// grass: clumpy light / dark blades
		float blades = (f1 - 0.5) * 0.22 + (f2 - 0.5) * 0.18;
		base *= 1.0 + blades * close * leafy * blade;
		// sand: fine grains and specks
		base *= 1.0 + ((f2 - 0.5) * 0.12 + smoothstep(0.74, 0.78, f1) * 0.08 - smoothstep(0.27, 0.23, f2) * 0.1) * close * sandy;
	}
	// wind ripples on sand: soft parallel ridges that wander, fading out with distance
	float rip_k = ripples * sandy * (1.0 - smoothstep(25.0, 90.0, dist)) * (1.0 - smoothstep(0.03, 0.09, fpx));
	float rip = 0.0;
	if (rip_k > 0.003) {
		float ph = dot(p, vec2(0.83, 0.56)) * 5.5 + (d1 - 0.5) * 9.0 + (d2 - 0.5) * 2.0;
		rip = (sin(ph) * 0.5 + 0.5);
		rip = rip * rip * rip_k * smoothstep(0.85, 0.98, slope_y);
		base *= 1.0 + (rip - 0.12) * 0.12;
	}

	// ---- rock on steep slopes, with a noisy boundary
	float edge = (d1 - 0.5) * 0.18 + (d2 - 0.5) * 0.08;
	float rockw = 1.0 - smoothstep(slope_lo, slope_hi, slope_y + edge);
	// cliffs: sample the rock noise on the wall itself, not projected from above
	// (top-down projection smears into vertical streaks on steep faces)
	vec2 hz2 = normalize(vec2(-n.z, n.x) + vec2(1e-4, 0.0));
	vec2 pr = mix(p, vec2(dot(wpos.xz, hz2), wpos.y), smoothstep(0.85, 0.5, slope_y));
	float r1 = nz(pr * 0.06);
	float r2 = nz(pr * 0.31);
	float r3 = nz(pr * 1.7);
	vec3 rock = mix(rock_b, rock_a, smoothstep(0.3, 0.7, r2 * 0.6 + r1 * 0.4));
	if (strata > 0.0) {
		float y = wpos.y + (m2 - 0.5) * 6.0 + (d1 - 0.5) * 1.5;
		float band = sin(y * 0.9) * 0.5 + 0.5;
		float band2 = sin(y * 2.7 + 1.3) * 0.5 + 0.5;
		rock *= mix(1.0, 0.78 + 0.32 * band + 0.12 * band2, strata);
		rock = mix(rock, rock * vec3(1.12, 0.92, 0.8), strata * smoothstep(0.55, 0.9, band));
	}
	// stepped shelves: each ledge has a pale sunlit lip and a darker recess below it
	float shelf_h = 0.0;
	if (shelves > 0.0) {
		float sy = wpos.y * 0.42 + (m2 - 0.5) * 2.2 + (r1 - 0.5) * 0.8;
		float sf = fract(sy);
		float lip = smoothstep(0.78, 0.96, sf);
		float recess = 1.0 - smoothstep(0.0, 0.22, sf);
		rock *= mix(1.0, 1.0 + lip * 0.16 - recess * 0.2, shelves);
		shelf_h = sf * shelves;
	}
	rock *= 0.93 + 0.14 * r3;
	// broad hue drift across rock faces (rusty / ochre / dusky patches)
	rock = mix(rock, rock_c, rock_var * smoothstep(0.3, 0.75, m2 * 0.7 + r1 * 0.3));
	// pale dust gathering on flat ground, a little more of it far away
	float flat_g = smoothstep(0.82, 0.97, slope_y);
	float far = smoothstep(60.0, 380.0, dist);
	float dw = smoothstep(0.42, 0.72, m1 * 0.5 + m2 * 0.3 + d1 * 0.2) * flat_g * dust_amount * (0.55 + 0.45 * far);
	base = mix(base, dust_color, dw);
	vec3 c = mix(base, rock, rockw);
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(lum), mute);

	// ---- snow: cooler in shade, glints
	float glint = 0.0;
	if (snow > 0.0) {
		float g = nz(p * 4.1 + VIEW.xz * 0.15) * nz(p * 3.3 - VIEW.xz * 0.2);
		glint = smoothstep(0.5, 0.56, g) * near * snow * (1.0 - rockw);
	}

	// perturbed normal (stronger on rock)
	float bs = bump * (0.9 + rockw * 1.2) * (0.35 + 0.65 * near) * mix(0.25, 1.0, smoothstep(0.5, 0.85, slope_y));
	vec3 pn = normalize(n + vec3(h0 - hx, 0.0, h0 - hz) / e * bs * 0.035);
	// ledge lips tip the normal up so their tops catch the sun; ripples get a derivative bump
	pn = normalize(pn + vec3(0.0, 0.35, 0.0) * shelf_h * rockw * (0.4 + 0.6 * near));
	if (rip_k > 0.003) {
		pn = normalize(pn + vec3(0.83, 0.0, 0.56) * cos(dot(p, vec2(0.83, 0.56)) * 5.5 + (d1 - 0.5) * 9.0 + (d2 - 0.5) * 2.0) * 0.08 * rip_k);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(pn, 0.0)).xyz);

	ALBEDO = c;
	ROUGHNESS = mix(mix(0.92, 0.72, snow), 0.84, rockw);
	SPECULAR = mix(0.25, 0.4, snow);
	EMISSION = vec3(1.0, 1.0, 1.1) * glint * .52;
	// cheap cavity darkening in crevices
	AO = mix(1.0, 0.6 + 0.4 * smoothstep(0.5, 1.1, h0), 0.6);
	AO_LIGHT_AFFECT = 0.25;

	// ---- verge ground cover: grass blades, flowers (vertex colour) and pebbles (UV.y = 1)
	if (UV.x > 1.5) {
		float t = clamp(UV.x - 2.0, 0.0, 1.0);
		bool stone = UV.y > 0.5;
		vec3 bc = COLOR.rgb * mix(tint_cool, tint_warm, smoothstep(0.28, 0.72, m1));
		if (!stone) {
			bc *= mix(0.62, 1.1, t);
		}
		bc = mix(bc, vec3(dot(bc, vec3(0.3, 0.55, 0.15))), mute);
		ALBEDO = bc;
		vec3 bn = stone ? normalize(wnrm) : normalize(mix(normalize(wnrm), vec3(0.0, 1.0, 0.0), 0.5));
		NORMAL = normalize((VIEW_MATRIX * vec4(bn, 0.0)).xyz);
		ROUGHNESS = 0.82;
		SPECULAR = 0.25;
		EMISSION = COLOR.a < 0.99 ? bc * 2.5 * t : vec3(0.0);
		AO = stone ? 0.9 : mix(0.55, 1.0, t);
		AO_LIGHT_AFFECT = 0.3;
	}
	// Powder in hollows picks up blue light, sunlit ridges stay warm.
	float pocket = clamp(.54+.94*(.5-d1)+.66*(.48-m2),0.,1.);
	ALBEDO *= mix(vec3(1.),vec3(.65,.79,.96),snow*pocket*(1.-rockw));
	ALBEDO *= passing_cloud(noise_tex,wpos.xz,TIME);
}
