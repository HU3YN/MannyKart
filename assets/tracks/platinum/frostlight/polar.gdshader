// Cold twilight. Only the sky and its reflection map are baked.
shader_type sky;
float hash(vec3 p){
	p = fract(p * vec3(.1031,.11369,.13787));
	p += dot(p,p.yxz+19.19);
	return fract((p.x+p.y)*p.z);
}
void sky(){
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 skycol = mix(vec3(.39,.21,.39),vec3(.048,.08,.24),smoothstep(-.04,.21,y));
	skycol = mix(skycol,vec3(.004,.009,.054),smoothstep(.12,.59,y));
	skycol = mix(skycol,vec3(.09,.15,.26),smoothstep(.0,.23,-y));
	vec3 cell = d*271.;
	float h = hash(floor(cell));
	float star = smoothstep(.971,1.,h)*(1.-smoothstep(.01,.28,length(fract(cell)-.5)));
	skycol += mix(vec3(.7,.89,1.),vec3(1.,.85,.55),fract(h*73.2))*star*3.7*smoothstep(.045,.19,y);
	// Pearl moon and two soft diffraction halos over the glacier.
	vec3 moon = normalize(vec3(.55,.41,-1.));
	float r = distance(moon,d);
	skycol += vec3(.48,.78,1.)*(.24*exp(-r*9.)+.52*exp(-r*25.));
	skycol += vec3(1.6,1.72,1.96)*(1.-smoothstep(.054,.057,r));
	COLOR = skycol;
}
