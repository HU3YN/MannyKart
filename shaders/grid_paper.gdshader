// One batch of opaque two-sided paper. Motion is paused with the race.
shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
uniform float clock;
uniform bool launch;

void vertex() {
	float id = float(INSTANCE_ID);
	float a = fract(id * .618034);
	float b = fract(id * .414213);
	float side = mod(id,2.) * 2. - 1.;
	float t = max(0.,clock - b * .29);
	float angle = t*(4.+a*8.) + id;
	float tilt = t*(5.+b*6.) + id*.7;
	float rise = launch ? (10. + 3.*a)*t - 5.6*t*t : 3.9 + 3.*a - t*1.43;
	float visible = launch ? smoothstep(.0,.09,t)*(1.-smoothstep(1.48,2.15,t)) : 1.-smoothstep(3.28,4.45,t);
	vec3 r = vec3(cos(angle), sin(angle), 0.);
	vec3 u = vec3(-sin(angle)*cos(tilt), cos(angle)*cos(tilt), sin(tilt));
	float inward = launch ? t*(1.4+a) : 1.1*t;
	vec3 offset = vec3(.51*sin(angle*.56) - side*inward, rise, t*1.5+.46*cos(tilt*.65));
	// Shrink pieces passing near the lens rather than covering the driver.
	visible *= smoothstep(2.6, 5.2, -(MODELVIEW_MATRIX * vec4(offset, 1.)).z);
	VERTEX = offset + (r*VERTEX.x + u*VERTEX.y) * visible;
	COLOR.rgb *= .84 + .16 * sin(tilt);
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2))*1.34;
}
