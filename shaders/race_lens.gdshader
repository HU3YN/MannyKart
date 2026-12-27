shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D distance_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform float night = 0.;
uniform bool fine = false;
uniform float travel = 0.;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

float metres(vec2 uv, mat4 inv) {
	float z = textureLod(distance_map,uv,0.).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z*2.-1.;
	#endif
	return 1./max(.0001,inv[2].w*z+inv[3].w);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float z = metres(uv,INV_PROJECTION_MATRIX);
	// Focal range grows with the field of view. Keep turns, other drivers
	// and pickups readable at race speed. Long portrait lenses isolate faces.
	float portrait = smoothstep(1.65,2.74,PROJECTION_MATRIX[1].y);
	float far_field = smoothstep(mix(31.,6.4,portrait),mix(142.,25.,portrait),z);
	float lod = far_field * mix(.91,1.68,portrait) * clamp(VIEWPORT_SIZE.y/820.,.72,1.28);
	vec3 col = textureLod(scene,uv,lod).rgb;
	// A short exposure on passing scenery and tarmac. Mask the kart,
	// the sightline down the road, the sky and distant landmarks.
	vec2 ray = uv-vec2(.5,.396);
	float edge = smoothstep(.285,.48,abs(ray.x)) + smoothstep(.44,.62,ray.y);
	float shutter = min(1.,edge)*(1.-smoothstep(11.,52.,z));
	if (travel < 0.) shutter *= smoothstep(3.9,5.6,z);
	if (shutter>0. && abs(travel)>.01) {
		vec2 step_uv = ray*travel*shutter*.012;
		vec3 trail = textureLod(scene,uv+step_uv,.55).rgb
			+textureLod(scene,uv-step_uv,.55).rgb;
		col = mix(col,trail*.5,.63*shutter*abs(travel));
	}
	if (!OUTPUT_IS_SRGB) {
		col = sqrt(max(vec3(0.),col));
	}
	// Shallow creases under trim and at wheel contact. Ignore depth steps
	// across silhouettes. Skip the extra taps beyond the immediate foreground.
	if (fine && z < 13.) {
		vec2 delta = vec2(.014,.014)*PROJECTION_MATRIX[1].y*VIEWPORT_SIZE.y/VIEWPORT_SIZE/z;
		vec4 dz = z-vec4(metres(uv+vec2(delta.x,0.),INV_PROJECTION_MATRIX),
			metres(uv-vec2(delta.x,0.),INV_PROJECTION_MATRIX),
			metres(uv+vec2(0.,delta.y),INV_PROJECTION_MATRIX),
			metres(uv-vec2(0.,delta.y),INV_PROJECTION_MATRIX));
		vec4 shade = smoothstep(vec4(.018),vec4(.064),dz)*(1.-smoothstep(vec4(.079),vec4(.28),dz));
		col *= 1.-dot(shade,vec4(.058))*(1.-smoothstep(7.,13.,z));
	}
	float luma = dot(col,vec3(.23,.68,.09));
	float day = 1.-night;
	float sun = smoothstep(.13,.83,luma);
	vec3 warm = mix(vec3(1.025,.985,1.023),vec3(1.075,1.012,.952),sun);
	col *= mix(vec3(.997,1.012,1.018),warm,day);
	col = mix(vec3(luma),col,.946);
	// A soft toe keeps detail in dark rubber. Roll specular peaks into cream.
	col += vec3(.022,.017,.022)*(1.-sun);
	vec3 over = max(vec3(0.),col-.79);
	col -= over*over/(over+.43);
	vec3 haze = mix(vec3(.32,.35,.63),vec3(.87,.754,.698),day);
	col = mix(col,haze,far_field*(.044+.035*portrait));
	vec2 axis = uv-.5;
	col *= 1.-.094*smoothstep(.125,.55,dot(axis,axis));
	ALBEDO = OUTPUT_IS_SRGB ? col : col*col;
	ALPHA = 1.;
}
