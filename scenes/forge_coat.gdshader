shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

// A single coat follows the original skinned/rigid mesh exactly. The crowd
// path indexes the same compacted order as EmberDraw; base materials stay intact.
uniform int status = 0;
uniform sampler2D crowd : filter_nearest, repeat_disable;
varying flat int mask;
varying vec3 local_point;

void vertex() {
	mask = status;
	if (status == 0) {
		mask = int(texelFetch(crowd, ivec2(INSTANCE_ID, 0), 0).r * 255.0 + 0.5);
	}
	local_point = VERTEX * clamp(length(MODEL_MATRIX[0].xyz), 0.14, 1.0);
}

void fragment() {
	if (mask == 0) { discard; }
	vec3 n = normalize(NORMAL);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.0);
	float light = clamp(0.52 + dot(n, vec3(-0.25, 0.42, 0.18)), 0.0, 1.0);
	vec3 p = local_point * 8.5;
	float fleck = dot(sin(p + sin(p.zxy * 1.7)), vec3(0.34));
	bool charred = (mask & 1) != 0;
	bool poisoned = (mask & 2) != 0;
	bool frozen = (mask & 4) != 0;
	vec3 ink = vec3(0.08, 0.064, 0.058) + vec3(0.11 * light + fleck * 0.04);
	float alpha = 0.69 + 0.10 * fleck;
	if (poisoned) {
		vec3 venom = mix(vec3(0.19, 0.40, 0.025), vec3(0.54, 0.89, 0.07), light);
		venom += vec3(0.24, 0.17, 0.08) * (rim + smoothstep(0.50, 0.68, fleck));
		ink = charred ? mix(ink, venom, smoothstep(-0.46, 0.52, fleck) * 0.85) : venom;
		if (!charred) { alpha = 0.43 + 0.19 * fleck + 0.16 * rim; }
	}
	if (frozen) {
		vec3 frost = mix(vec3(0.13, 0.43, 0.78), vec3(0.59, 0.90, 1.0), light);
		frost += (0.50 * rim + 0.20 * smoothstep(0.40, 0.56, -fleck));
		if (charred || poisoned) {
			ink = mix(ink, frost, clamp(1.55 * rim - 0.65 * fleck + 0.21, 0.0, 1.0));
		} else {
			ink = frost;
			alpha = 0.50 + 0.34 * rim - 0.12 * fleck;
		}
	}
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(max(ink, vec3(0.0)), vec3(2.2));
	ALPHA = clamp(alpha, 0.0, 0.94);
}
