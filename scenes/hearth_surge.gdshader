shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float age;
#include "res://scenes/hearth_terrain.gdshaderinc"
uniform float radius;
uniform float intensity;
varying vec3 seed;
varying float strength;

void vertex() {
	vec2 lane=VERTEX.xz;
	vec2 side=vec2(-lane.y,lane.x);
	float rank=VERTEX.y;
	float s=UV2.x;
	float t=UV2.y;
	seed=vec3(s,t,rank);
	vec3 center;
	float width;
	float height;
	if (rank<.5) {
		float life=clamp((age-.091-.061*s)*1.57,0.,1.);
		float peak=4.*life*(1.-life);
		float spin=.84*life;
		center.xz=(cos(spin)*lane+sin(spin)*side)*(3.13+life*life*2.);
		center.y=.11+peak*(1.68+.72*t);
		width=.94+.54*life;
		height=(2.18+1.77*t)*peak;
		strength=peak*(1.-smoothstep(.42,.88,life));
	} else {
		float trail=(rank-1.)*.9+1.26*s;
		float dist=radius-trail;
		float curl=age*(11.+5.*t)+s*TAU;
		float y=.32+.31*trail+sin(curl)*.23;
		center.xz=lane*(dist+.15*cos(curl))+side*(.4*sin(curl)+.35*age);
		center.y=y;
		width=(1.23+1.61*s)*(.46+smoothstep(.2,8.5,radius)*.64);
		height=width*(.65+.54*t+.18*cos(curl));
		strength=smoothstep(.22,3.8,dist)*(.79-.083*rank);
	}
	strength*=intensity;
	vec2 v=(UV-.5)*vec2(width,height);
	v.x+=(s-.5)*v.y*.57;
	VERTEX=center+transpose(mat3(MODELVIEW_MATRIX))*vec3(v,0.);
	VERTEX.y += surface_delta(VERTEX.xz,MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec2 uv=UV;
	vec2 q=(uv-.5)*2.;
	float heat=seed.z<.5 ? 1. : 1.-smoothstep(.12,3.8,seed.z);
	float twist=age*(2.+seed.y)+seed.x*TAU;
	q.x+=.22*sin(twist+q.y*2.);
	float a=cos(twist);
	float b=sin(twist);
	vec2 field=mat2(vec2(a,-b),vec2(b,a))*q*.16+seed.xy;
	vec3 grain=texture(brush,field+vec2(.0,age*.26)).rgb-.5;
	float billow=texture(brush,field*2.1-grain.rb*.13-vec2(.0,.32*age)).r-.5;
	float shape=length(q)+1.08*grain.r+.81*grain.b+.59*billow;
	float smoke=(1.-smoothstep(.29,.98,shape))*(1.-smoothstep(.75,1.,abs(q.y)));
	float flame=1.-smoothstep(.21,.56,shape+q.y*.24);
	vec3 cool=mix(vec3(.147,.104,.158),vec3(.59,.28,.13),.44+grain.r);
	vec3 fire=mix(vec3(.88,.16,.017),vec3(1.,.57,.14),flame);
	ALBEDO=mix(cool,fire,clamp(heat+.72*grain.r,.0,1.));
	ALPHA=strength*smoke*(.41+.24*heat+.13*flame);
}
