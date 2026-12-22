// Coloured alloy shell with a travelling softbox reflection on the canopy.
shader_type spatial;
render_mode specular_schlick_ggx;

void fragment() {
	vec3 paint = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		paint = pow(paint, vec3(.45455));
	}
	float nv = clamp(dot(NORMAL, VIEW), 0., 1.);
	float strip = 1. - smoothstep(.01, .25, abs(reflect(-VIEW, NORMAL).y - .36));
	float edge = pow(1. - nv, 3.);
	float brass = step(.67, paint.r) * (1. - step(.17, paint.b)) * step(.21, paint.g);
	ALBEDO = paint * (OUTPUT_IS_SRGB ? .71 : .87);
	ROUGHNESS = mix(.29, .2, brass);
	METALLIC = brass * .54;
	SPECULAR = .22;
	CLEARCOAT = .14;
	CLEARCOAT_ROUGHNESS = .25;
	EMISSION = paint * (.16 + .27*brass) + vec3(.48,.75,1.) * (.18*edge + .094*strip);
}
