shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform float phase;
uniform float clock_sec;
uniform vec4 cloth : source_color;
void vertex() {
	float t = clock_sec * 5.3 + phase;
	VERTEX.z += UV.y * (.098 * sin(t - UV.y * 6.2 + UV.x * 2.4) + .043 * sin(t * 1.43 + UV.x * 8.));
	VERTEX.x += .048 * UV.y * sin(t - UV.y * 8.);
	VERTEX.y += .035 * UV.y * cos(t * 1.19 - UV.y * 4.);
}
void fragment() {
	vec2 p = UV - vec2(.5,.41);
	if (UV.y > .84 + abs(p.x) * .32) discard;
	float band = step(abs(p.x),.445) - step(abs(p.x),.420);
	float claw = 1. - smoothstep(.042,.065,abs(abs(p.x) - (.08 - p.y*.37)));
	float mark = claw * step(-.19,p.y) * step(p.y,.17);
	vec3 dark = cloth.rgb * (.79 + .18 * cos(UV.y*2.7 + phase));
	ALBEDO = mix(dark,vec3(.82,.53,.27),clamp(mark * .83 + band*.56,0.,1.));
	ROUGHNESS = .91;
}
