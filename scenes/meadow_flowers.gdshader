shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert, specular_disabled;
uniform float scene_clock=-1.;
varying vec3 plant_normal;

void vertex() {
	// Keep the roots buried. Wind and colour follow world space across cell edges.
	float h = max(0.0,UV.y);
	float far_blend = smoothstep(25.0,39.0,distance(CAMERA_POSITION_WORLD,VERTEX));
	float wave = sin((scene_clock<0. ? TIME : scene_clock)*1.72-dot(VERTEX.xz,vec2(.52,.28)));
	VERTEX.xz += vec2(.041,.017)*wave*h*h;
	VERTEX.y -= far_blend*(h+.19);
	plant_normal = normalize(NORMAL+vec3(0.,.32,0.));
	COLOR.rgb *= mix(.64,1.05,smoothstep(.01,.46,h));
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX*vec4(plant_normal,0.)).xyz);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
