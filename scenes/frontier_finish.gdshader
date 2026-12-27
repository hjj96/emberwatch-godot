shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color;
uniform bool painted;
uniform bool hero;
uniform int finish;
varying vec3 local;

void vertex() {
	local=VERTEX;
	COLOR=tint*(painted ? COLOR : vec4(1.));
}

void fragment() {
	// Both windings occur on the authored two-sided beard and brows.
	vec3 n=normalize(NORMAL);
	if (dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	float grazing=1.-clamp(dot(n,VIEW),0.,1.);
	float fresnel=grazing*grazing;
	vec3 up=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float sky=smoothstep(-.4,.74,up.y);
	vec3 dye=COLOR.rgb;
	float rough=.88;
	float gloss=.21;
	float metal=0.;
	float rim=.09;
	vec3 edge=vec3(0.);
	vec2 uv=local.xy+local.z*vec2(.45,.31);
	vec3 grain=texture(brush,uv*vec2(1.37,.59)).rgb-.5;
	float near=1.-smoothstep(.007,.036,length(fwidth(local)));
	float wear=near*(.12*grain.x+.16*grain.y);
	if (finish==0) {
		// Warm bounce around cheeks and hands, cooler contact under the chin.
		dye*=vec3(1.,.945,.928)*(.91+.102*sky+wear*.47);
		edge=dye*vec3(.115,.046,.026)*fresnel;
		gloss=.19;
		rough=.81;
		rim=.084;
	} else if (finish==1) {
		float strand=sin((local.x+local.z*.54)*204.+sin(local.y*8.)*2.7+grain.r);
		dye*=.93+near*strand*.038+wear*1.19;
		edge=dye*vec3(.17,.13,.048)*fresnel;
		rough=.93;
		gloss=.12;
		rim=.18;
	} else if (finish<=3) {
		dye*=.95+wear*1.7+.05*grain.z;
		gloss=finish==2 ? .29 : .12;
		rough=finish==2 ? .74 : .96;
	} else if (finish==7) {
		// Horn keratin darkens at the root and catches light at the tip.
		float horn=smoothstep(.22,.51,abs(local.x));
		dye*=mix(vec3(.58,.42,.29),vec3(.98,.94,.87),horn);
		dye*=1.+near*(.047*sin((abs(local.x)+local.y)*78.)+wear);
		rough=.68;
		rim=.28;
	} else {
		// On vertex-painted axes the handle remains oiled wood.
		float steel=finish==8 ? smoothstep(-.07,.04,dye.b-dye.r) : 1.;
		vec3 blue=vec3(.53,.71,.99);
		vec3 gold=vec3(1.,.71,.32);
		vec3 shine=finish==6 ? gold : blue;
		float grain_line=sin(local.y*354.+grain.b*2.7)*.036;
		dye*=1.+wear+grain_line*near;
		vec3 reflection=reflect(-VIEW,n);
		vec3 direction=(INV_VIEW_MATRIX*vec4(reflection,0.)).xyz;
		float band=1.-smoothstep(.02,.26,abs(direction.y-.13*direction.x-.19));
		edge=shine*steel*(.06*sky+.13*band+.31*fresnel);
		if (finish==8) {
			float bevel=smoothstep(.35,.54,-local.z)*steel;
			dye=mix(dye,vec3(.65,.79,.92),bevel*.8);
			edge+=vec3(.24,.29,.34)*bevel*(.4+sky);
		}
		if (hero && (finish==4 || finish==5)) {
			// Rolled brass binding, individual rivets and a narrow centre rib
			// travel with the helmet even when the head tilts independently.
			float aa=clamp(length(fwidth(local)),.002,.026);
			float seam=1.-smoothstep(.015,.016+aa,abs(local.x));
			float binding=1.-smoothstep(.015,.015+aa,abs(local.y+.118));
			float angle=atan(local.x,local.z+.00001)*16./TAU;
			vec2 rivet=vec2((fract(angle+.5)-.5)*.13,local.y+.116);
			float stud=1.-smoothstep(.009,.011+aa,length(rivet));
			float bronze=max(seam*.79,binding);
			if (finish==5) bronze=max(.51,bronze);
			dye=mix(dye*vec3(.79,.88,1.02),vec3(.71,.42,.16),bronze);
			dye=mix(dye,gold,stud);
			edge=mix(edge,edge*gold*1.2,bronze)+.21*stud*gold;
		}
		rough=mix(.85,.38+.09*grain.b,steel);
		gloss=mix(.16,.66,steel);
		metal=.28*steel;
		rim=.2;
	}
	// A narrow warm kicker keeps the player's horns and hands distinct
	// against the cooler horde at strategic zoom. No extra light volume.
	if (hero && PROJECTION_MATRIX[3].w>.5) {
		float outline=fresnel*(.55+.45*sky);
		edge+=dye*(.059+.074*sky)+vec3(1.,.72,.38)*outline*.41;
	}
	ALBEDO=dye;
	METALLIC=metal;
	ROUGHNESS=rough;
	SPECULAR=gloss;
	RIM=rim;
	RIM_TINT=.61;
	EMISSION=edge;
}
