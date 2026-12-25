shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
varying flat float phase;

void vertex() {
	// Offset only the width. Rise, wind and occlusion stay in model space.
	vec4 center = MODELVIEW_MATRIX * vec4(0.0, VERTEX.yz, 1.0);
	center.x += VERTEX.x * length(MODELVIEW_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * center;
	phase = INSTANCE_CUSTOM.x * 6.2831853;
}

void fragment() {
	float y = UV.y;
	float curl = 9.0 * y - phase;
	float x = UV.x - 0.5 - (0.03 + 0.09 * y) * sin(curl) - 0.042 * y * sin(2.0 * curl + y);
	float roll = sin(2.0 * curl + 2.7 * y + 0.3 * sin(phase));
	float width = (0.085 + 0.21 * y) * (1.0 + 0.24 * roll);
	float edge = 1.0 - smoothstep(0.16 * width, width, abs(x));
	float haze = smoothstep(0.0, 0.095, y) * (1.0 - smoothstep(0.35, 1.0, y));
	vec3 ash = mix(vec3(0.125, 0.114, 0.12), vec3(0.57, 0.55, 0.56), y);
	ALBEDO = OUTPUT_IS_SRGB ? ash : pow(ash, vec3(2.2));
	ALPHA = edge * haze * (0.55 + 0.14 * roll);
}
