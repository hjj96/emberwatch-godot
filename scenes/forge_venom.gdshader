shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float clock;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
varying vec3 local;
varying flat float pulse;

void vertex() {
	pulse=clock*6.2+float(INSTANCE_ID)*2.34;
	local=VERTEX;
	// Preserve the volume while drops wobble and elongate in flight.
	float stretch=1.+.17*sin(pulse);
	VERTEX.y*=stretch;
	VERTEX.xz*=inversesqrt(stretch);
}

void fragment() {
	vec3 n=normalize(NORMAL);
	float rim=1.-clamp(dot(n,VIEW),.0,1.);
	vec2 p=local.xy+local.z*vec2(.6,.4);
	vec2 noise=texture(brush,p*.73+vec2(.0,-.055*pulse)).rg-.5;
	float wave=local.y+noise.r*.47+.059*sin(pulse+local.x*6.);
	float acid=1.-smoothstep(-.04,.04,wave-.15);
	float film=1.-smoothstep(.0,.068,abs(wave-.16));
	vec3 dye=mix(vec3(.02,.18,.13),COLOR.rgb,acid*(.77+.39*noise.g));
	float spot=max(.0,dot(n,normalize(vec3(-.44,.64,.78))));
	vec3 sheen=vec3(.89,1.,.51);
	ALBEDO=dye+sheen*(.38*film+.72*rim*rim+pow(spot,24.));
}
