shader_type spatial;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	float chin = local.y + .46 - .31*smoothstep(.43,.79,local.x) + .10*smoothstep(.79,.99,local.x);
	float seam = smoothstep(-.008,.008,chin);
	float smile = smoothstep(.73,.78,local.x)*(1.-smoothstep(.008,.038,abs(chin)));
	vec3 coast = mix(vec3(.95,.87,.68),vec3(.08,.28,.91),seam);
	ALBEDO = mix(coast,vec3(.021,.035,.1),smile);
	// The diamonds follow the curvature of both sides without floating decals.
	float along = (local.x*40.+17.)/7.;
	float edge = abs(fract(along+.5)-.5)*7. + abs(local.y*17.8-4.);
	float mark = (1.-smoothstep(1.44,1.66,edge))*step(-.5,along)*step(along,3.5);
	ALBEDO = mix(ALBEDO,vec3(.3,.87,1.),mark);
	EMISSION = vec3(.14,.46,.66)*mark;
	ROUGHNESS = .39;
}
