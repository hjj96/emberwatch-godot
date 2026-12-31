shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

// One transient pass over the weapon's actual moving joints. Both the
// contour and the ascending weld use the same pausable clock as the sparks.
uniform vec4 tint : source_color;
uniform float deck_y;
uniform float progress;
varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - deck_y;
}

void fragment() {
	float seam = mix(-0.25, 2.8, smoothstep(0.15, 0.9, progress));
	float band = 1.0 - smoothstep(0.04, 0.32, abs(height - seam));
	float rim = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 2.0);
	float molten = 1.0 - smoothstep(0.0, 0.65, seam - height);
	ALBEDO = mix(tint.rgb, vec3(1.0), band * 0.66);
	ALPHA = (0.78 * band + molten * (0.17 + 0.48 * rim)) * (1.0 - smoothstep(0.65, 1.0, progress));
}
