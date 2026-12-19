shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float span = 208.0;
uniform vec4 cool_sward : source_color = vec4(0.290, 0.418, 0.246, 1.0);
uniform vec4 warm_sward : source_color = vec4(0.448, 0.540, 0.314, 1.0);
uniform vec4 leaf_sun : source_color = vec4(0.518, 0.588, 0.362, 1.0);
varying vec3 world_p;
void vertex() { world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p=world_p.xz;
	vec3 zone=texture(coverage,p/span+0.5).rgb;
	vec3 paint=texture(brush,p/17.0).rgb;
	vec3 broad=texture(brush,mat2(vec2(.83,.56),vec2(-.56,.83))*p/49.0+vec2(.73,.09)).rgb;
	float route=smoothstep(.22,.46,zone.g);
	float yard=smoothstep(14.20,17.4,max(abs(p.x),abs(p.y)));
	float pasture=(1.0-smoothstep(.035,.48,zone.b))*yard;
	float habitat=smoothstep(.075,.66,zone.r);
	float weight=pasture*route*habitat;
	float shade=smoothstep(.22,.81,paint.r*.59+broad.r*.41);
	float clump=smoothstep(.45,.68,paint.r*.72+broad.b*.28);
	vec3 turf=mix(cool_sward.rgb,warm_sward.rgb,.1+shade*.67+clump*.13);
	// A soft breeze travels across broad clumps; clean routes and the build
	// square stay on the original vertex-painted ground.
	float breeze=smoothstep(.15,.83,sin(p.x*.22+p.y*.10+1.6*paint.b-TIME*.9)*.5+.5);
	turf=mix(turf,leaf_sun.rgb,breeze*clump*.10);
	turf*=1.0+(paint.g-.5)*.23;
	vec3 substrate=COLOR.rgb*(.98+.11*(paint.r-.5));
	ALBEDO=mix(substrate,mix(substrate,turf,.93),weight);
	ROUGHNESS=1.0;
}
