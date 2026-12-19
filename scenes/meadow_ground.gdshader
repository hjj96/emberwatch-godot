shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float span = 208.0;
uniform vec4 cool_sward : source_color = vec4(0.275, 0.425, 0.270, 1.0);
uniform vec4 warm_sward : source_color = vec4(0.438, 0.532, 0.296, 1.0);
uniform vec4 leaf_sun : source_color = vec4(0.53, 0.619, 0.365, 1.0);
varying vec3 world_p;
void vertex() { world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p=world_p.xz;
	vec3 zone=texture(coverage,p/span+0.5).rgb;
	vec3 paint=texture(brush,p/17.0).rgb;
	vec3 broad=texture(brush,mat2(vec2(.83,.56),vec2(-.56,.83))*p/68.0+vec2(.73,.09)).rgb;
	float route=smoothstep(.15,.55,zone.g);
	float yard=smoothstep(12.4,17.4,max(abs(p.x),abs(p.y)));
	float pasture=(1.0-smoothstep(.04,.44,zone.b))*yard;
	float weight=pasture*mix(.10,1.0,smoothstep(.04,.64,zone.r)*route);
	float shade=smoothstep(.23,.82,paint.r*.40+broad.r*.60);
	float clump=smoothstep(.47,.66,paint.r*.65+broad.b*.35);
	vec3 turf=mix(cool_sward.rgb,warm_sward.rgb,.08+shade*.71+clump*.14);
	// A subtle travelling band passes over whole groups; no per-pixel sparkle.
	float breeze=smoothstep(.18,.83,sin(p.x*.22+p.y*.10+1.6*paint.b-TIME*.9)*.5+.5);
	turf=mix(turf,leaf_sun.rgb,breeze*clump*.085);
	turf*=1.0+(paint.g-.5)*.62;
	// Vertex paint is the underlying authored terrain, never a replacement plane.
	vec3 substrate=COLOR.rgb*(.98+.11*(paint.r-.5));
	ALBEDO=mix(substrate,mix(substrate,turf,.87),weight);
	ROUGHNESS=1.0;
}
