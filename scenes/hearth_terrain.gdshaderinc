// The wave can start outside the level hearth clearing. Sample the same
// metre grid and bilinear heights as Live.ground(), once per vertex.
uniform sampler2D ground_heights : filter_linear, repeat_disable;
uniform float ground_width;

float surface_delta(vec2 relative, vec3 center) {
	vec2 uv = (center.xz+relative)/ground_width+.5;
	return textureLod(ground_heights,uv,0.).r-center.y;
}
