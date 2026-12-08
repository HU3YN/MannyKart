// Distant mountain / mesa / skyline rings. They sit far outside the play area, so
// instead of engine fog (which would wash them to a flat colour) they get their own
// aerial perspective: colour fades toward a haze colour with distance and height.
shader_type spatial;
render_mode diffuse_burley, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 haze_color : source_color = vec3(0.72, 0.82, 0.98);
uniform float haze_start = 300.0;
uniform float haze_end = 2600.0;
uniform float haze_max = 0.78;
uniform vec3 rock_a : source_color = vec3(0.5, 0.48, 0.5);
uniform vec3 rock_b : source_color = vec3(0.4, 0.38, 0.42);
uniform float strata = 0.0;
uniform float rock_amount = 1.0;
uniform float base_haze = 0.25;    // extra dust / mist that pools around the foot of far land
uniform float base_height = 120.0; // height over which that pooled haze thins out
uniform float windows = 0.0;       // lit window grid for skyline towers
uniform vec3 window_a : source_color = vec3(1.0, 0.85, 0.5);
uniform vec3 window_b : source_color = vec3(0.3, 0.9, 1.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float n1 = nz(p * 0.004);
	float n2 = nz(p * 0.02 + vec2(wpos.y * 0.01));
	vec3 c = COLOR.rgb * (0.85 + 0.3 * n1);
	float rockw = (1.0 - smoothstep(0.55, 0.8, wnrm.y + (n2 - 0.5) * 0.3)) * rock_amount;
	vec3 rock = mix(rock_b, rock_a, n2);
	if (strata > 0.0) {
		float y = wpos.y + (n1 - 0.5) * 20.0;
		rock *= mix(1.0, 0.8 + 0.3 * (sin(y * 0.35) * 0.5 + 0.5), strata);
	}
	c = mix(c, rock, rockw);

	vec3 em = vec3(0.0);
	if (windows > 0.0) {
		// UV is (around, up) in metres for the tower faces
		vec2 w = UV / vec2(4.0, 5.0);
		vec2 cell = floor(w);
		vec2 f = fract(w);
		float lit = step(0.55, hash(cell + floor(wpos.xz * 0.01)));
		float pane = step(0.25, f.x) * step(f.x, 0.75) * step(0.3, f.y) * step(f.y, 0.75);
		vec3 wc = mix(window_a, window_b, step(0.5, hash(cell * 1.7)));
		em = wc * pane * lit * windows * (0.6 + 0.8 * hash(cell * 3.1));
		c *= 0.6;
	}

	// aerial perspective: distance haze, thickest low down where dust / mist pools,
	// so the feet of far ranges melt into the sky while sunlit tops still read
	float dh = smoothstep(haze_start, haze_end, dist);
	float low = 1.0 - smoothstep(0.0, base_height, wpos.y);
	float hz = dh * haze_max;
	hz = hz + (1.0 - hz) * low * base_haze * smoothstep(haze_start * 0.5, haze_end * 0.6, dist);
	hz *= 1.0 - smoothstep(base_height, base_height * 3.5, wpos.y) * 0.18;
	hz = clamp(hz, 0.0, 0.985);
	// low contrast with distance: flatten toward the mean before the haze blend
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(lum), dh * 0.55);
	ALBEDO = c * (1.0 - hz);
	EMISSION = haze_color * hz * 0.95 + em * (1.0 - hz * 0.6);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
