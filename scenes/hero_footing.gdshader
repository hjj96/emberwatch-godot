shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
uniform float height;
uniform vec3 left;
uniform vec3 right;
varying vec2 plane;

void vertex() {
	plane = VERTEX.xz;
}

float sole(vec3 boot) {
	return boot.z * (1.0-smoothstep(.055,.465,distance(plane,boot.xy)));
}

void fragment() {
	float air = smoothstep(.0,1.8,height);
	float shade = 1.0-smoothstep(.045,.78+.23*air,length(plane));
	ALBEDO = vec3(.092,.048,.036);
	ALPHA = shade * mix(.27,.21,air) + max(sole(left),sole(right)) * .34;
}
