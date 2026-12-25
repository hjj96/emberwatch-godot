shader_type canvas_item;
render_mode unshaded;

uniform vec2 face_size;
varying vec2 face_uv;

void vertex() {
	// Use the full button, not the stretched UVs of individual nine-patch slices.
	face_uv = VERTEX / max(face_size, vec2(1.0));
}

void fragment() {
	vec3 base = COLOR.rgb;
	// Only the warm gold catches light. Keep the ink, outline and alpha intact.
	float gold = smoothstep(0.55, 0.94, base.r) * smoothstep(0.22, 0.54, base.g);
	float phase = mod(TIME, 4.0);
	float x = face_uv.x + 0.084 * (face_uv.y - 0.5);
	float drift = 0.5 + 0.5 * cos(TAU * (x - phase * 0.25));
	float d = x - (phase * 0.66 - 0.32);
	float wash = 1.0 - smoothstep(0.0, 0.24, abs(d));
	float silk = 1.0 - smoothstep(0.0, 0.055, abs(d - 0.025));
	float echo = 1.0 - smoothstep(0.0, 0.022, abs(d + 0.085));
	float sheen = 0.09 * drift + 0.30 * wash + 0.25 * silk + 0.11 * echo;
	vec3 lit = mix(base, vec3(1.0, 0.975, 0.69), sheen);

	// A four-point glint near the right stud as the highlight passes.
	float pulse = 1.0 - smoothstep(0.0, 0.35, abs(phase - 1.80));
	vec2 p = abs((face_uv - vec2(0.89, 0.29)) * face_size);
	float horizontal = p.x / 16.0 + p.y / 1.7;
	float vertical = p.y / 11.0 + p.x / 1.5;
	float rays = 1.0 - smoothstep(0.20, 1.0, min(horizontal, vertical));
	float halo = 1.0 - smoothstep(0.0, 9.0, length(p));
	float star = clamp(pulse * (1.45 * rays + 0.65 * halo), 0.0, 1.0);
	lit = mix(lit, vec3(1.0, 1.0, 0.98), star);
	COLOR.rgb = mix(base, lit, gold);
}
