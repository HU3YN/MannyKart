// Swaying grass tufts / flowers drawn with MultiMesh. Vertex colour (times the instance
// colour) holds the tint, UV.y is 0 at the root and 1 at the tip.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float sway = 0.18;
uniform float emission = 0.0;
uniform float dry_tips = 0.35;   // some tufts fade to straw at the tips (round 8)

varying float vary;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vary = fract(sin(dot(w.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float gust = 0.7 + 0.3 * sin(TIME * 0.6 + w.x * 0.02 + w.z * 0.015);
	float s = sin(TIME * 1.8 + w.x * 0.3 + w.z * 0.2) * sway * UV.y * UV.y * gust;
	VERTEX.x += s;
	VERTEX.z += s * 0.6;
	// blades bend toward the ground normal so lighting matches the terrain
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
}

void fragment() {
	vec3 c = COLOR.rgb * mix(0.55, 1.15, UV.y);
	// several greens per patch, and a few tufts drying out toward the tips
	c *= mix(vec3(0.92, 1.0, 0.94), vec3(1.06, 1.0, 0.86), vary);
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	vec3 straw = vec3(lum * 1.15, lum * 1.05, lum * 0.7);
	c = mix(c, straw, smoothstep(0.55, 1.0, UV.y) * step(0.68, vary) * dry_tips);
	ALBEDO = c;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = c * 0.5;
	EMISSION = c * emission * mix(0.3, 1.0, UV.y);
}
