// Prize gem: clean flat facets, each a clear candy colour that slowly shifts,
// with a bright rim on the silhouette so it holds its shape at any angle
// and pops against the road beneath it.
shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

uniform float glow = 1.0;

void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = 1.0 - nv;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// one hue per facet (the mesh is flat shaded), stepped so facets stay distinct
	float h = fract(floor(dot(wn, vec3(0.3, 0.5, 0.2)) * 3.0 + 3.0) / 6.0 + TIME * 0.08);
	vec3 hue = 0.55 + 0.45 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67)));
	vec3 facet = mix(vec3(0.95, 0.97, 1.0), hue, 0.8);
	// facets facing the sky catch more light, the lower ones sit in shade
	facet *= 0.8 + 0.3 * clamp(wn.y, 0.0, 1.0);
	float rim = smoothstep(0.55, 0.75, fres);
	// bright cut edges along each facet border (facet UVs: apex (0.5,0), base (0,1)-(1,1))
	float e = min(min(1.0 - UV.y, UV.x - (0.5 - 0.5 * UV.y)), (0.5 + 0.5 * UV.y) - UV.x);
	float edge = 1.0 - smoothstep(0.03, 0.03 + fwidth(e) * 1.5, e);
	rim = max(rim, edge);
	facet = mix(facet, vec3(1.0), edge * 0.8);
	ALBEDO = facet;
	ROUGHNESS = 0.12;
	METALLIC = 0.15;
	SPECULAR = 0.8;
	ALPHA = 0.82 + rim * 0.18;
	EMISSION = (hue * 0.18 + vec3(1.0, 0.97, 0.9) * rim * 0.9) * glow;
}
