shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[0].xyz *= length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX[1].xyz *= length(MODEL_MATRIX[1].xyz);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float rim=clamp(1.0-length(p*vec2(.82,1.2)),0.0,1.0);
	float shape=smoothstep(.04,.62,rim*(.93+.13*sin(UV.y*15.0+UV.x*10.0)));
	ALBEDO=COLOR.rgb;
	ALPHA=COLOR.a*shape;
}
