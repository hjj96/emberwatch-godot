shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert, specular_disabled;
uniform vec4 root_color : source_color = vec4(.312,.438,.263,1.0);
uniform vec4 tip_color : source_color = vec4(.447,.544,.317,1.0);
varying float tone;
varying vec3 leaf_world_normal;

void vertex() {
	vec3 center=MODEL_MATRIX[3].xyz;
	vec3 camera=CAMERA_POSITION_WORLD;
	vec3 back=INV_VIEW_MATRIX[2].xyz;
	float top_down=smoothstep(.72,.90,back.y);
	vec2 focus=camera.xz-back.xz*(camera.y-center.y)/max(back.y,.27);
	float range=mix(distance(camera,center),distance(focus,center.xz),top_down);
	float width=1.0-smoothstep(mix(27.0,28.0,top_down),mix(51.0,49.0,top_down),range);
	float height=1.0-smoothstep(mix(23.0,30.0,top_down),50.0,range);
	vec3 offset=VERTEX-center;
	VERTEX=center+offset*vec3(width,height,width);
	float h=UV.y;
	float wave=sin(center.x*.23+center.z*.13-TIME*1.27+.32*sin(center.z*.34-TIME*.48));
	VERTEX.xz+=vec2(.079,.029)*(h*h*wave*width);

	// A smooth fold gives either side of the leaf its own soft facing,
	// without turning the canopy into a pattern of dark cut-outs.
	vec2 lean=offset.xz/max(length(offset.xz),.15);
	vec2 side=vec2(-lean.y,lean.x)*(UV.x-.5)*.40;
	vec2 turn=-lean*(.15+.34*h)+side;
	leaf_world_normal=normalize(vec3(turn.x,1.0,turn.y));
	tone=.14+.74*smoothstep(.02,.91,h)+.038*smoothstep(.16,.84,UV.x);
}

void fragment() {
	NORMAL=normalize((VIEW_MATRIX*vec4(leaf_world_normal,0.0)).xyz);
	ALBEDO=mix(root_color.rgb,tip_color.rgb,tone);
	ROUGHNESS=1.0;
}
