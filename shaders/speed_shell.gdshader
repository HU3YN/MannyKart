// Boost wind: thin dashes streaming back along an open tube around the kart.
// Mostly visible at the tube's silhouette so the road ahead stays clear.
// Tube axis is local +Y (rotated to point backward from script).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float amount = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.4, 1.0);
uniform float height = 3.6;

varying float along;
varying float ang;

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	along = clamp(VERTEX.y / height + 0.5, 0.0, 1.0); // 0 at the front, 1 at the back
	ang = atan(VERTEX.z, VERTEX.x);
}

void fragment() {
	float lanes = 26.0;
	float u = ang / 6.2831853 * lanes;
	float id = floor(u);
	float rnd = hash(id + 3.0);
	float lane = fract(u);
	float aa = fwidth(u) * 1.2;
	float thin = smoothstep(0.37 - aa, 0.37 + aa, lane) * (1.0 - smoothstep(0.63 - aa, 0.63 + aa, lane));
	float flow = fract(along * 0.6 - TIME * (1.8 + rnd * 1.4) + rnd * 7.0);
	float dash = smoothstep(0.0, 0.05, flow) * (1.0 - smoothstep(0.3, 0.55, flow));
	float keep = step(0.3, hash(id + 11.0));
	float ends = smoothstep(0.0, 0.2, along) * (1.0 - smoothstep(0.65, 1.0, along));
	float side = 1.0 - abs(dot(NORMAL, VIEW));
	side = smoothstep(0.2, 0.7, side);
	ALBEDO = mix(vec3(1.0), tint.rgb, 0.45);
	ALPHA = clamp(thin * dash * keep * ends * side * amount * 0.9, 0.0, 1.0);
}
