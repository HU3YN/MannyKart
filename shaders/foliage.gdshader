// Trees, palms, bushes and cacti drawn with MultiMesh. Vertex colour = base tint
// (multiplied by the per-instance colour), VERTEX.y drives wind sway so trunks stay
// planted while canopies move. Faked sky/ground lighting gives canopies a rounder look.
shader_type spatial;
render_mode diffuse_burley, cull_disabled;

uniform float sway = 0.06;          // metres of sway per metre above sway_start
uniform float sway_start = 1.5;
uniform float sway_speed = 1.3;
uniform float translucency = 0.35;
uniform float roughness = 0.82;
uniform vec3 top_tint : source_color = vec3(1.12, 1.1, 0.92);
uniform vec3 bottom_tint : source_color = vec3(0.62, 0.7, 0.78);
uniform float emission = 0.0;      // night-time self glow for crystals / neon plants
uniform float leafy = 1.0;         // leaf-clump detail strength
#include "res://shaders/cloud_shadow.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float mute = 0.0;          // desaturate toward grey so the racers stay the brightest thing
uniform vec3 vary_a = vec3(1.0);   // macro tint drift between neighbouring groves
uniform vec3 vary_b = vec3(1.0);

varying float vy;
varying vec3 wnrm;
varying vec3 lpos;
varying float grove;
varying vec2 stand_xz;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	stand_xz = o.xz;
	grove = textureLod(noise_tex, o.xz * 0.0035 + vec2(0.21, 0.63), 0.0).r;
	float scale = length(MODEL_MATRIX[1].xyz);
	float hgt = max(VERTEX.y - sway_start, 0.0);
	float ph = o.x * 0.13 + o.z * 0.09;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + o.x * 0.01);
	float s = (sin(TIME * sway_speed + ph) + 0.35 * sin(TIME * sway_speed * 2.7 + ph * 1.7)) * sway * hgt * gust;
	// leaf flutter on the outer canopy
	float flutter = sin(TIME * 6.0 + VERTEX.x * 3.0 + VERTEX.z * 2.0 + ph) * 0.03 * hgt * sway * 8.0 * step(sway_start, VERTEX.y);
	VERTEX.x += s + flutter;
	VERTEX.z += s * 0.55 - flutter * 0.5;
	vy = VERTEX.y;
	lpos = VERTEX + (MODEL_MATRIX[3].xyz) * 0.37;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = COLOR.rgb;
	c *= mix(vary_a, vary_b, smoothstep(0.3, 0.7, grove));
	c = mix(c, vec3(dot(c, vec3(0.3, 0.55, 0.15))), mute);
	// hemispheric tint: sunlit tops warmer, undersides cooler and darker
	float up = wnrm.y * 0.5 + 0.5;
	c *= mix(bottom_tint, top_tint, smoothstep(0.1, 0.95, up));
	// leaf clumps: triplanar-ish noise in object space, darker in the gaps between clumps
	vec3 an = abs(wnrm);
	float l1 = texture(noise_tex, lpos.xz * 0.55).r * an.y + texture(noise_tex, lpos.xy * 0.55).r * an.z + texture(noise_tex, lpos.zy * 0.55).r * an.x;
	float l2 = texture(noise_tex, lpos.xz * 2.1 + lpos.y * 0.3).r;
	float clumps = smoothstep(0.32, 0.62, l1 / max(an.x + an.y + an.z, 0.001));
	c *= mix(1.0, 0.7 + 0.42 * clumps + 0.12 * (l2 - 0.5), leafy);
	// rim of light around the silhouette
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	c += c * rim * 0.25 * leafy;
	// Break up smooth canopy normals without introducing a cutout pass.
	float leaf = clamp(leafy,0.,1.)*(1.-smoothstep(42.,128.,length(VERTEX)));
	vec3 fold = vec3(l1-.66,l2-.5,clumps-.5);
	fold -= wnrm*dot(fold,wnrm);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*fold*.41*leaf);
	c *= mix(vec3(.72,.8,.91),vec3(1.15,1.08,.94),clumps)*leaf + vec3(1.-leaf);
	ALBEDO = c*passing_cloud(noise_tex,stand_xz,TIME);
	ROUGHNESS = roughness;
	SPECULAR = 0.35;
	BACKLIGHT = c * translucency;
	EMISSION = c * emission;
}
