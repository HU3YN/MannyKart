// Equal-area cylindrical projection, matching bake_reflections.gd.
// Keep the two poles clear of vertical wrap on the coarsest mip.
uniform sampler2D horizon_map : source_color, filter_linear_mipmap, repeat_enable;
vec3 horizon_sample(vec3 ray, float lod) {
	float bearing = atan(ray.x, abs(ray.z) < .00001 ? .00001 : ray.z) / TAU;
	// At the zenith every bearing must converge. Limit vertical wrap
	// to half a texel of the next mip, then fade the polar singularity.
	float pad = exp2(ceil(lod)) / 768.;
	float height = clamp(.5 - .5 * ray.y, pad, 1.-pad);
	return textureLod(horizon_map, vec2(bearing, height), lod).rgb;
}
