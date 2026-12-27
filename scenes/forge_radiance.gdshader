shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;
uniform bool wave;
uniform float clock;
varying flat float phase;
void vertex() {
	phase=sin(dot(MODEL_MATRIX[3].xz,vec2(.71,.34)))*TAU;
}
void fragment() {
	vec2 p=UV*2.-1.;
	float r=length(p);
	float aa=clamp(fwidth(r)*.62,.001,.097);
	if (r>1.) discard;
	float energy;
	float white;
	if (wave) {
		// Pressure spreads in two broken crests, with a bright outer edge
		// anchored to the combat radius and a fading wake just inside it.
		float angle=atan(p.y,p.x+.00001);
		float sweep=angle*5.+phase+clock*3.1;
		float peak=.5+.5*cos(sweep);
		float ripple=.007*sin(23.*angle-clock*8.)+.009*sin(2.*sweep);
		float front=abs(r-.935-ripple);
		float crest=1.-smoothstep(.003,.017+aa,front);
		float after=1.-smoothstep(.0,.012+aa,abs(r-.824-.023*sin(sweep)));
		float inner=smoothstep(.34,.98,r)*(1.-smoothstep(.85,1.,r));
		energy=(.67+.36*peak)*crest+.41*after*peak;
		energy+=inner*(.19+.23*peak)+.3*(1.-smoothstep(.0,.089,front));
		white=crest*peak*.45;
	} else {
		// Narrow, white-hot centre. A broad falloff carries the elemental
		// tint through smoke while preserving the contrast of nearby units.
		float core=exp(-r*r*39.);
		float glow=exp(-r*r*5.1);
		float ray=exp(-abs(p.y)*51.)*exp(-abs(p.x)*4.);
		white=core*.27;
		energy=.64*core+.39*glow+.26*ray;
	}
	ALBEDO=mix(COLOR.rgb,vec3(1.),white);
	ALPHA=energy*COLOR.a;
}
