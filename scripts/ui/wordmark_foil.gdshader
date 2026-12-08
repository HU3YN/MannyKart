shader_type canvas_item;
// Warm white to gold foil for the game wordmark, with one diagonal light sweep.
uniform float top_y = 0.0;        // cap top, local px
uniform float bot_y = 100.0;      // baseline, local px
uniform float width = 1000.0;     // wordmark width, local px
uniform float sweep = -1.0;       // -1 = off, 0..1 = band position across the mark
uniform float sweep_w = 46.0;
uniform vec4 c_top : source_color = vec4(1.0, 0.976, 0.93, 1.0);
uniform vec4 c_mid : source_color = vec4(0.985, 0.88, 0.66, 1.0);
uniform vec4 c_bot : source_color = vec4(0.84, 0.6, 0.24, 1.0);
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float a = texture(TEXTURE, UV).a * COLOR.a;
	float v = clamp((lp.y - top_y) / max(bot_y - top_y, 1.0), 0.0, 1.0);
	vec3 c = mix(c_top.rgb, c_mid.rgb, smoothstep(0.0, 0.5, v));
	c = mix(c, c_bot.rgb, smoothstep(0.5, 1.0, v));
	// a crisp foil "horizon" just above the middle, like a fold catching the light
	c += vec3(0.07, 0.06, 0.04) * (1.0 - smoothstep(0.0, 0.05, abs(v - 0.46)));
	c *= 1.0 - 0.1 * smoothstep(0.47, 0.52, v) * (1.0 - smoothstep(0.52, 0.8, v));
	if (sweep >= 0.0) {
		float travel = width + 2.0 * (bot_y - top_y) + 4.0 * sweep_w;
		float x0 = -2.0 * sweep_w - (bot_y - top_y) + travel * sweep;
		float d = lp.x + (lp.y - top_y) * 0.42 - x0;
		float band = exp(-d * d / (2.0 * sweep_w * sweep_w));
		float core = exp(-d * d / (2.0 * (sweep_w * 0.22) * (sweep_w * 0.22)));
		c = mix(c, vec3(1.0, 0.995, 0.97), clamp(band * 0.55 + core * 0.45, 0.0, 1.0));
	}
	COLOR = vec4(c, a);
}
