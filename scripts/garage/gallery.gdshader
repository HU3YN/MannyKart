shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 light_tone : source_color;
uniform vec3 edge_tone : source_color;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	// Curved, perforated wall with recessed light bars and a low grazing wash.
	float h = local.y + 3.0;
	float x = local.x;
	float flank = abs(x - h * .44 + 1.2);
	float edge = abs(flank - 5.1);
	float fade = 1. - smoothstep(4.0, 8.0, h);
	float hole = smoothstep(.25,.40,length(fract(vec2(x,h)*12.)-.5));
	float grain = mix(.82,1.,hole);
	vec3 col = vec3(.005,.006,.016) + light_tone * (.032 + .26 * exp(-.74 * h)) * fade;
	col += light_tone * .12 * exp(-.043*x*x - .27*(h-2.2)*(h-2.2));
	col *= mix(1.,grain,smoothstep(1.0,3.5,flank));
	col += edge_tone * .09 * exp(-1.45*edge);
	for (int i=0; i<3; i++) {
		float d = abs(flank - 5.1 - float(i)*.36);
		float width = i == 0 ? .065 : .028;
		col *= .6 + .4*smoothstep(.11,.135,d);
		col += edge_tone*(.14*exp(-9.*d) + (1.-smoothstep(width,width+.016,d))*(i == 0 ? 2.4 : .86));
	}
	col += light_tone * (.85*exp(-85.*abs(h-.16))+.29*exp(-3.*h));
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(col,vec3(0.)),vec3(.55)) : col;
}
