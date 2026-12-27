shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// One transparent batch. Reuse the fire clock so wisps stay still while paused.
uniform float fire_clock = 0.0;
uniform float vitality = 1.0;
uniform float absorption = 0.0;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
varying vec4 tint;
varying float phase;

void vertex() {
	float seed = COLOR.r;
	phase=seed;
	float beat = sin(fire_clock * 7.7) + .36 * sin(fire_clock * 15.0 + .83);
	vec3 center = vec3(.06, .55 + .59 * vitality, 0.0);
	float width = (1.75 + .064 * beat) * (.44 + .56 * vitality) * (1.0 + .23 * absorption);
	tint = vec4(1.0, .51, .08, .42 + .036 * beat);
	if (seed > 0.0) {
		float age = fract(.46 * fire_clock + seed);
		phase = seed * TAU + age * 5.2;
		float fade = smoothstep(.0, .24, age) * (1.0 - smoothstep(.42, 1.0, age));
		center += vec3(
			.23 * sin(phase) + age * (.64 + .6 * age),
			.58 + 2.82 * age,
			.30 * cos(phase + age));
		width = (.53 + .69 * age) * (.95 + .13 * sin(phase));
		tint = vec4(mix(vec3(.94, .46, .15), vec3(.32, .33, .39), smoothstep(.04, .46, age)), .35 * fade);
	}
	tint.a *= vitality;
	// Vertical screen-space quads keep the same volume under changing camera pitch.
	VERTEX = center + transpose(mat3(MODELVIEW_MATRIX)) * VERTEX * width;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float soft=1.-smoothstep(.0,1.,dot(p,p));
	if (phase>.0) {
		vec2 trail=UV*.36+vec2(phase*.103,-fire_clock*.21);
		vec3 grain=texture(brush,trail).rgb-.5;
		float wisp=texture(brush,trail*1.83+grain.rb*.15-vec2(.0,fire_clock*.23)).r;
		float smoke=.47+.79*grain.r+.48*grain.b+.73*(wisp-.5);
		soft*=smoothstep(.04,.62,smoke);
	}
	ALBEDO = OUTPUT_IS_SRGB ? tint.rgb : pow(tint.rgb, vec3(2.2));
	ALPHA = soft * soft * tint.a;
}
