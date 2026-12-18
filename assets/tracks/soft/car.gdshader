shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
void fragment() {
	float lit = 1.0-COLOR.a;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(.32,.2,lit);
	EMISSION = COLOR.rgb*lit*.88;
}
