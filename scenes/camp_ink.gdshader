shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform int ink_kind = 0;
// Thin, bounded contact ink. No texture, no billboard outline or opaque depth writes.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float center = 1.0 - smoothstep(0.12, 0.98, r);
	if (ink_kind == 1) {
		// Earthen hearth stain: dim charcoal at the base rather than a bright disc.
		ALBEDO = vec3(0.22, 0.14, 0.064);
		ALPHA = center * center * 0.32;
	} else if (ink_kind == 2) {
		// A subtle ember haze behind the existing 3D tongues and sparks.
		ALBEDO = vec3(0.95, 0.43, 0.12);
		ALPHA = center * center * 0.12;
	} else {
		ALBEDO = vec3(0.14, 0.10, 0.06);
		ALPHA = center * 0.21;
	}
	if (ALPHA <= 0.001) discard;
}
