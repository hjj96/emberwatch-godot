shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

varying vec3 sky_direction;
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sunset_amount : hint_range(0.0, 1.0) = 0.0;
uniform bool dawn_side = false;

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
	vec3 lit_sky = mix(sky, vec3(0.85, 0.84, 0.73), bank * 0.54);
	if (night_amount > 0.001) {
		vec3 moon_dir = normalize(vec3(-0.49, 0.29, -0.83));
		float facing = max(0.0, dot(dir, moon_dir));
		vec3 navy = mix(vec3(0.27, 0.37, 0.51), vec3(0.075, 0.14, 0.26), smoothstep(0.0, 0.72, h));
		navy += vec3(0.031, 0.052, 0.086) * bank + vec3(0.08, 0.11, 0.18) * pow(facing, 37.0);
		float moon = smoothstep(0.99946, 0.99958, facing);
		navy = mix(navy, vec3(0.78, 0.86, 0.95), moon * 0.88);
		lit_sky = mix(lit_sky, navy, night_amount);
	}
	if (sunset_amount > 0.001) {
		vec3 low = dawn_side ? vec3(0.88, 0.66, 0.45) : vec3(0.78, 0.45, 0.39);
		vec3 high = dawn_side ? vec3(0.35, 0.54, 0.68) : vec3(0.31, 0.37, 0.55);
		vec3 verge = mix(low, high, smoothstep(0.0, 0.59, h));
		float glow = dawn_side ? pow(max(0.0, dot(dir, normalize(vec3(0.74, 0.21, -0.56)))), 8.0) : warm;
		verge += glow * (dawn_side ? vec3(0.14, 0.088, 0.028) : vec3(0.12, 0.035, 0.013));
		lit_sky = mix(lit_sky, verge, sunset_amount * 0.94);
	}
	ALBEDO = lit_sky;
}
