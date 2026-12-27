shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float vitality = 1.0;
uniform float fire_clock = 0.0;
uniform float charge = 0.0;
uniform float absorption = 0.0;
varying float heat;

void vertex() {
	// Contact shade beneath the edge of the inner boulders.
	if (VERTEX.y < .15) {
		COLOR.rgb *= mix(.72, 1., smoothstep(1.13, 1.43, length(VERTEX.xz)));
	}
	float pulse = sin(fire_clock * 5.2 + VERTEX.x * 11.0 + VERTEX.z * 7.0);
	float reflected = VERTEX.y < .15 ? .14 * (1.0 - smoothstep(1.24, 1.81, length(VERTEX.xz))) : .0;
	if (COLOR.a > .95) {
		// One carved rune lights per eighth of a charge. Begin at the south
		// stone facing the player and let a final glint travel around the rim.
		float slot = mod(round(atan(VERTEX.x, VERTEX.z) * 8. / TAU), 8.);
		float level = smoothstep(.0, 1., charge * 8. - slot);
		float chase = pow(.5+.5*cos(fire_clock*4.2-slot*TAU/8.), 4.);
		heat = (.22+.63*level+.52*chase*step(.999,charge)+.55*absorption)*vitality;
	} else {
		heat = max(COLOR.a, reflected) * vitality * (0.95 + 0.12 * pulse + 0.65 * absorption);
	}
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL = dot(n,VIEW) < 0.0 ? -n : n;
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 1.0;
	EMISSION = heat * vec3(1.4, heat * 1.08, heat * heat * .17);
}
