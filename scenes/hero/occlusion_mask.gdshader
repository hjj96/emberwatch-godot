shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// The square orthographic mask's eye sits four metres behind the torso.
// Project into the same small square even in the perspective chase view.
uniform vec3 chase;
varying float depth;

void vertex() {
	vec3 view=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	depth=view.z+4.;
	if (chase.z<0.) {
		view.xy=(view.xy+chase.xy)*chase.z/min(-.02,chase.z+depth)-chase.xy;
	}
	POSITION=PROJECTION_MATRIX*vec4(view,1.);
}

void fragment() {
	float offset=clamp(.5+depth*.25,0.,1.);
	ALBEDO=vec3(OUTPUT_IS_SRGB ? offset : pow(offset,2.2));
}
