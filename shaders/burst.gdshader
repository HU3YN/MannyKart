// Brief transmitted flash and a fine expanding pressure wave. Leave room
// for the moving shards and stars to read against the road and the kart.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 body_col : source_color = vec3(1.0, 0.5, 0.12);
uniform vec3 rim_col : source_color = vec3(1.0, 0.95, 0.65);
uniform vec3 hot_col : source_color = vec3(1.0, 0.98, 0.9);
uniform float age = 0.0;
uniform float seed = 0.0;

uniform float pull = 2.0;

void vertex() {
	// billboard, pulled toward the camera so a burst centred on a kart draws in
	// front of that kart instead of being swallowed by it; shrunk to match, so
	// its size on screen is unchanged
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - c;
	float d = max(length(to_cam), 0.001);
	float pd = min(pull, d * 0.5);
	vec3 cp = c + to_cam / d * pd;
	float k = (d - pd) / d;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(cp, 1.0));
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz) * k, 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz) * k, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.y,p.x+.00001);
	float aa = max(.003,fwidth(r));
	float t = clamp(age,0.,1.);
	float expansion = 1.-(1.-t)*(1.-t);
	float radius = .13+.78*expansion;
	float phase = a+seed+expansion*.34;
	float spokes = pow(max(0.,cos(phase*8.)),9.);
	float dist = abs(r-radius);
	float fine = 1.-smoothstep(.004,.017+aa,dist);
	float fringe = exp(-dist*25.)*(.38+.26*cos(phase*4.));
	float scatter = spokes*smoothstep(radius*.36,radius*.83,r)
			*(1.-smoothstep(radius*.91,radius*1.35,r));
	float flare = exp(-r*r*21.)*(1.-smoothstep(.0,.39,t));
	float rays = exp(-abs(p.y)*47.-abs(p.x)*4.)*(1.-smoothstep(.04,.31,t));
	float fade = (1.-smoothstep(.31,.97,t))*(1.-smoothstep(.88,1.,r));
	vec3 c = mix(body_col,rim_col,clamp(.72*fine+.46*scatter+.25,0.,1.));
	ALBEDO = mix(c,hot_col,min(1.,flare+rays));
	ALPHA = fade*clamp(.52*fine+.49*fringe+.73*scatter+.96*flare+.57*rays,0.,1.);
}
