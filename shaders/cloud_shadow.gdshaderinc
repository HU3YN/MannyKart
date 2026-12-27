// Shared, world-anchored penumbra. A 410 metre repeat hides the joins on
// long banked corners. Use the terrain noise that the builder already owns.
vec3 passing_cloud(sampler2D field, vec2 xz, float time) {
	vec2 uv_cloud = (xz + vec2(1.42,.57)*time)/410.;
	float cloud = texture(field,uv_cloud).r;
	float penumbra = smoothstep(.46,.73,cloud);
	return vec3(1.) - vec3(.207,.15,.081)*penumbra;
}
