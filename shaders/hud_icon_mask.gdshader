shader_type canvas_item;
// Clips the item icon (and its spinning reel) to the rounded well of the slot.
// The icon node never scales or rotates; its pop and spin are drawn inside,
// so the mask stays put in local coordinates.

uniform vec2 centre = vec2(64.0, 64.0);
uniform vec2 half_size = vec2(61.5, 61.5);
uniform float radius = 12.5;
uniform float draw_scale = 1.0;   // the icon's own draw transform (pop and spin)
uniform float draw_rot = 0.0;

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	// VERTEX arrives before the icon's draw transform: apply it here
	vec2 r = lp - centre;
	float c = cos(draw_rot), sn = sin(draw_rot);
	vec2 w = vec2(c * r.x - sn * r.y, sn * r.x + c * r.y) * draw_scale;
	vec2 q = abs(w) - half_size + radius;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	COLOR.a *= 1.0 - smoothstep(-1.0, 0.5, d);
}
