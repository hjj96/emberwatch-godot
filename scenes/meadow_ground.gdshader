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

// Fine surface relief is screen derivative filtered. It follows existing terrain
// curvature rather than displacing the ground or casting tiny, shimmering shadows.
vec3 turf_normal(vec3 view_pos, vec3 base_normal, float height, float influence){
	vec3 px=dFdx(view_pos);
	vec3 py=dFdy(view_pos);
	vec3 rx=cross(py,base_normal);
	vec3 ry=cross(base_normal,px);
	float det=dot(px,rx);
	vec3 slope=(dFdx(height)*rx+dFdy(height)*ry)*sign(det);
	return normalize(mix(base_normal, normalize(base_normal*max(abs(det),1e-8)-slope),influence));
}

void fragment(){
	vec2 p=world_p.xz;
	vec3 zone=texture(coverage,p/span+0.5).rgb;
	vec3 paint=texture(brush,p/17.0).rgb;
	vec3 broad=texture(brush,mat2(vec2(.83,.56),vec2(-.56,.83))*p/49.0+vec2(.73,.09)).rgb;
	float route=smoothstep(.22,.46,zone.g);
	float yard=smoothstep(14.20,17.4,max(abs(p.x),abs(p.y)));
	float dry=1.0-smoothstep(.035,.48,zone.b);
	float habitat=smoothstep(.075,.66,zone.r);
	float weight=dry*yard*route*habitat;
	float shade=smoothstep(.22,.81,paint.r*.59+broad.r*.41);
	float clump=smoothstep(.45,.68,paint.r*.72+broad.b*.28);
	vec3 turf=mix(cool_sward.rgb,warm_sward.rgb,.1+shade*.67+clump*.13);
	float breeze=smoothstep(.15,.83,sin(p.x*.22+p.y*.10+1.6*paint.b-TIME*.9)*.5+.5);
	turf=mix(turf,leaf_sun.rgb,breeze*clump*.10);

	// One additional seamless sample: soft mats of compressed sod under the 3D leaves.
	// Broad pigment islands stay visible down the slope. Fine strokes fade smoothly
	// with distance, while the actual path and building footprints keep clear edges.
	vec3 tuft=texture(brush,mat2(vec2(.971,.239),vec2(-.239,.971))*p/7.6+vec2(.37,.81)).rgb;
	float pocket=smoothstep(.29,.72,tuft.r*.81+paint.b*.19);
	float close_detail=1.0-smoothstep(16.0,33.0,length(VERTEX));
	float crest=smoothstep(.47,.67,tuft.r)*smoothstep(.40,.64,tuft.b);
	float strokes=(paint.g-.5)*.25+(tuft.g-.5)*.11;
	float pigment=.91+.105*pocket+crest*.037;
	turf*=mix(1.0,pigment,.57+.43*close_detail)+strokes*close_detail;
	turf=mix(turf,turf*vec3(.86,.95,1.14),(.24+.08*close_detail)*(1.0-pocket));

	// The lawn under the fort reads like short packed earth, not empty green plastic.
	// Keep it quiet; on the road and shoreline retain the actual authored paint.
	vec3 substrate=COLOR.rgb*(.98+.11*(paint.r-.5));
	float short_sward=dry*(1.0-yard)*(.48+.52*route);
	float compressed=.78*pocket+.22*broad.r;
	substrate*=1.0+((compressed-.5)*.212+(tuft.g-.5)*.033*close_detail)*short_sward;
	substrate=mix(substrate,substrate*vec3(1.13,1.022,.92),
		smoothstep(.47,.80,tuft.r*.58+paint.r*.42)*short_sward*.60);
	// Footfall wears the shared camp lawn unevenly. The outside edge feathers
	// into short vegetation instead of painting a circular dirt decal.
	vec2 camp=(p-vec2(.25,2.7))/vec2(8.5,8.0);
	float camp_edge=length(camp)+.26*(broad.r-.5)+.22*(tuft.b-.5)+.13*(paint.r-.5);
	float wear=(1.0-smoothstep(.31,1.14,camp_edge))*dry*(1.0-yard);
	float shade_luma=dot(substrate,vec3(.27,.64,.09));
	vec3 worn=vec3(shade_luma*1.21,shade_luma*.985,shade_luma*.74);
	worn*=.92+.19*compressed+.10*(tuft.g-.5)*close_detail;
	substrate=mix(substrate,worn,wear*.72);
	ALBEDO=mix(substrate,mix(substrate,turf,.93),weight);
	float relief=(pocket*.047+crest*.014)+(paint.g-.5)*.014;
	NORMAL=turf_normal(VERTEX,NORMAL,relief,close_detail*(weight+.32*short_sward));
	ROUGHNESS=1.0;
}
