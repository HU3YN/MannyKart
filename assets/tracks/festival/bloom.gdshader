shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// One camera-facing streak per spark. A launch is followed by two rings of
// light that slow under drag, fall, and fade before the next shell.
uniform float phase;
uniform vec3 tint : source_color;
uniform float period = 4.0;

void vertex() {
	float t = mod(TIME + phase, period);
	float age = max(0., t - .64);
	float az = INSTANCE_CUSTOM.r * 6.2831853;
	float h = INSTANCE_CUSTOM.g * 2. - 1.;
	float radius = sqrt(max(0., 1. - h*h));
	float speed = INSTANCE_CUSTOM.b;
	vec3 dir = vec3(cos(az)*radius,h,sin(az)*radius);
	float trail = mix(.13,.38,INSTANCE_CUSTOM.a);
	float dt = max(0.,age - trail*UV.y);
	vec3 spark = dir * speed * (1. - exp(-1.85*dt)) * 44.;
	spark.y -= 8.2*dt*dt;
	float fade = 1. - smoothstep(.67,1.42+.6*INSTANCE_CUSTOM.a,age);
	if (t < .64) {
		spark = vec3(0., (t-.64)*89. - UV.y*10., 0.);
		fade = step(.99,INSTANCE_CUSTOM.r);
	}
	vec3 view = (MODELVIEW_MATRIX*vec4(spark,1.)).xyz;
	vec3 velocity = dir * speed * 81.4*exp(-1.85*dt);
	velocity.y -= 16.4*dt;
	vec2 v = (MODELVIEW_MATRIX*vec4(t<.64 ? vec3(0.,1.,0.) : velocity,0.)).xy;
	vec2 normal = normalize(vec2(-v.y,v.x)+.0001);
	view.xy += normal*(UV.x-.5)*mix(1.46,.34,UV.y)*fade;
	POSITION = PROJECTION_MATRIX*vec4(view,1.);
	COLOR = vec4(mix(tint,vec3(1.,.94,.66),step(.85,INSTANCE_CUSTOM.a)),fade);
}

void fragment() {
	// MSAA can sample the pixel centre outside a subpixel spark ribbon.
	// Bound the extrapolated UVs before the power and additive blend.
	vec2 uv = clamp(UV, vec2(0.), vec2(1.));
	float core = 1.-abs(uv.x*2.-1.);
	ALBEDO = COLOR.rgb*3.2 + vec3(pow(core,6.)*.36);
	ALPHA = clamp(COLOR.a, 0., 1.)*core*(1.-uv.y);
}
