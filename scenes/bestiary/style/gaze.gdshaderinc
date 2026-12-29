// Normalized in the eye's own frame, +Y up, the front hemisphere is positive.
// A single highlight survives downsampling. At distance leave the broad dark
// iris intact instead of aliasing the small glint across the entire eye.
void frontier_eye(vec2 p, float front, vec3 iris, vec2 lid, out vec3 dye, out vec3 light) {
	vec2 q = p * vec2(1.0, .86);
	float aa = clamp(length(fwidth(q)) * .45, .012, .36);
	float r = length(q);
	float opening = smoothstep(.05, .55, front);
	float disc = (1.0 - smoothstep(.505-aa, .505+aa, r)) * opening;
	float pupil = 1.0 - smoothstep(.337-aa, .337+aa, length(q - vec2(.0, .064)));
	float lower = 1.0 - smoothstep(-.50, .26, p.y);
	vec3 shell = mix(vec3(1.,.945,.799), vec3(.51,.369,.295), smoothstep(.27, 1., p.y));
	vec3 pigment = mix(vec3(.16,.087,.113), iris, lower * .95);
	pigment = mix(pigment, vec3(.089,.043,.081), pupil);
	float edge = smoothstep(.414-aa, .505+aa, r);
	pigment = mix(pigment, vec3(.141,.074,.086), edge);
	float glint = (1.0 - smoothstep(.133-aa, .133+aa, distance(q, vec2(.144, .203))));
	glint *= opening * (1.0 - smoothstep(.14, .33, aa));
	dye = mix(shell, pigment, disc);
	light = mix(shell * .20, pigment * .31, disc) + vec3(1.,.984,.948) * glint;
	if (lid.y > .0) {
		float seam = p.y - lid.y - lid.x * p.x;
		float brow = smoothstep(-aa,aa,seam);
		dye = mix(dye,vec3(.17,.101,.129),brow);
		light *= 1. - brow;
	}
	if (!OUTPUT_IS_SRGB) {
		dye = pow(dye, vec3(2.2));
		light = pow(light, vec3(2.2));
	}
}
