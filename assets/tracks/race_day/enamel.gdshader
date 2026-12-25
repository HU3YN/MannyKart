shader_type spatial;
render_mode diffuse_burley;

uniform vec3 livery : source_color = vec3(.04,.68,.88);
uniform float glow;
uniform bool sunburst = false;
varying flat float slot;
varying vec3 local_pos;

void vertex() {
	slot = floor(UV.x * 8.0);
	local_pos = VERTEX;
}

void fragment() {
	float occlusion = COLOR.r;
	vec3 paint = vec3(.008,.016,.062);
	float metal = .14;
	float roughness = .34;
	float lit = .075;
	if (slot == 1.) {
		paint = vec3(.86,.93,1.);
		lit = .18;
	} else if (slot == 2.) {
		paint = livery;
		lit = .26 + .32 * glow;
		roughness = .24;
	} else if (slot == 3.) {
		paint = vec3(1.,.48,.025);
		metal = .32;
		roughness = .24;
		lit = .54 + .7 * glow;
	} else if (slot == 4.) {
		paint = vec3(.25,.32,.44);
		metal = .73;
	} else if (slot == 5.) {
		paint = vec3(1.,.963,.83);
		lit = .68 + .87 * glow;
	} else if (slot == 6.) {
		paint = vec3(.004,.006,.012);
		lit = .0;
	} else {
		// Fine brushed stripes behind the lettering, faded at distance.
		float x = local_pos.x + local_pos.y * .5;
		paint += vec3(.007,.012,.033) * smoothstep(-.1,.1,sin(x * 8.)) *
				(1. - smoothstep(.09,.38,fwidth(x)));
	}
	if (sunburst) {
		if (slot == 1.) {
			paint = vec3(1.,.81,.60);
			lit = .47;
		} else if (slot == 3.) {
			paint = vec3(1.,.52,.075);
			lit = .34;
		}
	}
	ALBEDO = paint * occlusion;
	ROUGHNESS = roughness;
	METALLIC = metal;
	EMISSION = paint * (lit * occlusion);
}
