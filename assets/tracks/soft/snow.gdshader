shader_type spatial;
render_mode diffuse_burley;
uniform float snow_line;
uniform float ripple;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	float y = local.y + ripple*(sin(local.x*10.0+local.z*6.0) + .51*sin(local.z*17.0-local.x*7.0));
	float powder = smoothstep(snow_line-.005,snow_line+.005,y);
	vec3 base = COLOR.rgb*(.7+.34*smoothstep(-.51,snow_line,local.y));
	vec3 snow = mix(vec3(.62,.8,.97),vec3(.98,.995,1.),smoothstep(snow_line,.46,local.y));
	ALBEDO = mix(base,snow,powder);
	ROUGHNESS = .82;
}
