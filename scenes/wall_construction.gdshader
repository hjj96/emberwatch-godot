shader_type spatial;
render_mode depth_prepass_alpha, specular_disabled;

// Only the preview uses this material. Its mesh already includes any stepped
// ends against adjacent towers, so measure the rise on the final local bounds.
uniform float progress : hint_range(0.0, 1.0);
uniform float height = 1.84;
uniform vec3 chalk : source_color = vec3(0.42, 0.93, 0.70);
uniform vec3 rim : source_color = vec3(1.0, 0.74, 0.31);
varying float level;

void vertex() {
	level = VERTEX.y;
}

void fragment() {
	float gap = level - height * progress;
	float built = 1.0 - smoothstep(-0.006, 0.006, gap);
	float edge = 1.0 - smoothstep(0.008, 0.038, abs(gap));
	ALBEDO = COLOR.rgb * built;
	ROUGHNESS = 0.94;
	EMISSION = chalk * (1.0 - built) + rim * edge;
	ALPHA = mix(0.26, 1.0, max(built, edge));
}
