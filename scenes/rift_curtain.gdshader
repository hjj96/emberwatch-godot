shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(.58,.42,.89,1.);
uniform float aperture : hint_range(0.,1.) = 1.;
uniform float surge : hint_range(0.,1.) = 0.;
uniform float clock_sec = 0.;

void fragment() {
	vec2 p = (UV - vec2(.5,.53)) * 2.;
	float sway = sin(p.y * 8. + clock_sec * 2.8) * .026;
	float extent = max(.027, aperture);
	vec2 field = vec2((p.x + sway) / extent, p.y);
	float d = length(field * vec2(1.15,1.30));
	float edge = 1. - smoothstep(.83, .91, d);
	float rim = smoothstep(.68, .84, d) * edge;
	float wave = sin(field.y * 14. - 2.9 * clock_sec + field.x * 5. + sin(field.y * 7. + clock_sec));
	float band = smoothstep(.38, .84, wave);
	float slit = 1. - smoothstep(.018, .27, abs(field.x + sin(p.y*8.-clock_sec*2.)*.13));
	vec3 violet = mix(tint.rgb, vec3(.24,.12,.43), .42);
	vec3 silver = mix(tint.rgb, vec3(1.,.92,1.), .62);
	ALBEDO = violet * (.43 + band*.38) + rim * tint.rgb * .83 + slit * silver * (.18+.62*surge);
	EMISSION = tint.rgb * (rim*.31+slit*.27*surge);
	ALPHA = edge * clamp(.38+rim*.43+band*.12+surge*.20,0.,.9);
}
