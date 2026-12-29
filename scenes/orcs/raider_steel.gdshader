shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://scenes/bestiary/style/gouache.gdshaderinc"

uniform int tool;
varying vec3 p;

void vertex() {
	p=VERTEX;
}

void fragment() {
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 sky=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	vec3 direction=(INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz;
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
		light=base*(.091+.135*rim+.126*band)+vec3(.431,.32,.61)*pow(clamp(p.y/.82,0.,1.),4.);
		metal=.28;
	} else if(tool==2) {
		float grip=1.-smoothstep(.169,.192,abs(p.y));
		float stripe=1.-smoothstep(.012,.012+aa,abs(abs(p.y)-.175));
		base=mix(base,vec3(.36,.129,.072),grip);
		base=mix(base,vec3(1.,.66,.25),stripe);
		base*=.91+wear.r*.39;
		light=base*(.07+.11*rim+.086*stripe);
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
		light=base*(.072+.101*rim+band*.108)*metal+vec3(.096,.153,.197)*blade*(.27+bevel*.54+rim*.76);
	}
	vec3 at = vec3(p.z*1.94,p.y*1.44,p.x*7.);
	int finish = metal>.49 ? IRON : OAK;
	int tile = metal>.49 ? 12 : 0;
	if (tool==1) { at = vec3(p.x*4.,(p.y-.39)*1.58,p.z*13.); }
	if (tool==3) {
		at = vec3(p.x*3.4,(p.y-.366)*2.22,p.z*3.4);
		tile = 10;
		finish = GLASS;
	}
	inlay(base,at,tile);
	vec3 glow;
	gouache(base,glow,at,sky,direction,finish,1.);
	ALBEDO=base;
	ROUGHNESS=1.;
	SPECULAR=0.;
	EMISSION=glow+light;
}
