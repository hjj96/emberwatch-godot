shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
#include "res://scenes/scene_depth.gdshaderinc"

uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec3 center;
uniform float span;
uniform vec4 blockers[8];
uniform float heights[8];
uniform int count;

void vertex() {
	vec4 focus=PROJECTION_MATRIX*VIEW_MATRIX*vec4(center,1.);
	vec2 scale=vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y)*span;
	POSITION=vec4((focus.xy+VERTEX.xy*scale)/max(.01,focus.w),1.,1.);
}

void fragment() {
	float width=clamp(fwidth(UV.x)*1.65,.004,.05);
	vec4 mask=texture(silhouette,UV);
	if (mask.a<.05) discard;
	vec2 step_x=vec2(width,0.);
	vec2 step_y=step_x.yx;
	float interior=min(min(texture(silhouette,UV-step_x).a,texture(silhouette,UV+step_x).a),
		min(texture(silhouette,UV-step_y).a,texture(silhouette,UV+step_y).a));
	float line=max(0.,mask.a-interior);
	if (line<.02) discard;
	// Sample the closest *visible* opaque surface and compare it to that
	// exact pixel of the pose. The mask never fills the body's interior.
	vec3 view=view_position(SCREEN_UV,INV_PROJECTION_MATRIX);
	float hero=(VIEW_MATRIX*vec4(center,1.)).z+(mask.r/max(mask.a,.05)-.5)*4.;
	if (view.z<hero+.08) discard;
	vec3 point=(INV_VIEW_MATRIX*vec4(view,1.)).xyz;
	float covered=0.;
	for (int i=0;i<count;i++) {
		vec3 gap=point-blockers[i].xyz;
		float radius=blockers[i].w;
		if (gap.y>.015 && gap.y<heights[i] && dot(gap.xz,gap.xz)<radius*radius) covered=1.;
	}
	ALBEDO=vec3(1.,.965,.765);
	ALPHA=.95*line*covered;
}
