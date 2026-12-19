shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

varying vec3 sky_direction;

float hash_sky(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise_sky(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_sky(i), hash_sky(i + vec2(1.0, 0.0)), f.x),
		mix(hash_sky(i + vec2(0.0, 1.0)), hash_sky(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	sky_direction = VERTEX;
}
void fragment() {
	vec3 dir = normalize(sky_direction);
	float h = max(0.0, dir.y);
	vec3 sky = mix(vec3(0.73, 0.76, 0.70), vec3(0.29, 0.50, 0.64), smoothstep(0.0, 0.57, h));
	float warm = pow(max(0.0, dot(dir, normalize(vec3(-0.74, 0.19, -0.55)))), 10.0);
	sky = mix(sky, vec3(0.96, 0.74, 0.49), warm * 0.39);
	vec2 p = dir.xz / (0.44 + 0.95 * h) * vec2(3.2, 4.8) + vec2(17.0, 9.0) + vec2(TIME * 0.007, 0.0);
	float cloud = noise_sky(p) * 0.74 + noise_sky(p * 2.11 + 12.0) * 0.26;
	float bank = smoothstep(0.52, 0.75, cloud) * smoothstep(0.04, 0.18, h) * (1.0 - smoothstep(0.62, 0.96, h));
	ALBEDO = mix(sky, vec3(0.85, 0.84, 0.73), bank * 0.54);
}
