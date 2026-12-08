// Prize-gem shards: clean, saturated candy facets coloured per particle. Each
// flat facet takes one tone (lit or shade), plus a thin bright glint on edges
// turned away from the camera, so the pieces read as crisp chips of the gem.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

void fragment() {
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float up = clamp(wn.y * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = COLOR.rgb * (0.78 + 0.22 * up);
	ROUGHNESS = 0.35;
	SPECULAR = 0.5;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = COLOR.rgb * 0.5 + vec3(1.0) * step(0.82, fres) * 0.35;
}
