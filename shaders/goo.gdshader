// Wobbly goo blob: rich saturated jelly with a soft satin sheen (not mirror
// glossy), lighter where it thins at the edges, and a gentle glow at the rim.
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 color : source_color = vec3(0.55, 0.2, 0.85);

void vertex() {
	VERTEX += NORMAL * sin(TIME * 6.0 + VERTEX.x * 9.0 + VERTEX.z * 7.0) * 0.04;
}

void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - nv, 2.5);
	// thin edges look lighter and a touch pinker, like light passing through jelly
	vec3 thin = mix(color, vec3(0.95, 0.55, 1.0), 0.45);
	ALBEDO = mix(color, thin, fres * 0.8);
	ROUGHNESS = 0.32;
	SPECULAR = 0.55;
	CLEARCOAT = 0.35;
	CLEARCOAT_ROUGHNESS = 0.3;
	EMISSION = thin * fres * 0.6 + color * 0.08;
}
