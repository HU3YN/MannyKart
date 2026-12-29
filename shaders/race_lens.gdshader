shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D distance_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_axis = vec3(0.,1.,0.);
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
	float far_field = smoothstep(mix(13.,6.4,portrait),mix(79.,25.,portrait),z);
	float lod = far_field * mix(1.39,1.76,portrait) * clamp(VIEWPORT_SIZE.y/820.,.72,1.28);
	vec3 col = textureLod(scene,uv,lod).rgb;
	// On the laptop preset OpenGL has neither MSAA nor the engine FXAA
	// pass. Four rotated subpixel taps soften stair steps in the focus
	// range. Preserve fine coat texture and number plates at low contrast.
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (!fine && lod < .82) {
		vec2 a = vec2(.66,.29)/VIEWPORT_SIZE;
		vec2 b = vec2(-.29,.66)/VIEWPORT_SIZE;
		vec3 aa = .25*(textureLod(scene,uv+a,0.).rgb+textureLod(scene,uv-a,0.).rgb
				+textureLod(scene,uv+b,0.).rgb+textureLod(scene,uv-b,0.).rgb);
		float contrast = abs(dot(col-aa,vec3(.23,.68,.09)));
		float coverage = .21+.63*smoothstep(.016,.114,contrast);
		col = mix(col,aa,coverage*(1.-smoothstep(.17,.82,lod)));
	}
	#endif
	// A short exposure on passing scenery and tarmac. Mask the kart,
	// the sightline down the road, the sky and distant landmarks.
	vec2 ray = uv-vec2(.5,.396);
	float shoulder = smoothstep(.214,.45,abs(ray.x));
	float edge = shoulder + smoothstep(.40,.62,ray.y) * smoothstep(.18,.29,abs(ray.x));
	float shutter = min(1.,edge)*(1.-smoothstep(11.,52.,z));
	if (travel < 0.) shutter *= smoothstep(3.9,5.6,z);
	if (shutter>0. && abs(travel)>.01) {
		vec2 step_uv = ray*travel*shutter*.020;
		vec3 trail = textureLod(scene,uv+step_uv,.55+.8*shutter).rgb
			+textureLod(scene,uv-step_uv,.55+.8*shutter).rgb;
		// Integrate the middle of the streak, too. This keeps passing
		// flowers from splitting in two at the edges of the frame.
		vec3 body = textureLod(scene,uv,.3+1.4*shutter).rgb;
		col = mix(col,.5*body+.25*trail,shutter*min(1.,abs(travel)));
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
	// Screen colour has already received directional lighting. Separate
	// the skylight from the key and roll bright paint into a soft shoulder.
	float key = smoothstep(.17,.83,luma);
	vec3 shade = mix(vec3(.98,1.02,1.04),vec3(1.026,.988,.976),day);
	vec3 lit = mix(vec3(1.044,1.018,1.01),vec3(1.071,1.018,.964),day);
	col = mix(vec3(luma),col,.94-.043*day) * mix(shade,lit,key);
	col += mix(vec3(.024,.020,.032),vec3(.035,.024,.025),day)*(1.-key);
	// Broad halation around bright sunlit paint and foliage. Mip 3 is
	// already available for the long lens. Keep black levels on the road.
	vec3 surround = textureLod(scene,uv,3.).rgb;
	if (!OUTPUT_IS_SRGB) surround = sqrt(max(vec3(0.),surround));
	float halo = smoothstep(.59,.972,dot(surround,vec3(.24,.66,.10)));
	col += halo * vec3(1.,.76,.48)*day*(1.-key)*.115;
	vec3 over = max(vec3(0.),col-.755);
	col -= over*over/(over+.54);
	// Aerial perspective follows the sun bearing, even in reverse view.
	// Mask the foreground by metric depth, with a cooler falloff at night.
	vec2 ndc = uv*2.-1.;
	vec3 ray_ws = mat3(INV_VIEW_MATRIX)*normalize(vec3(ndc.x/PROJECTION_MATRIX[0].x,ndc.y/PROJECTION_MATRIX[1].y,-1.));
	float toward = max(dot(ray_ws,sun_axis),0.);
	float scatter = toward*toward;
	scatter *= scatter;
	float air = smoothstep(12.,123.,z)*(1.-smoothstep(.31,.68,ray_ws.y));
	vec3 mist = mix(vec3(.26,.32,.59),mix(vec3(.69,.78,.94),vec3(1.,.81,.65),scatter),day);
	col = mix(col,mist,air*(.061+.073*scatter*day));
	col += vec3(.048,.033,.014)*scatter*scatter*day*smoothstep(4.,64.,z);
	// Warm light diffuses around the upper storeys and palm crowns.
	float diffusion = day * smoothstep(9.,48.,z) * (1. - smoothstep(.36,.61,uv.y));
	// Soft backlight between the skyline and foreground silhouettes.
	// The existing scene mip stands in for a wide
	// lens kernel. Bias it towards the sun and away from the pavement.
	float open_sky = smoothstep(.47,.81,dot(surround,vec3(.21,.72,.07)));
	float sunward = smoothstep(-.19,.79,dot(ray_ws,sun_axis));
	float veil = open_sky*day*sunward*(1.-smoothstep(.48,.72,uv.y));
	col += vec3(.089,.042,.013)*diffusion*(1.-col)*(.24+.76*sunward);
	col += vec3(.115,.052,.016)*veil*(1.-col);
	// Cool skylight in shadow, a warmer falloff on lit midtones.
	col += day*key*(1.-key)*vec3(.061,.023,-.012);
	col += day*vec3(-.009,.001,.016)*(1.-key);
	vec2 axis = uv-.5;
	col *= 1.-.094*smoothstep(.125,.55,dot(axis,axis));
	ALBEDO = OUTPUT_IS_SRGB ? col : col*col;
	ALPHA = 1.;
}
