// World-space light on the receiver, not a screen-space overlay. Three rolling
// wave fronts form a gently broken lattice that softens as it recedes.
float caustics(vec2 pos, float t) {
	vec3 w = vec3(pos * .77, t * .47);
	mat3 warp = mat3(vec3(-2.,-1.,2.),vec3(3.,-2.,1.),vec3(1.,2.,2.));
	w = warp*w*.51;
	float d = length(fract(w)-.5);
	w = warp*w*.42;
	d = min(d,length(fract(w)-.5));
	w = warp*w*.34;
	d = min(d,length(fract(w)-.5));
	return smoothstep(.41,.66,d);
}
