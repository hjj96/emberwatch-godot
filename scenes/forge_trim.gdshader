shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 enamel : source_color;
// Mirrors Surface in forge_trim.gd. Only the two stock cannon profiles
// use the bore treatment. Exotic launchers keep their sculpted mouths.
uniform int finish = 0;
uniform vec2 ignition = vec2(0.0,1.0);
const int FRAME = 0;
const int LUMINOUS = 1;
const int LIMB = 2;
const int CANNON = 3;
const int BASE_CANNON = 4;
const int MEDALLION = 5;
const int ARM = 6;
const int ROTOR = 7;
varying vec3 local;
varying vec2 pulse;
varying float bore;
varying float crest;

void vertex() {
	local = VERTEX;
	pulse = INSTANCE_CUSTOM.xy;
	crest = INSTANCE_CUSTOM.z;
	// Normals point back towards the axis inside the flared muzzle.
	float centre = finish == BASE_CANNON ? .30 : 1.26;
	bore = 1.0 - smoothstep(-.23,.04,dot(VERTEX.xy - vec2(0,centre),NORMAL.xy));
}

void fragment() {
	vec3 ink = COLOR.rgb;
	vec3 albedo = OUTPUT_IS_SRGB ? mix(ink,sqrt(ink),.39) : ink;
	vec3 light = vec3(0.0);
	float polish = 0.15;
	float rim = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0),2.0);
	if (finish == MEDALLION) {
		albedo = ink;
		light += ink * .11;
		polish = .69;
		if (UV.y > 0.0) {
			albedo = enamel * .35;
			float fill = smoothstep(local.y - .16,local.y + .16,pulse.y * 1.9 - .95);
			light = enamel * UV.y * (.12 + fill * .83 + pulse.x * 1.48);
		}
	} else if (finish == LUMINOUS) {
		// Keep the low-poly facets visible even on self-lit gems and coals.
		albedo *= .24;
		light = (OUTPUT_IS_SRGB ? mix(ink,sqrt(ink),.34) : ink) * (.78 + .19 * NORMAL.y);
		light *= .64 + .36 * ignition.y + rim * .29;
		light += ignition.x * (albedo * 2.85 + enamel * .34);
	} else {
		// Linear vertex pigments are shared across the three chassis.
		bool oak = ink.r > .07 && ink.r < .54 && ink.g < ink.r*.67 && ink.g > ink.r*.35 && ink.b < ink.g*.72;
		bool iron = ink.r < .11 && ink.g > ink.r && ink.b > ink.r;
		bool brass = ink.r > .54 && ink.r < .65 && ink.g > .24 && ink.g < .34;
		if (oak) {
			float grain = 62.0 * (local.y + local.z*.14) + 1.4 * sin(local.x*7.0 + local.z*6.0);
			float detail = 1.0 - smoothstep(.9,3.0,fwidth(grain));
			albedo *= .99 + detail * .058 * sin(grain);
			bool limb = finish == LIMB && (local.y > 1.3 || (local.y > .28 && local.y < .68));
			bool arm = finish == ARM && abs(local.x) < .14;
			if (limb || arm || (ink.r > .15 && local.z < -.10 && local.y > .15 && local.y < .72)) {
				float d = arm ? abs(local.z + .28) : abs(abs(local.x) - (limb ? .59 : .56));
				if (d < .135) {
					bool border = d > .09;
					albedo = border ? vec3(.92,.56,.19) : enamel * .45;
					polish = .68;
					light += albedo * .27 + enamel * ignition.x * .91;
				}
			}
		} else if (iron) {
			polish = .72;
			albedo *= vec3(1.0,1.14,1.39);
			light += vec3(.015,.032,.055);
			if ((finish == CANNON || finish == BASE_CANNON) && local.z < 0.0 && ink.r < .071) {
				float mouth = 1.0 - smoothstep(-1.11,-.66,local.z);
				float band = 1.0 - smoothstep(.024,.043,abs(local.z + .79));
				albedo *= 1.0 - bore * .89;
				polish *= 1.0 - bore;
				light += enamel * (bore * (.27 * mouth + .36 * band) + .64 * band * (1.0 - bore));
				light += enamel * ignition.x * (band + 1.14 * bore);
			} else if (finish == ROTOR) {
				float hoop = 1.0 - smoothstep(.024,.043,abs(local.z + 1.14));
				light += enamel * (hoop * .61 + ignition.x * .57);
			}
		} else if (brass) {
			polish = .77;
			albedo *= vec3(1.13,1.19,1.03);
			light += vec3(.093,.042,.012);
		}
	}
	// Preserve the close-up materials. Overhead, rake the exposed metal
	// and moving edges with the same enamel as the crest below the gun.
	if (PROJECTION_MATRIX[3][3] > .5) {
		if (finish == MEDALLION && crest > .5) {
			if (UV.y > .9) {
				light += enamel * .58 + vec3(.075);
			} else if (UV.y > .0) {
				light *= .53;
			}
		} else if (finish != MEDALLION) {
			float exposed = smoothstep(.18,.92,NORMAL.y + .38);
			float weapon = (finish == FRAME) ? .13 : .38;
			light += enamel * (rim * weapon + exposed * polish * .23);
			light += vec3(.08,.11,.15) * rim * exposed;
			if (finish == LUMINOUS) { light += .17*enamel; }
		}
	}
	ALBEDO = albedo;
	METALLIC = polish * .31;
	ROUGHNESS = .87 - polish * .65;
	EMISSION = light + rim * albedo * (.11 + .43 * polish);
}
