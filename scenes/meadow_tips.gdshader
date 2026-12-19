shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert, specular_disabled;
uniform vec4 root_color : source_color = vec4(.312,.438,.263,1.0);
uniform vec4 tip_color : source_color = vec4(.447,.544,.317,1.0);
uniform float wind_clock = -1.0; // Negative uses the game clock; nonnegative is for matching capture frames.
varying float tone;
varying vec3 leaf_world_normal;

void vertex() {
	vec3 center=MODEL_MATRIX[3].xyz;
	vec3 camera=CAMERA_POSITION_WORLD;
	vec3 back=INV_VIEW_MATRIX[2].xyz;
	// A steep third-person look still uses perspective tile culling.
	float top_down=step(.5,PROJECTION_MATRIX[3].w)*smoothstep(.72,.90,back.y);
	vec2 focus=camera.xz-back.xz*(camera.y-center.y)/max(back.y,.27);
	float range=mix(distance(camera,center),distance(focus,center.xz),top_down);
	// A perspective tile is range-culled at 53 m from its bounds centre.
	// Its outer tufts can be almost 12 m nearer, so fade them onto the painted
	// lawn before that tile can switch. The overhead batch keeps its own range.
	float width=1.0-smoothstep(mix(27.0,28.0,top_down),mix(41.0,49.0,top_down),range);
	float height=1.0-smoothstep(mix(23.0,30.0,top_down),mix(41.0,50.0,top_down),range);
	vec3 offset=VERTEX-center;
	VERTEX=center+offset*vec3(width,height,width);
	VERTEX.y=center.y+min(offset.y,0.0)+max(offset.y,0.0)*height;
	float h=UV.y;

	// One low wave runs across entire clumps. Only the upper blade responds
	// to the quicker crosswind, and the buried feet have exactly zero motion.
	float t=wind_clock<0.0 ? TIME : wind_clock;
	vec2 wind=vec2(.92,.39);
	vec2 crosswind=vec2(-wind.y,wind.x);
	float along=dot(center.xz,wind);
	float across=dot(center.xz,crosswind);
	float crest=.5+.5*sin(along*.30-t*1.20+.50*sin(across*.20-t*.43));
	float gust=crest*crest;
	float bend=(.014+.110*gust)*h*h;
	float tip=smoothstep(.43,1.0,h);
	float sway=.031*(.42+.58*gust)*tip*tip*sin(along*.99+across*.47-t*2.65);
	vec2 wind_bend=(wind*bend+crosswind*sway)*width;
	VERTEX.xz+=wind_bend;

	// A smooth fold gives either side of the leaf its own soft facing,
	// without turning the canopy into a pattern of dark cut-outs.
	vec2 lean=offset.xz/max(length(offset.xz),.15);
	vec2 side=vec2(-lean.y,lean.x)*(UV.x-.5)*.40;
	vec2 turn=-lean*(.15+.34*h)+side-wind_bend*.51;
	leaf_world_normal=normalize(vec3(turn.x,1.0,turn.y));
	tone=.14+.74*smoothstep(.02,.91,h)+.038*smoothstep(.16,.84,UV.x);
}

void fragment() {
	NORMAL=normalize((VIEW_MATRIX*vec4(leaf_world_normal,0.0)).xyz);
	ALBEDO=mix(root_color.rgb,tip_color.rgb,tone);
	ROUGHNESS=1.0;
}
