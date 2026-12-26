shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float fire_clock = 0.0;
uniform float vitality = 1.0;
uniform float absorption = 0.0;
uniform vec4 coal : source_color = vec4(0.83, 0.17, 0.036, 1.0);
uniform vec4 amber : source_color = vec4(1.0, 0.52, 0.075, 1.0);
uniform vec4 honey : source_color = vec4(1.0, 0.78, 0.22, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.94, 0.58, 1.0);
varying vec3 fire_tone;

void vertex() {
	float seed = COLOR.r;
	float start = COLOR.g;
	float kind = COLOR.b;
	float h = COLOR.a;
	float phase = seed * 6.2831853;
	float clock = fire_clock;
	if (kind > 0.85) {
		// Finite miniature sparks: rise, peel sideways, and shrink away
		// before looping. The source geometry is a tiny 3D octahedron.
		float rate = mix(0.54, 1.02, seed);
		float life = fract(clock * rate + start);
		float birth = smoothstep(0.0, 0.105, life);
		float fade = 1.0 - smoothstep(0.44, 0.93, life);
		float angle = phase + 0.37 * sin(clock * 2.0 + phase);
		vec2 side = vec2(cos(angle), sin(angle));
		float size = birth * fade * mix(0.4, 1.0, vitality);
		VERTEX *= vec3(size, size * mix(0.80, 1.75, life), size);
		VERTEX.y += 0.35 + (0.50 + life * (1.55 + seed * 1.18)) * life * (0.55 + vitality * 0.45);
		VERTEX.xz += side * (0.18 + life * life * 0.91) + vec2(0.21, 0.10) * life * life;
		fire_tone = mix(coal.rgb, mix(amber.rgb, honey.rgb, seed), birth * fade);
	} else {
		// The root stays in the ember bed while the pointed tips peel away.
		float pulse = 0.77 + 0.16 * sin(clock * 6.25 + phase + h * 3.2)
			+ 0.07 * sin(clock * 10.1 + phase * 1.37);
		float yaw = clock * 3.05 + phase + h * 3.45;
		float y_strength = mix(0.30, 1.0, vitality);
		vec2 peel = vec2(sin(yaw) * 0.31 + 0.17, cos(yaw * 0.84) * 0.19 + 0.06);
		VERTEX.xz += peel * h * h * y_strength;
		VERTEX.xz *= mix(1.0, 0.83 + pulse * 0.19, h);
		VERTEX.y = 0.26 + (VERTEX.y - 0.26) * pulse * y_strength * (1.0 + 0.28 * absorption);
		float band = clamp(h + 0.07 * sin(clock * 9.0 - h * 8.6 + phase), 0.0, 1.0);
		// Golden ribs stream from inside the burning wood along the facet,
		// leaving a red-orange edge instead of uniformly orange plastic.
		float ribbon = smoothstep(0.27, 0.81, start + 0.11 * sin(clock * 5.2 + phase - band * 7.2));
		float lit = ribbon * smoothstep(0.07, 0.29, band) * (1.0 - smoothstep(0.64, 1.0, band));
		vec3 skin = mix(coal.rgb, amber.rgb, smoothstep(0.04, 0.36, band));
		skin = mix(skin, honey.rgb, lit * 0.71);
		skin = mix(skin, amber.rgb * vec3(0.97, 0.57, 0.51), smoothstep(0.73, 1.0, band) * 0.81);
		vec3 heart = mix(amber.rgb, mix(honey.rgb, core.rgb, 0.49), smoothstep(0.04, 0.46, band));
		heart = mix(heart, honey.rgb, smoothstep(0.64, 1.0, band));
		fire_tone = mix(skin, heart, step(0.38, kind));
	}
}

void fragment() {
	ALBEDO = mix(fire_tone, core.rgb, 0.55 * absorption);
}
