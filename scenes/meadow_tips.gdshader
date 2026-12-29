shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D footprints : hint_default_black, filter_linear, repeat_disable;
uniform float footprint_span=104.;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform float span;
uniform float hearth_radius;
uniform vec4 root_color : source_color = vec4(.265,.412,.293,1.0);
uniform vec4 tip_color : source_color = vec4(.498,.579,.326,1.0);
uniform float wind_clock = -1.0; // Negative uses the game clock; nonnegative is for matching capture frames.
uniform float scene_clock=-1.;
uniform vec3 hero;
uniform vec2 wave_origin;
uniform float front;
uniform float power;
varying vec3 blade_color;
varying vec3 leaf_world_normal;

void vertex() {
	vec3 center=MODEL_MATRIX[3].xyz;
	float range=distance(CAMERA_POSITION_WORLD,center);
	// Tiles are culled 53 m from their bounds centre. Fade outer tufts
	// onto the painted lawn up to 12 m earlier to avoid a visible pop.
	float width=1.0-smoothstep(27.0,41.0,range);
	float height=1.0-smoothstep(23.0,41.0,range);
	vec3 offset=VERTEX-center;
	VERTEX=center+offset*vec3(width,height,width);
	VERTEX.y=center.y+min(offset.y,0.0)+max(offset.y,0.0)*height;
	float h=UV.y;

	// The green channel is distance from the centreline as a fraction
	// of nine metres. The seeded fans start 3.2 m out, well past the gravel itself.
	float trail=textureLod(coverage,center.xz/span+.5,0.).g*9.;
	float edge=min(trail-1.75,length(center.xz)-hearth_radius);
	float wear=textureLod(footprints,center.xz/footprint_span+.5,0.).r;
	float press=max(.66*(1.-smoothstep(1.,2.62,edge)),smoothstep(.01,.95,wear));
	// One low wave runs across entire clumps. Only the upper blade responds
	// to the quicker crosswind, and the buried feet have exactly zero motion.
	float t=wind_clock<0.0 ? (scene_clock<0. ? TIME : scene_clock) : wind_clock;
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
	// Flatten stalks radially under the hero and recoil behind the fire front.
	vec2 away=VERTEX.xz-hero.xz;
	float dist=length(away);
	float foot=(1.-smoothstep(.28,1.06,dist))*(1.-smoothstep(.14,.67,hero.y));
	float swash=0.;
	if (power>.001) {
		vec2 radial=center.xz-wave_origin;
		float r=length(radial);
		swash=(1.-smoothstep(.0,1.73,abs(front-r)))*power;
		wind_bend+=radial/max(.01,r)*.28*swash*h*h;
	}
	wind_bend+=away/max(.12,dist)*.18*foot*h*h;
	wind_bend=mix(wind_bend,wind*.22*h*h*width,press);
	VERTEX.xz+=wind_bend;
	VERTEX.y-=max(.0,offset.y)*height*max(.91*press,.62*foot+.27*swash);

	// A smooth fold gives either side of the leaf its own soft facing,
	// without turning the canopy into a pattern of dark cut-outs.
	vec2 lean=offset.xz/max(length(offset.xz),.15);
	vec2 side=vec2(-lean.y,lean.x)*(UV.x-.5)*.40;
	vec2 turn=-lean*(.15+.34*h)+side-wind_bend*.51;
	leaf_world_normal=normalize(vec3(turn.x,1.0,turn.y));
	float tone=.14+.74*smoothstep(.02,.91,h)+.038*smoothstep(.16,.84,UV.x);
	// A fixed hue per clump, independent of wind, time and camera.
	float warmth=fract(dot(center.xz,vec2(.873,.413)))-.5;
	blade_color=mix(root_color.rgb,tip_color.rgb,tone)*(vec3(1.0)+vec3(.21,.08,-.20)*warmth);
	blade_color*=.88+.20*tip+.10*tip*gust;
	blade_color*=1.-.24*press-.23*wear;
	blade_color+=vec3(.62,.27,.03)*swash*tip;
}

void fragment() {
	NORMAL=normalize((VIEW_MATRIX*vec4(leaf_world_normal,0.0)).xyz);
	ALBEDO=blade_color;
	ROUGHNESS=1.0;
}
