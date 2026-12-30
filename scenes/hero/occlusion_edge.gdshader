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

// Sample the whole pose at a fixed screen distance, regardless of zoom.
// The second ring supplies a soft falloff without a full-screen blur.
vec4 ring(vec2 uv, float radius) {
	vec2 r=vec2(radius,0.);
	return vec4(texture(silhouette,uv-r).a,texture(silhouette,uv+r).a,
		texture(silhouette,uv-r.yx).a,texture(silhouette,uv+r.yx).a);
}

void fragment() {
	float width=clamp(fwidth(UV.x)*max(1.,VIEWPORT_SIZE.y/720.),.0025,.025);
	vec4 mask=texture(silhouette,UV);
	vec4 near_ring=ring(UV,width*1.15);
	float line=max(0.,max(max(near_ring.x,near_ring.y),max(near_ring.z,near_ring.w))-mask.a);
	float glow=max(0.,dot(ring(UV,width*2.6),vec4(.25))-mask.a);

	// Strengthen only the portion hidden by a foreground enemy.
	if (count>0 && mask.a>.05) {
		float inner=mask.a-min(min(near_ring.x,near_ring.y),min(near_ring.z,near_ring.w));
		vec3 view=view_position(SCREEN_UV,INV_PROJECTION_MATRIX);
		float hero=(VIEW_MATRIX*vec4(center,1.)).z+(mask.r/mask.a-.5)*4.;
		if (inner>.02 && view.z>=hero+.08) {
			vec3 point=(INV_VIEW_MATRIX*vec4(view,1.)).xyz;
			for (int i=0;i<count;i++) {
				vec3 gap=point-blockers[i].xyz;
				float radius=blockers[i].w;
				if (gap.y>.015 && gap.y<heights[i] && dot(gap.xz,gap.xz)<radius*radius) line=max(line,inner);
			}
		}
	}
	float alpha=min(.96,.90*line+.56*glow);
	if (alpha<.015) discard;
	vec3 tint=mix(vec3(.05,.87,1.),vec3(.64,1.,.94),smoothstep(.06,.98,line));
	ALBEDO=OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
	ALPHA=alpha;
}
