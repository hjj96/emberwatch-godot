shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Open notches, inward teeth and a shadow keyline survive colour-blind
// viewing. The animation is driven by the attack clock, including freezes.
uniform bool pooled = false;
uniform bool conform = false;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform float advance = 0.0;
uniform float spread = 3.14159265;
uniform vec3 warning : source_color = vec3(1.0, .25, .17);
uniform vec3 hot : source_color = vec3(1.0, .84, .47);
uniform vec3 key : source_color = vec3(.22, .035, .075);
varying vec2 offset;
varying flat float urgency;
varying flat float radius;

void vertex() {
	offset = VERTEX.xz;
	radius = length(MODEL_MATRIX[0].xyz);
	urgency = pooled ? COLOR.a : advance;
	if (conform) {
		vec2 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
		float h = textureLod(terrain,p/float(textureSize(terrain,0).x)+.5,0.).r;
		VERTEX.y = h + .11 - MODEL_MATRIX[3].y;
	}
}

void fragment() {
	float r = length(offset);
	float a = atan(offset.x,offset.y+.00001);
	float px = clamp(fwidth(r),.005,.14);
	float w = clamp(.087/radius,.032,.115);
	float inset = 1.-r;
	float edge = smoothstep(-px,px,inset);
	float flank = (spread-abs(a))*r;
	bool sector = spread < 3.14;
	if (sector) edge *= smoothstep(-px,px,flank);
	float segments = radius > 2. ? 24. : 12.;
	float gap = abs(fract(a*segments/TAU+.5)-.5);
	float dash = 1.-smoothstep(.31,.42,gap);
	float rim = (1.-smoothstep(w-px,w+px,inset))*dash;
	if (sector) rim = max(rim,1.-smoothstep(w*.6-px,w*.6+px,flank));
	float theta = abs(fract(a*6./TAU+.5)-.5);
	float tip = .025+w+(.09+.17*urgency);
	float teeth = 1.-smoothstep(tip-px,tip+px,inset+theta*.93);
	teeth *= smoothstep(.035+w-px,.035+w+px,inset);
	float shadow = 1.-smoothstep(w+px,1.82*w+px,inset);
	float heat = smoothstep(.52,1.,urgency);
	vec3 ink = mix(warning,key,shadow*.81);
	ink = mix(ink,mix(warning,hot,heat*.49),rim);
	ALBEDO = mix(ink,hot,teeth);
	ALPHA = edge * max(max(.065+.075*heat,.42*shadow),max(rim,teeth)*.98);
}
