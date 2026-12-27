// Orthographic and perspective, including Compatibility's [-1, 1] clip Z.
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;

float read_depth(vec2 uv) {
	float d = textureLod(depth_map,uv,0.).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d*2. - 1.;
#endif
	return d;
}

vec3 view_position(vec2 uv, mat4 inv) {
	vec4 p=inv*vec4(uv*2.-1.,read_depth(uv),1.);
	return p.xyz/p.w;
}
