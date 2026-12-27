shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;

uniform int tool;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
varying vec3 p;

void vertex() {
	p=VERTEX;
}

void fragment() {
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 sky=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	float band=1.-smoothstep(.044,.27,abs(sky.y+.38*sky.x-.19));
	float grazing=1.-max(0.,dot(n,VIEW));
	float rim=grazing*grazing;
	vec3 base=COLOR.rgb;
	float aa=clamp(length(fwidth(p))*.45,.001,.04);
	float fine=1.-smoothstep(.006,.036,aa);
	vec3 wear=texture(brush,p.zy*vec2(2.9,1.68)+p.x*.36).rgb-.5;
	float metal=0.;
	vec3 light=vec3(0.);
	if(tool==3) {
		float facet=.5+.5*sky.y;
		base=mix(vec3(.344,.099,.78),vec3(.876,.46,1.),clamp(.44*p.y+facet*.34+base.r*.31,0.,1.));
		light=base*(.17+.54*rim+.19*band)+vec3(.64,.42,.89)*pow(clamp(p.y/.82,0.,1.),4.);
		metal=.28;
	} else if(tool==2) {
		float grip=1.-smoothstep(.169,.192,abs(p.y));
		float stripe=1.-smoothstep(.012,.012+aa,abs(abs(p.y)-.175));
		base=mix(base,vec3(.36,.129,.072),grip);
		base=mix(base,vec3(1.,.66,.25),stripe);
		base*=.91+wear.r*.39;
		light=base*(.117+.28*rim+.19*stripe);
		metal=.32*stripe;
	} else {
		float blade=smoothstep(-.031,.02,base.b-base.r);
		float dist=tool==1 ? abs(p.x)*.64+.27*p.y : -p.z;
		float bevel=tool==1 ? smoothstep(.173,.238,base.r) : smoothstep(.48,.558,dist);
		float shoulder=1.-smoothstep(.009,.009+aa,abs(dist-.476));
		float mark=tool==0 ? shoulder : (1.-smoothstep(.01,.012+aa,abs(p.x)))*step(.19,p.y);
		float stripe=1.-smoothstep(.006,.01+aa,abs(fract(p.y*8.)-.5)*.094);
		vec3 wood=mix(vec3(.332,.117,.05),vec3(.65,.326,.132),stripe*.87);
		float ferrule=1.-smoothstep(.024,.024+aa,abs(abs(p.y-.089)-.32));
		wood=mix(wood,vec3(.975,.67,.324),ferrule);
		vec3 forged=mix(vec3(.235,.32,.418),vec3(.719,.819,.872),bevel);
		forged*=.94+fine*(wear.r*.31+.021*sin(p.y*427.+wear.b*2.6));
		if(tool==0) {
			vec2 seal=vec2(p.z+.278,p.y-.47);
			float lozenge=abs(seal.x)+abs(seal.y)*.87;
			float carving=1.-smoothstep(.007,.009+aa,abs(lozenge-.086));
			mark=max(mark,carving*step(.024,abs(p.x)));
		}
		forged=mix(forged,vec3(.91,.646,.285),mark*.89);
		base=mix(wood,forged,blade);
		metal=max(blade,ferrule);
		light=base*(.126+.24*rim+band*.26)*metal+vec3(.182,.285,.381)*blade*(.27+bevel*.54+rim*.76);
	}
	ALBEDO=base;
	METALLIC=metal*.32;
	ROUGHNESS=mix(.78,.32,metal);
	SPECULAR=.26+metal*.48;
	EMISSION=light;
	RIM=.17;
	RIM_TINT=.39;
}
