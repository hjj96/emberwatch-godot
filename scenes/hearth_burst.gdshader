shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;

#include "res://scenes/hearth_terrain.gdshaderinc"
uniform float radius;
uniform float age;
uniform float intensity;
varying vec4 fire;

void vertex() {
	vec2 lane = VERTEX.xz;
	vec2 side = vec2(-lane.y,lane.x);
	float seed = UV2.x;
	float shift = UV2.y;
	float tip = UV.y;
	float width = UV.x;
	float bloom = smoothstep(4.5,8.,radius);
	float spread = min(1.,radius*.14);
	if (VERTEX.y < .5) {
		// Golden radial cuts fan out in the wake.
		float len = (.2+shift*shift*2.3)*bloom;
		float at = radius-1.6;
		VERTEX.xz = lane*(at-tip*len)+side*(.075*width*spread+tip*.05);
		VERTEX.y = .12+.13*seed;
		fire = vec4(1.,.48,.055,(1.-tip)*bloom*(.08+seed*.49));
	} else if (VERTEX.y < 1.5) {
		// Flame facets lean outward, leaving openings between high crests.
		float flicker = .66+.33*sin(20.*age+seed*TAU);
		float lift = (.32+seed*seed*1.64)*flicker;
		VERTEX.xz = lane*(radius-.33*shift+tip*.64*lift)+side*((.15+.19*seed)*width*spread+tip*(seed-.5)*.81);
		VERTEX.y = .08+tip*lift;
		fire = vec4(1.,.53-.40*tip,.036,(1.-tip*tip)*.91);
	} else {
		// Hot sparks follow short ballistic arcs above the moving front.
		float t = fract(age*1.86+shift);
		float h = 4.*t*(1.-t);
		VERTEX.xz = lane*(radius+t*(seed*3.1-1.75)+tip*.23)+side*(.059*width+.41*t);
		VERTEX.y = .19+h*(.6+seed*1.95)+tip*.15;
		fire = vec4(1.,.70,.20,h);
	}
	fire.a *= intensity*smoothstep(.1,1.6,radius);
	VERTEX.y += surface_delta(VERTEX.xz,MODEL_MATRIX[3].xyz);
}

void fragment() {
	ALBEDO = fire.rgb;
	ALPHA = fire.a;
}
