shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D brush : filter_linear_mipmap,repeat_enable;
uniform vec4 root_color : source_color = vec4(.295,.435,.268,1.0);
uniform vec4 tip_color : source_color = vec4(.475,.560,.314,1.0);
varying float tone;
void vertex(){
	vec2 p=MODEL_MATRIX[3].xz;
	float h=UV.y;
	float far=1.0-smoothstep(22.0,39.0,distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz));
	// Root centred scaling shrinks distant silhouettes into their ground paint. No alpha layers.
	VERTEX*=far;
	float wave=sin(p.x*.26+p.y*.12-TIME*1.35+.32*sin(p.y*.35-TIME*.56));
	vec3 wind=normalize(vec3(.86,0.0,.38));
	VERTEX+=transpose(mat3(MODEL_MATRIX))*wind*(h*h*wave*.10*far);
	NORMAL=vec3(0.,1.,0.);
	float field=textureLod(brush,p/17.0,1.0).r*.45+textureLod(brush,mat2(vec2(.83,.56),vec2(-.56,.83))*p/68.0+vec2(.73,.09),2.0).r*.55;
	tone=clamp(smoothstep(.18,.85,field)*.62+h*.37+.03*wave,.08,.98);
}
void fragment(){NORMAL=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz); ALBEDO=mix(root_color.rgb,tip_color.rgb,tone); ROUGHNESS=1.;}
