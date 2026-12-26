// One road-aligned surface for the four contact patches and undertray.
// Axle uniforms pack horizontal offset, longitudinal offset and half-width.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 front;
uniform vec3 rear;
varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

float patch(vec2 p, vec3 axle) {
	vec2 d = (p-axle.xy) / vec2(axle.z+.14,.34);
	float r = dot(d,d);
	return .52*(1.-smoothstep(.05,1.,r)) + .26*(1.-smoothstep(.0,.25,r));
}

void fragment() {
	vec2 p = vec2(abs(local_xz.x),local_xz.y);
	vec2 center = vec2(0., (front.y+rear.y)*.5);
	vec2 extent = vec2(max(front.x,rear.x)+.48, .5*(rear.y-front.y)+.74);
	vec2 v = (p-center)/extent;
	float undertray = .46*(1.-smoothstep(.08,1.,dot(v,v)));
	ALBEDO = vec3(.015,.012,.027);
	ALPHA = max(undertray,max(patch(p,front),patch(p,rear))) * (1.-smoothstep(12.,22.,length(VERTEX)));
}
