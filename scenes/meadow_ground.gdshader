shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform float span = 208.0;
uniform vec4 low_grass : source_color = vec4(.330,.457,.272,1.0);
uniform vec4 meadow_grass : source_color = vec4(.398,.512,.293,1.0);
varying vec3 world_p;

void vertex() { world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }

void fragment() {
	vec2 p=world_p.xz;
	vec3 zone=texture(coverage,p/span+.5).rgb;
	float habitat=smoothstep(.075,.66,zone.r);
	float path=smoothstep(.22,.46,zone.g);
	float yard=smoothstep(14.20,17.4,max(abs(p.x),abs(p.y)));
	float dry=1.0-smoothstep(.035,.48,zone.b);

	// Two sward values from the map's authored habitat, not scattered
	// pigment islands or a noisy relief map. The modelled leaves catch light.
	vec3 sward=mix(low_grass.rgb,meadow_grass.rgb,habitat);
	vec3 earth=COLOR.rgb;

	// The commonly walked line from spawn to the hearth is subtly pressed.
	// Keep the blend inside this small apron; trail paint and the rest of the
	// build yard stay intact. No brown tint is applied to the green sward.
	float walk=clamp((p.y+.75)/7.0,0.0,1.0);
	vec2 walk_axis=vec2(mix(-.29,.34,walk),mix(-.75,6.25,walk));
	vec2 edge=(p-walk_axis)/vec2(mix(3.35,2.50,walk),2.65);
	float worn=(1.0-smoothstep(.42,1.05,length(edge)))*dry*(1.0-yard);
	float value=dot(earth,vec3(.27,.64,.09));
	vec3 packed=vec3(value*1.118,value*.998,value*.805);
	earth=mix(earth,packed,worn*.60);

	ALBEDO=mix(earth,sward,habitat*path*yard*dry*.92);
	ROUGHNESS=1.0;
}
