shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D brush : filter_linear_mipmap,repeat_enable;
uniform vec4 root_color : source_color = vec4(.298,.423,.244,1.0);
uniform vec4 tip_color : source_color = vec4(.442,.523,.296,1.0);
varying float tone;
varying vec3 leaf_world_normal;
varying float leaf_root;
void vertex(){
	vec3 center=MODEL_MATRIX[3].xyz;
	vec3 cam=CAMERA_POSITION_WORLD;
	vec3 back=INV_VIEW_MATRIX[2].xyz;
	float top_down=smoothstep(.72,.90,back.y);
	// Lateral distance from the overview's ground focus. Camera height is
	// not leaf distance: the old 39m Euclidean cutoff erased the entire fort.
	vec2 focus=cam.xz - back.xz * (cam.y - center.y) / max(back.y,0.27);
	float range=mix(distance(cam,center),distance(focus,center.xz),top_down);
	float width=1.0-smoothstep(mix(27.0,28.0,top_down),mix(51.0,49.0,top_down),range);
	float height=1.0-smoothstep(mix(23.0,30.0,top_down),50.0,range);
	vec3 offset=VERTEX-center;
	VERTEX=center+offset*vec3(width,height,width);
	float h=UV.y;
	float wave=sin(center.x*.23+center.z*.13-TIME*1.27+.32*sin(center.z*.34-TIME*.48));
	VERTEX.xz+=vec2(.079,.029)*(h*h*wave*width);
	// Keep broad, matte blades but give each leaning leaf a small facing.
	// A ridge towards one edge gives the folded silhouette its own shading.
	vec2 lean=offset.xz/max(length(offset.xz),.14);
	vec2 fold=vec2(-lean.y,lean.x)*(UV.x-.5)*.38;
	leaf_world_normal=normalize(vec3(-lean.x*(.16+.34*h)+fold.x,1.0,-lean.y*(.16+.34*h)+fold.y));
	leaf_root=1.0-smoothstep(.03,.58,h);
	float field=textureLod(brush,center.xz/17.0,2.0).r;
	tone=clamp(smoothstep(.18,.85,field)*.62+h*.37+.03*wave+(UV.x-.5)*.16,.08,.98);
}
void fragment(){
	NORMAL=normalize((VIEW_MATRIX*vec4(leaf_world_normal,0.0)).xyz);
	vec3 stem= root_color.rgb * vec3(1.0-leaf_root*.17,1.0-leaf_root*.13,1.0-leaf_root*.07);
	ALBEDO=mix(stem,tip_color.rgb,tone*.94);
	ROUGHNESS=1.0;
}
