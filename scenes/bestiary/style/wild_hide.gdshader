shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://scenes/bestiary/style/gouache.gdshaderinc"

// The original rigid joints retain their material slots and vertex dyes.
// A cast template shares the same finish with all of its duplicates.
uniform int surface;
uniform int illustration;
uniform bool painted = true;
uniform vec4 tint : source_color = vec4(1.);
uniform vec3 center;
uniform vec3 radius;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW)<0.) { n = -n; }
	NORMAL = n;
	vec3 normal = (INV_VIEW_MATRIX * vec4(n,0.)).xyz;
	vec3 direction = (INV_VIEW_MATRIX * vec4(VIEW,0.)).xyz;
	vec3 dye = painted ? COLOR.rgb : tint.rgb;
	vec3 p = (local-center)/radius;
	float visibility = 1.;
	int kind = SCALE;
	int tile = illustration;
	if (surface==0) {
		// Cool tips against a plum bat mask.
		p.z = -p.z;
		dye = dye*vec3(1.09,.926,1.228)+vec3(.113,.06,.114);
		kind = PELT;
		visibility -= .58*smoothstep(.57,.936,p.z);
	} else if (surface==1) {
		dye = dye*vec3(1.41,.907,1.226)+vec3(.085,.021,.065);
		p = vec3(p.x*sign(center.x),-p.z,p.y);
		dye += vec3(.129,.05,.077);
		p.z = max(abs(p.z),.795);
		kind = WING;
	} else if (surface==2) {
		dye = mix(dye,vec3(.295,.176,.279),.739);
		vec2 q = vec2(abs(local.x),abs(local.z-.245));
		float edge = max(q.x-.049-.59*q.y,q.y-.289);
		float aa = max(fwidth(edge),.006);
		float mark = (1.-smoothstep(-aa,aa,edge))*smoothstep(.285,.545,local.y);
		dye = mix(dye,vec3(.898,.30,.15),mark);
		p = vec3(p.x,p.z,p.y);
	} else if (surface==3) {
		// The skeleton was packed in one frame before its rigid joint split.
		kind = IVORY;
		if (local.y<.37) {
			p = vec3((abs(local.x)-.414)*3.2,(local.y-.177)*5.7,(local.z-.05)*2.77);
			dye = vec3(.383,.235,.173);
			kind = LEATHER;
			tile = 1;
			dye *= mix(.38,1.,smoothstep(.042,.083,local.y));
		} else if (abs(local.x)>.645) {
			p = vec3((abs(local.x)-.873)*4.,(local.y-.84)*3.76,local.z*5.);
			tile = 2;
		} else if (local.y>1.49 && dye.r>.452) {
			p = (local-vec3(.023,1.97,.048))/vec3(.427,.395,.436);
			float orbit = distance(vec3(abs(p.x),p.y,p.z),vec3(.337,.086,.89));
			visibility -= .667*(1.-smoothstep(.246,.556,orbit));
			tile = 14;
		} else if (local.y<.85 && dye.r<.52) {
			dye += vec3(.053,.047,.061);
			kind = dye.r>.3 ? BRASS : LEATHER;
			tile = 0;
		} else {
			tile = 0;
			visibility -= .317*smoothstep(.36,.6,abs(local.x));
		}
	} else if (surface==4) {
		kind = SLATE;
		dye *= vec3(.93,1.03,1.135);
		visibility -= .251*smoothstep(.58,.959,p.y);
	} else {
		kind = PELT;
		dye *= vec3(.906,1.06,1.094);
	}
	inlay(dye,p,tile);
	vec3 glow;
	gouache(dye,glow,p,normal,direction,kind,visibility);
	ALBEDO = dye;
	EMISSION = glow;
	ROUGHNESS = 1.;
	SPECULAR = 0.;
}
