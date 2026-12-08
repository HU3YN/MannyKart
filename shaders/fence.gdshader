// Catch fence mesh: UV in metres (along, up). Draws a diamond wire grid and discards
// the holes, with a coloured windscreen band along the bottom.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec3 wire_color : source_color = vec3(0.75, 0.78, 0.82);
uniform vec3 band_color : source_color = vec3(0.1, 0.55, 0.95);
uniform float band_height = 1.1;

void fragment() {
	vec2 uv = UV;
	float dist = length(VERTEX);
	vec2 d = vec2(uv.x + uv.y, uv.x - uv.y) / 0.32;
	vec2 f = abs(fract(d) - 0.5);
	float wire_w = 0.06 + smoothstep(10.0, 80.0, dist) * 0.1;   // thicker far away to avoid shimmer
	float wire = step(0.5 - wire_w, max(f.x, f.y));
	float band = step(uv.y, band_height) * step(0.15, uv.y);
	float rail = step(abs(uv.y - band_height - 0.05), 0.05) + step(abs(uv.y - 3.15), 0.06);
	if (wire < 0.5 && band < 0.5 && rail < 0.5) {
		discard;
	}
	vec3 c = wire_color;
	float near = 1.0 - smoothstep(4.0, 15.0, dist);
	if (band > 0.5) {
		// stripes on the windscreen: woven vinyl mesh, dusty toward the ground
		c = mix(band_color, vec3(0.93, 0.92, 0.9), step(0.5, fract(uv.x / 6.0)) * 0.8);
		vec2 wv = abs(fract(uv * vec2(28.0, 28.0)) - 0.5);
		float weave = (wv.x + wv.y) * near;
		c *= 0.94 + 0.1 * weave;
		c = mix(c, c * vec3(0.86, 0.82, 0.76), (1.0 - smoothstep(0.15, 0.7, uv.y)) * 0.6);
	} else {
		// galvanised steel: slight mottling along the wire
		c *= 0.9 + 0.2 * fract(sin(floor(uv.x * 3.0 + uv.y * 2.0) * 12.9898) * 43758.5453);
	}
	ALBEDO = c;
	// galvanised wire and rails: metal with a sharp narrow glint; the windscreen is matte vinyl
	METALLIC = band > 0.5 ? 0.0 : 0.75;
	ROUGHNESS = band > 0.5 ? 0.78 : 0.3;
	SPECULAR = band > 0.5 ? 0.3 : 0.5;
}
