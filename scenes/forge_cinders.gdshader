shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying vec3 source;
varying flat float phase;

void vertex() {
	source=VERTEX;
	phase=dot(MODEL_MATRIX[3].xyz,vec3(.73,.23,.55));
	float t=clock*5.+phase;
	// Break up the sphere silhouette as the smoke rolls over the hot core.
	float bulge=sin(t+source.x*13.)*cos(t*.84+source.y*12.)*sin(t*.72-source.z*17.);
	VERTEX*=1.+bulge*.17;
}
void fragment() {
	vec2 uv=source.xy+source.z*vec2(-.52,.41);
	vec2 advection=vec2(.08,-.32)*clock+phase*.14;
	vec3 smoke=texture(brush,uv*.45+advection).rgb;
	float boil=texture(brush,uv*.86+smoke.rb*.18+advection*1.52).r;
	float crest=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
	float fuel=COLOR.a;
	float temp=smoke.r*.53+.37*boil+.24*source.y+.38*fuel-.21*crest;
	vec3 ash=COLOR.rgb*vec3(.27,.16,.41);
	vec3 glow=mix(ash,COLOR.rgb,smoothstep(.35,.68,temp));
	glow=mix(glow,vec3(1.,.82,.33),smoothstep(.76,.97,temp));
	glow+=vec3(.47,.18,.012)*smoothstep(.62,.84,smoke.b+boil*.23)*fuel;
	ALBEDO=glow*(.86+.25*fuel);
}
