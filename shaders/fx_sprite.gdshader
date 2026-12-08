// Starlight Circuit flat effect sprites: crisp two-tone silhouettes on camera-facing quads
// (stars, flame tongues, spark kites, exhaust cores). Shapes are distance-field
// textures built in kart.gd:  A = outer shape, R = inner core shape (0.5 = edge).
// Fading shrinks the silhouette (erosion) instead of turning it see-through, so
// every frame keeps a clean, hard edge against the grainy road.
//   align = false: plain billboard, turned by the particle's angle.
//   align = true : stretched along the particle's Y axis (velocity with
//                  particle_flag_align_y), tip pointing the way it moves,
//                  and turned to face the camera.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D shape : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 core_col : source_color = vec4(1.0, 1.0, 0.92, 1.0);
uniform float core_amt = 1.0;
// outline colour = fill colour * line_mul (a deeper shade of the same hue)
uniform vec4 line_mul : source_color = vec4(0.55, 0.32, 0.22, 1.0);
uniform float line_amt = 0.0;
uniform float line_w = 0.09;
uniform bool align = false;
// fade by particle age (INSTANCE_CUSTOM.y) as well as by COLOR.a
uniform float age_erode = 0.0;

varying float v_fade;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cx;
	vec3 cy;
	if (align) {
		vec3 ax = MODEL_MATRIX[1].xyz / max(sy, 1e-5);
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - pos);
		vec3 side = cross(ax, to_cam);
		float sl = length(side);
		if (sl < 0.05) {
			// axis points at the camera: fall back to a plain billboard
			cx = INV_VIEW_MATRIX[0].xyz;
			cy = INV_VIEW_MATRIX[1].xyz;
		} else {
			// particle Y = velocity; the texture's top (round head) faces back
			// toward the source and the tip points the way the particle travels
			cx = side / sl;
			cy = -ax;
		}
	} else {
		float r = INSTANCE_CUSTOM.x;
		vec3 vx = INV_VIEW_MATRIX[0].xyz;
		vec3 vy = INV_VIEW_MATRIX[1].xyz;
		cx = vx * cos(r) + vy * sin(r);
		cy = -vx * sin(r) + vy * cos(r);
		sy = sx;
	}
	vec3 wp = pos + cx * VERTEX.x * sx + cy * VERTEX.y * sy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	v_fade = clamp(1.0 - COLOR.a + INSTANCE_CUSTOM.y * age_erode, 0.0, 1.0);
}

void fragment() {
	vec4 t = texture(shape, UV);
	float thr = mix(0.5, 0.97, v_fade);
	float aa = max(fwidth(t.a) * 0.75, 0.004);
	float cov = smoothstep(thr - aa, thr + aa, t.a);
	float caa = max(fwidth(t.r) * 0.75, 0.004);
	float core = smoothstep(max(thr, 0.5) - caa, max(thr, 0.5) + caa, t.r);
	float line = 1.0 - smoothstep(thr + line_w - aa, thr + line_w + aa, t.a);
	vec3 fill = COLOR.rgb * tint.rgb;
	vec3 c = mix(fill, core_col.rgb, core * core_amt);
	c = mix(c, fill * line_mul.rgb, line * line_amt);
	ALBEDO = c;
	// hard-edged (antialiased) coverage, drawn in the transparent pass so the
	// sprites can sit on top of soft smoke and dust (render_priority set in kart.gd)
	ALPHA = cov;
}
