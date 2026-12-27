shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://scenes/scene_depth.gdshaderinc"
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying flat vec3 field;
varying flat float radius;
void vertex() {
	// Advection is continuous across pooled billboards, including a change
	// of instance index when a neighbouring projectile expires.
	vec3 p=MODEL_MATRIX[3].xyz;
	field=vec3(p.x*.219+p.z*.315,p.y*.283-clock*.54,sin(p.x*.63+p.y*.33+clock*.61));
	radius=length(MODEL_MATRIX[0].xyz)*.5;
}
void fragment() {
	vec2 v=UV*2.-1.;
	float d2=dot(v,v);
	if (d2>1.) discard;
	vec2 p=vec2(v.x,v.y+.13*field.z)*.18+field.xy;
	vec3 gust=texture(brush,p).rgb-.5;
	float eddy=texture(brush,p*1.95+gust.rb*.19-vec2(.09,.17)*clock).b-.5;
	float depth=VERTEX.z-view_position(SCREEN_UV,INV_PROJECTION_MATRIX).z;
	float contact=smoothstep(.0,.48*radius+.024,depth);
	float clouds=.44+gust.r+eddy*.94+gust.b*.55;
	float smoke=(1.-smoothstep(.0,.95,d2))*(.21+.65*smoothstep(.0,.86,clouds));
	float edge=1.-smoothstep(.0,.11,abs(d2+.65*gust.r+.53*eddy-.51));
	vec3 tint=COLOR.rgb*(.82+.24*clouds)+.13*edge*vec3(1.,.8,.66);
	ALBEDO=tint;
	ALPHA=smoke*contact*COLOR.a;
}
