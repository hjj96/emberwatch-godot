shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float clock;
uniform vec2 phase;
uniform float surge;
varying float strength;
varying vec3 tint;

void vertex() {
	float i=float(INSTANCE_ID);
	vec3 seed=fract((i+1.)*vec3(.36739,.28657,.75488));
	float fury=phase.y;
	float t=fract(seed.y+clock*(.48+seed.x*.64));
	float a=seed.z*TAU+clock*.83+t*(1.72+fury);
	float r=.63+.42*seed.x+.19*sin(i+clock*3.)+.9*surge*t;
	vec3 at=vec3(cos(a)*r,.14+t*(.96+seed.z*.84+.83*fury+surge),sin(a)*r);
	float lengthwise=(.27+.11*seed.z)*(1.+fury+surge);
	vec2 v=VERTEX.xy*vec2(.119,lengthwise);
	v.x+=v.y*.31*sin(a);
	float show=step(i,15.)+(1.-step(i,15.))*fury;
	strength=phase.x*show*smoothstep(.0,.11,t)*(1.-smoothstep(.33,1.,t));
	tint=mix(vec3(1.,.51,.088),vec3(1.,.061,.012),fury);
	tint+=seed.x*vec3(.21,.17,.041);
	if (i<2.) {
		// Two warm pools behind the shoulders. Opaque armour occludes them.
		at=vec3(0.,.77,0.)+INV_VIEW_MATRIX[0].xyz*(i-.5)*1.12-INV_VIEW_MATRIX[2].xyz*.27;
		v=VERTEX.xy*vec2(2.6,2.4+surge);
		strength=phase.x*(.27+.15*fury+.28*surge);
	}
	VERTEX=at+(INV_VIEW_MATRIX*vec4(v,0.,0.)).xyz;
}

void fragment() {
	vec2 d=UV*2.-1.;
	float ember=exp(-dot(d,d)*6.);
	ALBEDO=tint;
	ALPHA=strength*ember;
}
