// Stylised water: rolling swell, depth tint, refraction, fresnel sky reflection, sun
// glints and animated shore foam. With `frozen` > 0 it becomes a glossy cracked ice sheet.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/caustics.gdshaderinc"
uniform sampler2D planar_tex : filter_linear, repeat_disable;
uniform bool planar = false;
uniform bool bay = false;
uniform sampler2D harbor : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
// Read at mip 0 only, so no mipmaps: they cost a downsample chain every frame.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.25, 0.92, 0.88);
uniform vec3 deep_color : source_color = vec3(0.02, 0.32, 0.62);
uniform vec3 foam_color : source_color = vec3(1.0);
uniform vec3 sky_color : source_color = vec3(0.6, 0.8, 1.0);
uniform float clarity = 2.6;
uniform float frozen = 0.0;
uniform float swell = 1.0;
uniform vec2 calm_center = vec2(0.0);
uniform float calm_radius = 0.0;   // > 0: swell dies down near the island so waves never wash over banked verges

varying vec3 wpos;

float wave_h(vec2 p, float t) {
	float h = sin(p.x * 0.09 + t * 1.1) * 0.12 + sin(p.y * 0.12 - t * 0.9) * 0.10
		+ sin((p.x + p.y) * 0.21 + t * 1.7) * 0.05;
	// long ocean swell
	h += sin(dot(p, vec2(0.021, 0.013)) + t * 0.6) * 0.35 + sin(dot(p, vec2(-0.011, 0.025)) + t * 0.45) * 0.25;
	return h * swell;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// calm near the island (shallow lagoon), bigger swell out at sea
	float calm = calm_radius > 0.0 ? mix(0.15, 1.0, smoothstep(calm_radius * 0.95, calm_radius * 1.4, distance(wpos.xz, calm_center))) : 1.0;
	VERTEX.y += wave_h(wpos.xz, TIME) * (1.0 - frozen) * calm;
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	float t = TIME * (1.0 - frozen);
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	// analytic + noise normal (world space)
	float e = 0.6;
	float h0 = wave_h(p, t);
	vec3 nrm = normalize(vec3(h0 - wave_h(p + vec2(e, 0.0), t), e, h0 - wave_h(p + vec2(0.0, e), t)));
	vec2 uv1 = p * 0.035 + vec2(t * 0.012, t * 0.007);
	vec2 uv2 = p * 0.06 - vec2(t * 0.009, -t * 0.014);
	vec2 uv3 = p * 0.19 + vec2(t * 0.02, -t * 0.013);
	float a1 = nz(uv1);
	float a2 = nz(uv2);
	float a3 = nz(uv3);
	float b1 = nz(uv1 + vec2(0.01, 0.0));
	float b2 = nz(uv2 + vec2(0.0, 0.01));
	float b3 = nz(uv3 + vec2(0.006, 0.006));
	float ripple = mix(1.2, 0.38, frozen) * (1.0 - smoothstep(150.0, 900.0, dist) * 0.6);
	nrm = normalize(nrm + vec3((a1 - b1) * ripple + (a3 - b3) * ripple * 0.7, 0.0, (a2 - b2) * ripple - (a3 - b3) * ripple * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);

	// water depth below the surface
	float depth = texture(depth_tex, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2. - 1.;
	#endif
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 scene_pos = upos.xyz / max(upos.w,.00001);
	float thickness = max(VERTEX.z - scene_pos.z, 0.0);

	vec2 refr_uv = SCREEN_UV + nrm.xz * 0.02 * clamp(thickness, 0.0, 1.0);
	vec3 refr = textureLod(screen_tex, refr_uv, 0.0).rgb;
	float k = clamp(exp(-thickness / clarity), 0.0, 1.0);
	vec3 body = mix(deep_color, shallow_color, clamp(exp(-thickness / 9.0), 0.0, 1.0));
	// Caustics follow the submerged ground as the camera moves.
	if (thickness < 12. && frozen < .5) {
		vec3 floor_pos = (INV_VIEW_MATRIX * vec4(scene_pos, 1.)).xyz;
		float light = caustics(floor_pos.xz,t) * smoothstep(.08,.6,thickness);
		refr += (refr + vec3(.05,.21,.23)) * light * .54;
	}
	vec3 col = mix(body, refr * shallow_color * 1.4, k * 0.75);

	// fresnel: grazing angles pick up the sky colour
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 4.0);
	vec3 reflected = sky_color;
	if (bay) {
		// Project the painted coast back onto the swell using the sky's
		// longitude. Break up its reflection with two scales of ripples.
		vec3 r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float u = fract(-atan(r.x, r.z) * (3. / TAU) + .843) * .953;
		float v = clamp(.787 - r.y * 1.5 + (a2-a1)*.32, .04, .753);
		vec3 vista = textureLod(harbor, vec2(u,v), 3.).rgb;
		if (u < .047) {
			vec3 overlap = textureLod(harbor, vec2(u+.953,v), 3.).rgb;
			vista = mix(overlap,vista,smoothstep(.002,.045,u));
		}
		float streaks = nz(p*vec2(.032,.21) + vec2(.024,-.017)*t);
		vec3 azure = mix(deep_color,shallow_color,smoothstep(.29,.76,streaks)*.64);
		reflected = mix(azure,vista,.39);
		col = mix(col,azure,.52 * (1.-k));
	}
	if (planar) {
		vec2 uv = vec2(SCREEN_UV.x,1.-SCREEN_UV.y);
		vec2 edge = min(uv,1.-uv);
		float fade = smoothstep(0.,.05,min(edge.x,edge.y));
		uv += clamp(nrm.xz,vec2(-.4),vec2(.4)) * mix(.037,.006,frozen);
		reflected = mix(sky_color, texture(planar_tex, uv).rgb, fade);
	}
	col = mix(col, reflected, min(.78, fres*.66 + (planar ? .18 : 0.)));

	// shore foam: bands that roll in, plus a thin bright line at the waterline
	float fn = nz(p * 0.25 + vec2(t * 0.03));
	float fn2 = nz(p * 0.9 - vec2(t * 0.05, t * 0.02));
	float foam = (1.0 - smoothstep(0.0, 1.1 + fn * 1.2, thickness));
	foam *= step(0.4, fract(thickness * 1.2 - t * 0.45 + fn));
	foam = max(foam, 1.0 - smoothstep(0.0, 0.3 + fn2 * 0.2, thickness));
	// whitecaps on swell crests far out
	float crest = smoothstep(0.42, 0.6, h0) * smoothstep(0.55, 0.75, fn2) * 0.6 * (1.0 - frozen);
	foam = clamp(max(foam * (1.0 - frozen), crest), 0.0, 1.0);
	col = mix(col, foam_color, foam * 0.9);

	if (frozen > 0.0) {
		// cracked ice: cell edges from a warped noise contour + frosty patches
		float w = nz(p * 0.05);
		float cracks = 1.0 - smoothstep(0.0, 0.018, abs(fract(nz(p * 0.13 + w * 0.3) * 6.0) - 0.5) - 0.47);
		float frost_p = smoothstep(0.45, 0.7, nz(p * 0.08) * 0.7 + fn2 * 0.3);
		vec3 ice = mix(col, vec3(0.86, 0.94, 1.0), 0.35 + frost_p * 0.4);
		ice = mix(ice, vec3(1.0), cracks * 0.55 * frozen);
		col = mix(col, ice, frozen);
	}

	ALBEDO = bay ? col*.78 : col;
	ROUGHNESS = mix(mix(bay ? .48 : .28, 0.6, foam), 0.18, frozen);
	METALLIC = 0.0;
	// The harbor already reflects the coast. Avoid a second, nearly
	// white sky reflection on top of it at grazing angles.
	SPECULAR = bay ? .028 : .215;
	// Fade to the sky's marine layer before the far edge of the water.
	ALPHA = bay ? 1.-smoothstep(260.,520.,dist) : 1.;
	// sparkle: tiny bright glints on wave crests
	float g = nz(p * 0.9 + vec2(t * 0.05, -t * 0.04)) * nz(p * 1.3 - vec2(t * 0.06, t * 0.03));
	EMISSION = vec3(1.0, 0.95, 0.85) * smoothstep(0.475, 0.57, g) * .76 * (1.0 - foam) * (1. - smoothstep(30.,160.,dist));
}
