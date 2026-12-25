shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// A soft billow built from four rounded lobes, all puffs in a single draw.
void fragment() {
	vec2 p = UV - .5;
	float d = length(p) - .29;
	d = min(d,length(p-vec2(-.16,-.08))-.21);
	d = min(d,length(p-vec2(.14,-.11))-.19);
	d = min(d,length(p-vec2(.11,.14))-.17);
	ALBEDO = COLOR.rgb * (.96 - .24*p.y);
	ALPHA = COLOR.a * (1.0 - smoothstep(-.16,.104,d));
}
