// Linear data, not sRGB. The procedural road strips have no mesh tangents.
// Project a two-channel normal into the plane of the banked road in view space.
uniform sampler2D pavement : repeat_enable, filter_linear_mipmap;
void pavement_detail(vec2 meters, mat3 view_basis, float strength,
		inout vec3 n, inout float rough, out float cavity) {
	vec4 m = texture(pavement, meters * .395);
	vec2 slope = m.rg * 2. - 1.;
	vec3 offset = view_basis * vec3(slope.x, 0., slope.y);
	float blend = strength * smoothstep(.35,.8,abs(dot(n,view_basis[1])));
	n = normalize(n + (offset - n * dot(n, offset)) * (.48 * blend));
	rough = clamp(rough + (m.b - .75) * blend * .75, .05, 1.);
	cavity = mix(1., m.a, blend);
}
