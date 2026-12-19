shader_type spatial;
render_mode cull_disabled, unshaded;

uniform float life_time = 0.0;
uniform vec3 ochre : source_color = vec3(.91,.55,.29);
uniform vec3 pale : source_color = vec3(.88,.77,.53);
varying vec4 wing_data;

void vertex() {
	// UV is intrinsic mesh data; compatibility MultiMesh may modulate COLOR.
	wing_data = vec4(UV.x, UV.y, INSTANCE_CUSTOM.y, 1.0);
	if (UV.y > .5) {
		float offset = INSTANCE_CUSTOM.x * TAU;
		float t = life_time;
		float beat = sin(t * mix(25.0,33.0,INSTANCE_CUSTOM.x) + offset);
		float glide = smoothstep(.32,.83,sin(t * 1.65 + offset));
		float fold = clamp(mix(.24 + beat * .85,.1 + beat * .25,glide),-.78,1.08);
		float c = cos(fold);
		float s = sin(fold);
		float side = sign(VERTEX.x);
		VERTEX.xy = mat2(vec2(c,s * side),vec2(-s * side,c)) * VERTEX.xy;
		wing_data.w = .78 + .22 * c;
	}
}

void fragment() {
	vec3 pigment = mix(ochre,pale,wing_data.z);
	vec3 broad = mix(pigment * .71,pigment * 1.12,smoothstep(.04,.5,wing_data.x));
	vec3 hem = mix(vec3(.36,.26,.18),vec3(.39,.34,.23),wing_data.z);
	vec3 paint = mix(broad,hem,smoothstep(.69,.93,wing_data.x));
	ALBEDO = mix(vec3(.21,.149,.106),paint * wing_data.w,wing_data.y);
}
