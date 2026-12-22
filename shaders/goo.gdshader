// Moving the whole drop by height keeps the eyes attached to the jelly.
// The base stays planted while the tall tip leans into the breeze.
shader_type spatial;
render_mode specular_schlick_ggx;
varying float height;

void vertex() {
	height = max(VERTEX.y, 0.);
	float phase = TIME * 4.2 + MODEL_MATRIX[3].x;
	VERTEX.x += sin(phase - height * 1.5) * height * height * .067;
	VERTEX.y *= 1. + .036 * sin(phase*1.5);
}

void fragment() {
	vec3 paint = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		paint = pow(paint, vec3(.45455));
	}
	float nv = clamp(dot(NORMAL, VIEW), 0., 1.);
	float rim = pow(1. - nv, 2.6);
	float jelly = smoothstep(.14, .48, paint.b - paint.g);
	float foot = smoothstep(0., .32, height);
	float streak = 1. - smoothstep(.045,.19,abs(reflect(-VIEW,NORMAL).y-.55));
	ALBEDO = paint * mix(.61,1.,foot);
	ROUGHNESS = .27;
	SPECULAR = .36;
	CLEARCOAT = .52;
	CLEARCOAT_ROUGHNESS = .29;
	EMISSION = paint * (.19 + .12*foot) + jelly * vec3(.64,.25,1.) * (.43*rim + .14*streak);
}
