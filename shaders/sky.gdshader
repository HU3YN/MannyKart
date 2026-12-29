// Stylised sunny sky with a soft sun and painterly clouds. Static (no TIME) so
// the radiance map is only baked once.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.16, 0.42, 0.92);
uniform vec3 mid_color : source_color = vec3(0.42, 0.70, 1.0);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 ground_color : source_color = vec3(0.45, 0.62, 0.78);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.93, 0.78);
uniform float cloud_cover = 0.5;
uniform float stars = 0.0;
uniform bool cloud_paint = false;
uniform bool coast = false;
uniform sampler2D port : source_color, filter_linear_mipmap, repeat_enable;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 6; i++) {
		s += vnoise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return s;
}

float dens_edge(float c, float detail, float cover) {
	return clamp((c + detail * 0.12 - (1.0 - cover)) / 0.28, 0.0, 1.0);
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col;
	if (y >= 0.0) {
		col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, y));
		col = mix(col, top_color, smoothstep(0.2, 0.8, y));
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, 0.2, -y));
	}
	vec3 sun_dir = LIGHT0_DIRECTION;
	float sd = max(dot(d, sun_dir), 0.0);
	vec3 sun = sun_tint * (pow(sd, 1800.0) * 40.0 + pow(sd, 60.0) * 0.6 + pow(sd, 6.0) * 0.18);
	if (AT_CUBEMAP_PASS) {
		sun *= 0.25;
	}
	// clouds on a virtual plane
	if (coast) {
		// Overlap the two strips of open water. Keep the distant
		// shoreline continuous when the camera turns through north.
		float u = fract(-atan(d.x, d.z) * (3. / 6.2831853) + .843) * .953;
		float v = clamp(.787 - asin(clamp(y,-1.,1.)) * 1.5, .003, .997);
		float lod = AT_CUBEMAP_PASS ? 2. : 0.;
		vec3 vista = textureLod(port,vec2(u,v),lod).rgb;
		if (u < .047) {
			vec3 end = textureLod(port,vec2(u+.953,v),lod).rgb;
			vista = mix(end, vista, smoothstep(.002,.045,u));
		}
		// Reduce distant wave contrast toward the edge of the real ocean.
		// A narrow band of haze hides the join even from the glider.
		vec3 haze = vec3(.58,.749,.83);
		#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		haze *= haze;
		#endif
		// Retain depth in the coves. Warm the tops of the distant clouds
		// without adding light to the sea or clipping the lighthouse.
		float cloud = smoothstep(.18,.32,y)*smoothstep(.46,.86,vista.r);
		vista += (1.-vista)*vec3(.43,.19,.05)*cloud;
		vista = mix(vista,haze,.09+.91*smoothstep(.706,.879,v));
		// Let the lower hemisphere reflect warm tarmac into the wheels.
		float ground = AT_CUBEMAP_PASS ? 1. - smoothstep(-.32,.015,y) : 0.;
		col = mix(vista, col, max(ground,smoothstep(.40,.68,y)));
		sun *= .3;
	} else if (y > 0.0) {
		vec2 uv = d.xz / (y + 0.12) * 0.55;
		float c = fbm(uv * 1.3 + vec2(3.0, 1.0));
		float detail = fbm(uv * 5.0);
		float dens = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, c + detail * 0.12);
		dens *= smoothstep(0.0, 0.18, y);
		float shade = clamp((c - 0.45) * 2.2 + detail * 0.4, 0.0, 1.0);
		// sun-side lighting: sample the cloud field a step toward the sun; where it is
		// thinner there, this puff faces the light (bright cream), else soft blue shade
		vec2 sxz = normalize(LIGHT0_DIRECTION.xz + vec2(1e-4)) * 0.22;
		float c2 = fbm((uv + sxz) * 1.3 + vec2(3.0, 1.0));
		float lit = clamp(0.55 + (c - c2) * 3.0, 0.0, 1.0);
		vec3 cloud = mix(vec3(0.70, 0.78, 0.93), vec3(1.10, 1.06, 1.0), shade * 0.55 + lit * 0.45);
		// crisp bright puff edges against the blue
		cloud += vec3(0.06, 0.05, 0.03) * (1.0 - smoothstep(0.0, 0.35, dens_edge(c, detail, cloud_cover)));
		if (stars > 0.0) {
			// soft glowing night clouds, lit from below in violet and teal
			cloud = mix(vec3(0.09, 0.06, 0.24), vec3(0.40, 0.26, 0.62), shade) + vec3(0.04, 0.26, 0.34) * (1.0 - smoothstep(0.0, 0.3, y)) * shade;
		}
		cloud += sun_tint * pow(sd, 8.0) * 0.6;
		col = mix(col, cloud, dens * 0.95);
		sun *= 1.0 - dens * 0.9;
		if (cloud_paint && stars < .7) {
			// Sample only the upper cloud bank. Keep the land and horizon
			// unique to each course. Fade the overlap before the seam.
			float u = fract(atan(d.x,d.z) * (3./6.2831853)+.235)*.953;
			float v = clamp(.496-asin(clamp(y,0.,1.))*.97,.005,.44);
			float level = AT_CUBEMAP_PASS ? 2. : 0.;
			vec3 painted = textureLod(port,vec2(u,v),level).rgb;
			if (u < .047) {
				painted = mix(textureLod(port,vec2(u+.953,v),level).rgb,painted,smoothstep(.002,.045,u));
			}
			float reveal = smoothstep(.05,.175,y)*(1.-smoothstep(.405,.74,y));
			col = mix(col,painted*mix(vec3(1.),sun_tint,.26),reveal*.85*(1.-stars));
			sun *= 1.-.57*reveal;
		}
	}
	if (stars > 0.0 && y > 0.0) {
		vec3 sd3 = d * 420.0;
		vec3 cell = floor(sd3);
		vec3 f = fract(sd3) - 0.5;
		float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float star = step(0.985, h) * smoothstep(0.32, 0.0, length(f)) * (0.6 + 2.4 * fract(h * 91.7));
		vec3 sc = mix(vec3(0.7, 0.8, 1.0), vec3(1.0, 0.85, 0.7), fract(h * 13.1));
		// milky band
		float band = exp(-pow(dot(d, normalize(vec3(0.4, 0.5, -0.75))) * 3.2, 2.0)) * fbm(d.xz * 6.0 + d.y * 3.0);
		col += (sc * star * 3.0 + vec3(0.35, 0.25, 0.6) * band * 0.5) * stars * smoothstep(0.0, 0.15, y);
	}
	COLOR = col + sun;
}
