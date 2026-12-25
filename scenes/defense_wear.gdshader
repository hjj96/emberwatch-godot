shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// A second pass on the actual masonry or timber, including stepped joints.
// The cut follows the original facets, so it cannot float over missing boards.
uniform int severity;
uniform bool timber;
uniform bool platform;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Jagged, tapered cleft with two short branches and daylight on one lip.
float cleft(vec2 p) {
	float y = p.y;
	float u = clamp(y, 0.0, 1.0);
	float x = p.x;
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
	float top = platform ? .68 : (timber ? .89 : 1.72);
	float rough = timber ? .37 : (platform ? .65 : .95);
	float d = cleft((p - vec2(.41, .09)) / vec2(rough, top-.09));
	if (severity >= 2) {
		d = min(d, cleft((p - vec2(-.51, .03)) / vec2(-rough, top*.93)));
	}
	if (severity >= 3) {
		d = min(d, cleft((p - vec2(.09, .014)) / vec2(rough*.88, top*.48))-.006);
		if (!timber && !platform) {
			d = min(d, cleft((p - vec2(-.12, top*.32)) / vec2(-rough, top*.66)));
		}
		d -= .006;
	}
	float edge = timber ? .012 : .009;
	if (d > edge + pixel) { discard; }
	vec3 lip = timber ? vec3(.99,.63,.23) : vec3(.78,.78,.85);
	vec3 core = timber ? vec3(.12,.044,.024) : vec3(.095,.071,.085);
	ALBEDO = mix(core, lip, smoothstep(-.004, .011, d)*.74);
	ALPHA = (1.0 - smoothstep(edge-pixel,edge+pixel,d)) * .90;
}
