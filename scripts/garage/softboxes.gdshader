shader_type sky;
// Static studio reflection map. Rectangular softboxes give lacquer and chrome
// long highlights as the vehicle turns, without live reflection probes.
float softbox(vec2 p, vec2 size) {
	vec2 d = smoothstep(size - vec2(.04), size + vec2(.04), abs(p));
	return (1.0 - d.x) * (1.0 - d.y);
}
void sky() {
	vec3 v = EYEDIR;
	vec2 overhead = v.xz / max(v.y, .001);
	vec2 side = v.zy / max(abs(v.x), .001);
	vec3 col = mix(vec3(.046,.052,.075), vec3(.26,.32,.48), smoothstep(-.28, .5, v.y));
	col += vec3(3.8,4.0,4.6) * softbox(vec2(abs(overhead.x)-.63, overhead.y), vec2(.17,1.1)) * step(0.,v.y);
	col += vec3(3.4,3.05,2.8) * softbox(side - vec2(.56,.55), vec2(.52,.14));
	col += vec3(1.6,2.2,4.6) * softbox(side - vec2(-.91,.65), vec2(.1,.65));
	COLOR = col;
}
