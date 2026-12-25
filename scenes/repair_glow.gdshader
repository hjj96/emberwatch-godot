shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 contact;
uniform float progress : hint_range(0.0,1.0);
varying vec3 delta_pos;

void vertex() {
	delta_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz - contact;
}

void fragment() {
	// A gold edge rolls across the actual material, leaving a soft mint wake.
	float radius = length(delta_pos);
	float front = mix(.06,3.55,progress);
	float wave = 1.0-smoothstep(0.0,.32,abs(radius-front));
	float wake = 1.0-smoothstep(.12,1.58,abs(radius-front+.48));
	float rim = 1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	float fade = 1.0-smoothstep(.47,1.0,progress);
	ALBEDO = mix(vec3(.24,1.0,.55),vec3(1.0,.85,.39),wave);
	ALPHA = fade * (.065+.10*rim+.19*wake+.33*wave);
}
