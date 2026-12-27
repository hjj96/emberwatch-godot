shader_type spatial;
render_mode world_vertex_coords, diffuse_burley, specular_schlick_ggx;

// Keep the authored material colours on both real resources and forest batches.
uniform vec4 bark_and_needles : source_color = vec4(1.0);
uniform bool vertex_tint = false;
uniform bool batched = false;
uniform float wind_roughness = 0.88;
// Captures can override the wind without advancing a siege.
uniform float scene_clock=-1.;
varying float green;
uniform float wind_clock = -1.0;

void vertex() {
	float t = wind_clock>=.0 ? wind_clock : (scene_clock>=.0 ? scene_clock : TIME);
	vec3 center = MODEL_MATRIX[3].xyz;
	float root = batched ? INSTANCE_CUSTOM.r : center.y;
	float full_height = batched ? INSTANCE_CUSTOM.g : 4.7;
	float h = clamp((VERTEX.y - root - 0.42) / max(full_height - 0.42, 0.5), 0.0, 1.0);
	float phase = batched ? INSTANCE_CUSTOM.b : dot(center.xz, vec2(0.13, 0.18));
	float enabled_for_tree = batched ? INSTANCE_CUSTOM.a : 1.0;
	// All pieces of a tree share a stable phase. Change only green needles,
	// keeping bark, stumps and non-tree instances at their authored colour.
	vec3 base = bark_and_needles.rgb * (vertex_tint ? COLOR.rgb : vec3(1.0));
	float needles = smoothstep(0.002, 0.045, base.g - base.r) * enabled_for_tree;
	float tone = fract(phase * 11.31);
	vec3 tint = mix(vec3(0.76, 1.04, 1.48), vec3(1.02, 1.17, 1.16), tone);
	vec3 canopy = base * tint + vec3(0.016, 0.044, 0.055) * (0.65 + 0.70 * h);
	green=needles;
	canopy*=.81+.22*h+.16*clamp(NORMAL.y,.0,1.);
	COLOR.rgb=mix(base,canopy,needles);
	// Shared gust travels through crowns. The root and foot of the trunk never move.
	float gust = sin(t * 0.87 + phase) * 0.82 + sin(t * 1.83 + phase * 1.71 + h * 0.68) * 0.18;
	float eddy = sin(t * 1.11 + phase + 1.8);
	vec2 sway = vec2(0.180 * gust + 0.038 * eddy, 0.093 * gust - 0.032 * eddy) * enabled_for_tree;
	VERTEX.xz += sway * h * h;
	NORMAL.y -= dot(NORMAL.xz, sway) * h * 0.43;
	NORMAL = normalize(NORMAL);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = wind_roughness;
	SPECULAR=.27;
	RIM=.43*green;
	RIM_TINT=.69;
}
