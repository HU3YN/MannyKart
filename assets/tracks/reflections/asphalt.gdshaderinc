#include "res://assets/tracks/reflections/horizon.gdshaderinc"
uniform bool road_sheen = false;

// The polished aggregate picks up broad bands of sky, with broken streaks
// along the lamp rows on wet roads. Preserve the dry, dusty shoulders.
vec3 road_glints(vec3 ray, float wet, float ice, float binder, float grain, float lamps, float side) {
	float grazing = 1. - smoothstep(.15,.87,abs(ray.y));
	float film = smoothstep(.26,.72,binder*.78+grain*.22);
	float width = 1. - smoothstep(.82,1.,side);
	ray.y = ray.y*.63 + (grain-.5)*.143;
	vec3 light = horizon_sample(ray, 4.6 - (1.3*wet+.68*ice)*film);
	float weight = mix(.032, .224, wet) + .061*ice;
	weight *= (.18+.82*film)*(.4+.6*grain)*width*grazing;
	light += wet*lamps*vec3(.19,.114,.046);
	return light*weight;
}
