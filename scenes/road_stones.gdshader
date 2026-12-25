shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 tint;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float warmth = fract(dot(center.xz,vec2(.719,.381)));
	float tone = fract(dot(center.xz,vec2(-.373,1.791)));
	vec3 rock = mix(vec3(.525,.471,.417),vec3(.69,.555,.389),warmth);
	// The underside is stained with earth. Darken where the rim meets the clay.
	float foot = smoothstep(-.05,.34,VERTEX.y);
	tint = mix(vec3(.278,.187,.134),rock,foot) * (.83+.30*tone);
	// Disappear before the whole tile is culled, even at its nearest corner.
	VERTEX *= 1.0-smoothstep(19.0,33.0,distance(center,CAMERA_POSITION_WORLD));
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
