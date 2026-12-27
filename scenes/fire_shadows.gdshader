shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
varying float strength;
varying vec2 plane;

void vertex() {
	plane = VERTEX.xz;
	strength = INSTANCE_CUSTOM.x;
}

void fragment() {
	float t = plane.y+.32;
	float x = abs(plane.x);
	float contact=1.-smoothstep(.05,.34,length(vec2(plane.x,t*1.36)));
	float shape=1.-smoothstep(.13-.18*t,.31+.19*t,x);
	shape*=smoothstep(-.105,.0,t)*(1.-smoothstep(.02,.81,t));
	ALBEDO=vec3(.039,.042,.084);
	ALPHA=strength*max(contact,shape);
}
