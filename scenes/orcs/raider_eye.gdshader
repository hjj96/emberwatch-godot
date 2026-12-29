shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scenes/bestiary/style/gaze.gdshaderinc"

#include "res://scenes/bestiary/style/batch.gdshaderinc"
uniform vec3 radius = vec3(.14,.15,.11);
uniform float inward;
uniform float facing = 1.;
uniform vec3 center = vec3(0.);
uniform float spacing = 0.;
uniform float lid = 0.;
// This parameter is assigned as a Color. Without the colour hint a duplicated
// ShaderMaterial converts it to the default Vector4 and loses the iris dye.
uniform vec4 iris : source_color;
varying vec3 local;
varying float toward;
varying flat vec4 intent;

void vertex() {
	float side = sign(VERTEX.x-center.x);
	local = (VERTEX-center-vec3(side*spacing,.0,.0)) / radius;
	local.xz *= vec2(-facing,facing);
	toward = (spacing>0.) ? side*facing*.096 : inward;
	intent = read_face(INSTANCE_ID);
}

void fragment() {
	vec3 pigment = OUTPUT_IS_SRGB ? iris.rgb : pow(iris.rgb,vec3(1./2.2));
	ALBEDO = frontier_eye(vec2(local.x-toward,local.y-.083),local.z,pigment,vec2(-.45*sign(toward),lid),intent);
	SPECULAR = 0.;
	ROUGHNESS = 1.;
}
