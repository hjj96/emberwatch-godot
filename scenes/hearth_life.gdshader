shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float fire_clock = 0.0;
uniform float vitality = 1.0;
uniform float absorption = 0.0;
uniform vec4 coal : source_color = vec4(.96,.2,.04,1.);
uniform vec4 amber : source_color = vec4(1.,.44,.023,1.);
uniform vec4 honey : source_color = vec4(1.,.741,.16,1.);
uniform vec4 core : source_color = vec4(1.,.947,.535,1.);
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
varying float heat;
varying vec3 plume;

void vertex() {
	float seed = COLOR.r;
	float start = COLOR.g;
	float kind = COLOR.b;
	float h = COLOR.a;
	float phase = seed * TAU;
	float clock = fire_clock;
	plume=VERTEX;
	if (kind > 0.85) {
		// Finite miniature sparks: rise, peel sideways, and shrink away
		// before looping. The source geometry is a tiny 3D octahedron.
		float rate = mix(.51, .85, seed);
		float life = fract(clock * rate + start);
		float birth = smoothstep(.0, .095, life);
		float fade = 1.0 - smoothstep(.56, 1., life);
		float angle = phase + .6 * sin(clock * 2.0 + phase);
		vec2 side = vec2(cos(angle), sin(angle));
		float size = birth * fade * mix(.4, 1., vitality);
		VERTEX *= vec3(size * .78, size * mix(1., 2.25, life), size * .78);
		VERTEX.y += .44 + (.9 + life * (1.35 + seed * 1.05)) * life * (.55 + vitality * .45);
		VERTEX.xz += side * (.61 + life * life * .62) + vec2(.45,.1) * life * life;
		heat = (.66 + .33 * seed) * birth * fade;
	} else {
		// A rolling bulge travels along each flame, tapering into a leeward hook.
		float wave = clock * (6.2 + seed) - h * 6.4 + phase;
		float pulse = .9 + .09 * sin(wave) + .07 * sin(clock * 10.1 + phase * 1.37);
		float yaw = clock * 3.05 + phase - h * 5.4;
		float y_strength = mix(.3, 1., vitality);
		vec2 peel=vec2(sin(yaw)*.29+.15,cos(yaw*.84)*.21);
		peel+=vec2(.17,.08)*sin(wave*.65+phase)*h;
		VERTEX.xz += peel * h * y_strength;
		VERTEX.xz *= .97 + pulse * .18 - .28 * h;
		VERTEX.y = .44 + (VERTEX.y - .44) * pulse * y_strength * (1.0 + .28 * absorption);
		// The hot sheets poke through the cooler orange outer tongues.
		heat = .8 + .51 * kind - .86 * h + .09 * sin(wave) + .17 * (start - .5);
	}
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	// Two speeds of rising flame, anchored to the undistorted tongue.
	vec2 p=vec2(plume.x+plume.z*.71,plume.y);
	vec3 soot=texture(brush,p*vec2(.47,.21)-vec2(.05,.46)*fire_clock).rgb-.5;
	float curl=texture(brush,p*vec2(.87,.41)-vec2(-.024,.73)*fire_clock+.11*soot.rb).r-.5;
	float t=heat-.13*(1.-abs(dot(VIEW,n)))+.21*absorption;
	t+=(soot.r*.58+curl*.32+soot.b*.41)*smoothstep(.42,.91,p.y);
	vec3 tone = mix(coal.rgb, amber.rgb, smoothstep(.07,.27,t));
	tone = mix(tone, honey.rgb, smoothstep(.36,.51,t));
	tone = mix(tone, core.rgb, smoothstep(.65,.82,t));
	ALBEDO = tone * (.67 + .33 * smoothstep(.0,.56,vitality) + .11 * absorption);
}
