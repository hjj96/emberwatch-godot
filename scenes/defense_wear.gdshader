shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// Only the temporary attack signal. All masonry wear is solid geometry.
uniform float alarm;
uniform float height;
varying float elevation;

void vertex() {
	elevation = VERTEX.y;
}

void fragment() {
	float band = min(abs(elevation - height + .04), abs(elevation - .30));
	float hot = 1.0 - smoothstep(.018,.080,band);
	float rim = pow(1.0-abs(dot(normalize(NORMAL),VIEW)),2.);
	vec3 tint = mix(vec3(1.0,.13,.075),vec3(1.0,.71,.22),hot*(.5+.5*alarm));
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
	ALPHA = clamp(.12+.13*alarm + rim*.42 + hot*.62,0.0,.93);
}
