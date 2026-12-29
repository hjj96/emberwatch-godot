shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// Follow the actual masonry, stepped wall joints and mounted tower plinths.
uniform int severity;
uniform bool platform;
uniform float height;
// Negative when idle. Active materials share the radar's sampled phase.
uniform float alarm = -1.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Jagged, tapered cleft with two short branches and daylight on one lip.
float cleft(vec2 p) {
	float y = p.y;
	float u = clamp(y, 0.0, 1.0);
	float x = p.x + .04*(abs(fract(7.0*u)*2.0-1.0)-.5);
	float seam = mix(.015, -.072, min(u * 3.8, 1.0))
		+ .15 * clamp((u - .26) / .16, 0.0, 1.0)
		- .17 * clamp((u - .42) / .33, 0.0, 1.0)
		+ .18 * max(0.0, (u - .75) / .25);
	float cleave = max(abs(x - seam) - (.007 + .018 * u), abs(y-.5) - .50);
	float fork = max(abs(x + .072 + (y-.26)*.96) - .011, abs(y-.35) - .09);
	float spur = max(abs(x + .092 - (y-.75)*1.7) - .014, abs(y-.67) - .08);
	return min(cleave, min(fork, spur));
}

void fragment() {
	vec2 p = local.xy;
	if (platform) {
		// Wrap each face of the octagonal plinth. The rotating weapon is a
		// separate mesh and never inherits the cracks or their UV frame.
		p.x = abs(local.x)>abs(local.z) ? local.z : local.x;
	}
	float pixel = min(.048, .43 * length(fwidth(local)));
	float top = height;
	float rough = platform ? .65 : .95;
	float d = severity > 0 ? cleft((p - vec2(.41, .09)) / vec2(rough, severity == 1 ? top*.56 : top-.09)) : 1.0;
	if (severity >= 2) {
		d = min(d, cleft((p - vec2(-.51, .03)) / vec2(-rough, top*.93)));
	}
	if (severity >= 3) {
		d = min(d, cleft((p - vec2(.09, .014)) / vec2(rough*.88, top*.48))-.006);
		if (!platform) {
			d = min(d, cleft((p - vec2(-.12, top*.32)) / vec2(-rough, top*.66)));
		}
		// Fractures break through the upper courses and across the cap,
		// so the collapse still reads from the overhead camera.
		if (platform) {
			d = min(d, cleft((p - vec2(-.075, top*.42)) / vec2(-.95, top*.58)));
		}
		if (!platform && local.y > top-.048) {
			vec2 cap = vec2(local.x, local.z*2.+.5);
			d = min(d, cleft(cap - vec2(.54,0)));
		}
		d -= .011;
	}
	float edge = severity >= 3 ? .016 : .009;
	if (alarm < 0.0 && d > edge + pixel) { discard; }
	vec3 lip = vec3(.85,.79,.67);
	vec3 core = vec3(.068,.054,.059);
	vec3 seam = mix(core, lip, smoothstep(-.003, edge+.005, d)*.68);
	float wear = (1.0 - smoothstep(edge-pixel,edge+pixel,d)) * .95;
	// A red rim and two narrow hot courses leave the slate and cracks
	// visible through a hit. No extra light is cast on adjacent towers.
	float flare = 0.0;
	vec3 signal = vec3(0.0);
	if (alarm >= 0.0) {
		float band = min(abs(local.y - height + .04), abs(local.y-.30));
		float hot = 1.0 - smoothstep(.018,.080,band);
		float rim = pow(1.0-abs(dot(normalize(NORMAL),VIEW)),2.);
		flare = clamp(.12+.13*alarm + rim*.42 + hot*.62,0.0,.93);
		signal = mix(vec3(1.0,.13,.075),vec3(1.0,.71,.22),hot*(.5+.5*alarm));
	}
	vec3 tint = mix(signal, seam, wear);
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
	ALPHA = max(wear,flare);
}
