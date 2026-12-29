shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// Draw after the opaque world, before the translucent spells and labels.
// Depth is the only viewport input; there is no second colour copy here.
#include "res://scenes/scene_depth.gdshaderinc"
uniform sampler2D canopy : repeat_enable, filter_linear_mipmap;
uniform vec3 sunward;
uniform vec2 focus_xz;
uniform float night;
uniform float dusk;
uniform vec2 omen;
uniform float clock;
uniform float fire;
uniform vec2 wave_origin;
uniform float front;
uniform float power;
uniform int light_count;
uniform vec4 lamps[3];
uniform vec4 colors[3];

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}

float distance_to_eye(vec2 uv, mat4 inv) {
	float d = read_depth(uv);
	return -(d*inv[2].z+inv[3].z)/(d*inv[2].w+inv[3].w);
}

// Compare symmetric samples in metres. A flat slope cancels, recesses pick
// up cool shade. The second channel is a narrow light-facing silhouette.
vec2 relief(vec2 center, vec2 delta, float z, mat4 inv, float scale) {
	float a = z-distance_to_eye(center+delta,inv);
	float b = z-distance_to_eye(center-delta,inv);
	float fold = a+b;
	float span = max(abs(a),abs(b));
	float contact = smoothstep(.042*scale,.29*scale,fold) * (1.-smoothstep(.85,2.4,span));
	float edge = smoothstep(.09*scale,.51*scale,-fold) * smoothstep(.06,.68,-a);
	return vec2(contact,edge);
}

// Finite light shafts through gaps above the clearing. Intersect the
// view ray with each beam, cutting it off at the sampled opaque surface.
float shaft(vec3 p, vec3 axis, vec3 closest, float depth, vec2 opening, float radius) {
	vec3 delta=vec3(opening.x,0.,opening.y)-p;
	float t=dot(delta,closest);
	float visible=smoothstep(-radius,radius,t)*(1.-smoothstep(depth-radius,depth+radius,t));
	float x=dot(delta,axis);
	float w=radius*(1.-.24*smoothstep(0.,8.,t));
	float plume=1.-smoothstep(.0,w,abs(x));
	float pair=1.-smoothstep(.05*w,.23*w,abs(x-.71*w));
	float thread=1.-smoothstep(.04*w,.12*w,abs(x+.76*w));
	float shimmer=.9+.1*sin(6.7*x+clock*.79);
	return visible*(plume*.75+pair*.43+thread*.37)*shimmer;
}

void fragment() {
	vec2 uv=SCREEN_UV;
	vec4 view=vec4(view_position(uv,INV_PROJECTION_MATRIX),1.);
	float z=-view.z;
	if (z>145.) discard;
	vec3 p=(INV_VIEW_MATRIX*view).xyz;
	bool ortho=PROJECTION_MATRIX[3].w>.5;
	float ray_length=ortho ? z : length(view.xyz);
	vec3 to_eye=ortho ? INV_VIEW_MATRIX[2].xyz : (CAMERA_POSITION_WORLD-p)/max(.001,ray_length);
	float size=.5*PROJECTION_MATRIX[1].y*VIEWPORT_SIZE.y/(ortho ? 1. : max(z,.15));
	vec2 width=clamp(size,10.,165.)/VIEWPORT_SIZE;
	vec3 dir=normalize(sunward);
	vec2 side=(VIEW_MATRIX*vec4(dir,0.)).xy;
	side/=max(length(side),.0001);
	vec2 along=vec2(-side.y,side.x);
	vec2 a=width*side;
	vec2 b=width*along;
	vec2 small=relief(uv,a*.048,z,INV_PROJECTION_MATRIX,.53)
			+relief(uv,(.5*a+.866*b)*.058,z,INV_PROJECTION_MATRIX,.59)
			+relief(uv,(.5*a-.866*b)*.058,z,INV_PROJECTION_MATRIX,.59);
	vec2 large=relief(uv,(.68*a+.73*b)*.172,z,INV_PROJECTION_MATRIX,1.25)
			+relief(uv,(.68*a-.73*b)*.172,z,INV_PROJECTION_MATRIX,1.25);
	// Retreating an orthographic camera does not move the battlefield.
	// Anchor the mist to the party, even on a bank or at minimum pitch.
	float range_m=ortho ? distance(p.xz,focus_xz) : z;
	float near=1.-smoothstep(20.,40.,range_m);
	float occlusion=(.086*small.x+.057*large.x)*near;
	float rim=(.105*small.y+.014*large.y)*near;
	float alignment=dot(to_eye,dir);
	float sin_sq=max(.0001,1.-alignment*alignment);
	vec3 axis=cross(dir,to_eye)*inversesqrt(sin_sq);
	vec3 closest=(to_eye-dir*alignment)/sin_sq;
	vec2 gust=vec2(.65*sin(clock*.26),.54*cos(clock*.18));
	float shafts=shaft(p,axis,closest,ray_length,vec2(-3.4,3.8)+gust,1.52)
		+.84*shaft(p,axis,closest,ray_length,vec2(-.61,3.41)+gust.yx*.76,.82)
		+.7*shaft(p,axis,closest,ray_length,vec2(4.44,6.32)+gust,2.13)
		+.65*shaft(p,axis,closest,ray_length,vec2(7.36,-.9)-gust.yx,1.2);
	shafts*=smoothstep(.016,.14,sin_sq)*(1.-smoothstep(15.,29.,length(p.xz)));
	float scatter=smoothstep(.72,4.,z)*shafts*(.245+.172*dusk-.132*night);
	float cloud=textureLod(canopy,p.xz*.023-vec2(clock*.007,clock*.002),3.).r;
	float cool=smoothstep(.50,.75,cloud)*.18*(1.-smoothstep(18.,38.,range_m));
	float far_air=smoothstep(ortho ? 15. : 5.5,ortho ? 47. : 36.,range_m);
	float falloff=1.-smoothstep(2.,11.,p.y);
	float fog=far_air*(.17+falloff*.30)*(.76+.31*cloud);
	vec3 haze=mix(mix(vec3(.58,.71,.76),vec3(.86,.48,.41),dusk),vec3(.18,.37,.53),night);
	vec3 source=mix(mix(vec3(1.,.86,.52),vec3(1.,.60,.24),dusk),vec3(.37,.88,1.),night);
	source=mix(source,vec3(1.,.48-.24*omen.y,.18),omen.x);
	haze=mix(haze,vec3(.48,.21,.32),omen.x);
	vec3 shadow=mix(vec3(.054,.095,.154),vec3(.026,.061,.14),night);
	vec3 air=(occlusion+cool)*shadow + source*(scatter+rim*(1.-occlusion)) + fog*haze;
	float opacity=occlusion+cool+scatter*.68+rim*.36+fog;
	// Amber bounce through the air closest to the moving fire.
	float r=length(p.xz);
	float heat=fire*(1.-smoothstep(1.4,5.2,r))*(.044+.10*night);
	if (power>.001) {
		r=length(p.xz-wave_origin);
		heat+=power*(.56*(1.-smoothstep(.0,2.1,abs(r-front)))
			+.16*smoothstep(-.4,.03,front-r)*(1.-smoothstep(.61,4.,front-r)))*near;
	}
	heat*=1.-smoothstep(1.8,4.6,p.y);
	air+=vec3(1.,.32,.048)*heat;
	opacity+=heat*.44;
	// A flash or a glowing shot illuminates the visible column of dust.
	// Cap the segment at the first opaque surface to stop it behind cover.
	for (int i=0;i<light_count;i++) {
		vec3 delta=lamps[i].xyz-p;
		float along_ray=dot(delta,to_eye);
		float radius=lamps[i].w*.54;
		float dist=length(delta-to_eye*clamp(along_ray,.0,ray_length));
		float bulb=1.-smoothstep(.0,radius,dist);
		float behind=smoothstep(-radius*.43,.05,along_ray);
		float glow=min(.56,colors[i].w*.145)*bulb*bulb*behind;
		air+=colors[i].rgb*glow;
		opacity+=glow*.39;
	}
	ALBEDO=air/max(.0001,opacity);
	ALPHA=min(.86,opacity);
}
