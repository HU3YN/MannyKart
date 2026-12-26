shader_type canvas_item;
// One menu panel in one draw: soft drop shadow, accent glow (selected), a top-lit
// enamel gradient that floods with the accent colour on selection, a fine diagonal
// pinstripe, a glossy upper half, a bevelled rim (bright top edge, darker lip at the
// bottom), a border that turns bright on selection, an optional accent tab on the
// left, a light sweep (sheen) on select and a twinkling four-point star on the
// selected card's corner. All animation runs on the GPU (TIME and uniforms), so an
// idle menu redraws nothing on the CPU.
// The node draws one rect grown by `margin` on every side; `size` is the panel box.

uniform vec2 size = vec2(400.0, 100.0);
uniform float radius = 16.0;
uniform vec4 top_col : source_color = vec4(0.076, 0.244, 0.268, 0.93);
uniform vec4 bot_col : source_color = vec4(0.024, 0.099, 0.135, 0.93);
uniform vec4 accent : source_color = vec4(1.0, 0.76, 0.24, 1.0);
uniform float sel = 0.0;       // 0..1 selection (flood, border, glow)
uniform float hover = 0.0;     // 0..1 mouse over
uniform float flood = 1.0;     // how much selection floods the fill (0 for cards with artwork)
uniform float glow = 1.0;      // strength of the outer glow when selected
uniform float sheen = -1.0;    // -1 off, 0..1 a light band sweeping across
uniform float pattern = 1.0;   // pinstripe strength
uniform float shadow = 1.0;
uniform float tab = 0.0;       // width of an accent tab on the left edge (px)
uniform float border = 2.0;
uniform float sparkle = 0.0;   // the corner star on selection
uniform float fill_alpha = 1.0;
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

float sd_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 over(vec4 dst, vec4 src) {
	float a = src.a + dst.a * (1.0 - src.a);
	vec3 c = (src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / max(a, 1e-4);
	return vec4(c, a);
}

void fragment() {
	vec2 c = size * 0.5;
	vec2 p = lp - c;
	float rad = min(radius, min(c.x, c.y));
	float d = sd_box(p, c, rad);
	float aa = max(fwidth(d), 0.35);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float v = clamp(lp.y / max(size.y, 1.0), 0.0, 1.0);
	float s = clamp(sel, 0.0, 1.0);
	vec4 o = vec4(0.0);
	// drop shadow, offset down
	float ds = sd_box(p - vec2(0.0, 7.0), c, rad);
	o.a = (1.0 - smoothstep(-8.0, 18.0, ds)) * 0.55 * shadow;
	o.rgb = vec3(0.01, 0.0, 0.06);
	// accent glow around the selected card, breathing slowly
	float pulse = 0.82 + 0.18 * sin(TIME * 2.6);
	float gl = exp(-max(d, 0.0) / 13.0) * s * glow * pulse * (1.0 - inside);
	o = over(o, vec4(accent.rgb, clamp(gl * 0.46, 0.0, 1.0)));
	// body
	vec4 base = mix(top_col, bot_col, smoothstep(0.0, 1.0, v));
	vec3 a_top = mix(accent.rgb, vec3(1.0), 0.18);
	vec3 a_bot = accent.rgb * 0.77;
	float fl = s * flood;
	vec3 col = mix(base.rgb, mix(a_top, a_bot, smoothstep(0.0, 1.0, v)), fl);
	float fa = mix(base.a, 0.97, fl) * fill_alpha;
	col += 0.05 * hover;
	// pinstripe and a glossy upper half
	float st = step(0.5, fract((lp.x - lp.y * 0.55) / 16.0));
	col += st * 0.009 * pattern * (1.0 - 0.4 * fl);
	col += pow(1.0 - v, 3.0) * (0.036 + 0.035 * fl);
	// accent tab on the left edge
	if (tab > 0.0) {
		float tb = (1.0 - smoothstep(tab - 1.0, tab + 1.0, lp.x)) * (1.0 - fl);
		col = mix(col, mix(a_top, accent.rgb * 0.75, v), tb);
		fa = mix(fa, 1.0, tb);
	}
	// bevel: bright top rim, darker lip at the bottom
	float id = -d;
	float rim = 1.0 - smoothstep(0.0, 3.0, id);
	col += rim * (1.0 - smoothstep(0.0, 0.5, v)) * 0.22;
	col *= 1.0 - rim * smoothstep(0.55, 1.0, v) * 0.35;
	// border
	float bw = border + s * 1.0;
	float band = (1.0 - smoothstep(bw - aa, bw + aa, id)) * inside;
	vec3 bcol = mix(vec3(.88,.76,.53), mix(accent.rgb, vec3(1.0), 0.6), max(s, hover * 0.6));
	float balpha = mix(0.31 + 0.1 * hover, 1.0, s) * (0.65 + 0.35 * (1.0 - v));
	// Interior gilded hairline on the larger enamel buttons.
	float keyline = (1.0-smoothstep(.55,1.6,abs(id-6.0))) * smoothstep(70.,120.,size.y);
	col = mix(col,mix(vec3(.93,.77,.52),vec3(1.,.952,.806),fl),keyline*(.19+.29*fl)*pattern);
	// light sweep on select
	if (sheen >= 0.0) {
		float x0 = mix(-size.y * 1.2, size.x + size.y * 0.6, sheen);
		float dd = lp.x + lp.y * 0.6 - x0;
		col += exp(-dd * dd / (2.0 * 26.0 * 26.0)) * 0.18;
	}
	vec4 body = vec4(col, fa * inside);
	body.rgb = mix(body.rgb, bcol, band * balpha);
	body.a = max(body.a, band * balpha * inside);
	o = over(o, body);
	// corner star on the selected card
	if (sparkle > 0.0 && s > 0.01) {
		vec2 sc = vec2(size.x - 6.0, 6.0);
		vec2 q = lp - sc;
		float tw = 0.65 + 0.35 * sin(TIME * 3.3);
		float r = 15.0 * tw * s;
		float ang = TIME * 0.6;
		mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
		vec2 k = abs(rot * q);
		float star = max(1.0 - (k.x * 3.5 + k.y * 0.6) / r, 1.0 - (k.y * 3.5 + k.x * 0.6) / r);
		float core = exp(-dot(q, q) / (2.0 * 2.2 * 2.2));
		float sa = clamp(max(star, 0.0) * 1.6 + core, 0.0, 1.0) * s * sparkle;
		o = over(o, vec4(mix(vec3(1.0), accent.rgb, 0.25), sa));
	}
	COLOR = vec4(o.rgb, o.a * COLOR.a);
}
