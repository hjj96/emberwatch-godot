shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scenes/bestiary/style/gaze.gdshaderinc"

// A bat faces -Z. The orcs and guardian face +Z. Paired sockets in
// one mesh (spider and skeleton) slide together in their original frame.
uniform vec3 radius = vec3(.14,.15,.11);
uniform float inward;
uniform float facing = 1.;
uniform vec3 center = vec3(0.);
uniform float spacing = 0.;
uniform float lid = 0.;
uniform vec4 iris;
varying vec3 local;
varying float toward;

void vertex() {
	float side = sign(VERTEX.x - center.x);
	local = (VERTEX - center - vec3(side*spacing,.0,.0)) / radius;
	local.xz *= vec2(-facing, facing);
	toward = (spacing > 0.) ? side * facing * .096 : inward;
}

void fragment() {
	vec3 dye;
	vec3 light;
	frontier_eye(vec2(local.x - toward, local.y - .111), local.z, iris.rgb, vec2(-.45 * sign(toward),lid), dye, light);
	ALBEDO = dye;
	EMISSION = light;
	ROUGHNESS = .53;
	SPECULAR = .17;
}
