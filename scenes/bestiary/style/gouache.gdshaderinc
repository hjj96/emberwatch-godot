// Matte, broad brushwork. Match the stock canvas fibres to the shape in
// bind space. The contact tint is baked per corner on the imported skins.
uniform sampler2D brush : filter_linear_mipmap,repeat_enable;
uniform vec4 accent : source_color = vec4(.96,.669,.261,1.);
const int SKIN = 0;
const int WOOL = 1;
const int LEATHER = 2;
const int IRON = 3;
const int BRASS = 4;
const int OAK = 5;
const int SLATE = 6;
const int IVORY = 7;
const int SCALE = 8;
const int PELT = 9;
const int GLASS = 10;
const int WISP = 11;
const int WING = 12;
const int COAL = 13;
const int FLAME = 14;

// The value is an address in brushwork.svg. Project onto the broad face
// of one part, never across a joint. Fade the ink before individual strokes
// become smaller than the mip, leaving the colour masses intact at distance.
uniform sampler2D patterns : filter_linear_mipmap,repeat_disable;

float inlay(inout vec3 dye,vec3 p,int tile) {
	if (tile==0) { return 0.; }
	float index = float(tile);
	vec2 stamp = vec2(mod(index,10.),floor(index/10.));
	vec2 uv = (stamp+vec2(.5)+vec2(.472,-.472)*p.xy)*.1;
	float aa = length(fwidth(p.xy));
	vec2 du = dFdx(uv);
	vec2 dv = dFdy(uv);
	if (aa>=.335) { return 0.; }
	vec3 pigment = textureGrad(patterns,uv,du,dv).rgb;
	pigment *= smoothstep(.12,.59,abs(p.z))*(1.-smoothstep(.102,.335,aa));
	vec3 pale = mix(vec3(1.,.844,.621),vec3(.836,.935,1.),smoothstep(-.04,.068,dye.b-dye.r));
	dye = mix(dye,dye*vec3(.473,.388,.511)+vec3(.018,.012,.026),pigment.r);
	dye = mix(dye,pale,.407*pigment.g);
	dye = mix(dye,accent.rgb,pigment.b*.936);
	return pigment.b;
}

float stroke(float d,float w,float aa) {
	return 1.-smoothstep(w-aa,w+aa,abs(d));
}

void gouache(inout vec3 dye,out vec3 glow,vec3 p,vec3 n,vec3 view,int kind,float exposure) {
	vec2 paper = p.xy+p.z*vec2(.831,.291);
	float aa = clamp(length(fwidth(p))*.351,.002,.25);
	float fine = 1.-smoothstep(.028,.12,aa);
	vec2 grain_uv = kind==OAK || kind==PELT ? vec2(.281,.077) : vec2(.185,.24);
	vec3 grain = texture(brush,paper*grain_uv+vec2(.183,.379)).rgb-vec3(.542,.503,.516);
	float scuff = grain.r*.374+grain.g*.18+grain.b*.124;
	float face = clamp(dot(n,view),0.,1.);
	float up = n.y+.095*p.y+scuff*.64;
	float sky = smoothstep(-.565,.81,up);
	float low = 1.-smoothstep(-.54,.02,up);
	float rim = 1.-smoothstep(.03,.46,face);
	float outline = 1.-smoothstep(.055,.307,face);
	float crown = smoothstep(.5,.57+aa,up);
	vec3 amber = vec3(1.,.823,.577);
	vec3 edge = vec3(.584,.793,.931);
	vec3 bloom = vec3(0.);
	vec3 mask = vec3(1.);

	if (kind==SKIN) {
		// Rust reflected up from the earth, peach along the upper planes.
		mask *= 1.+scuff*.71;
		dye += vec3(.06,.018,.008)*smoothstep(.02,.85,p.z)*(1.-abs(p.y));
		dye = mix(dye,amber,.049*crown*dot(dye,vec3(.257,.607,.136)));
	} else if (kind==WOOL || kind==LEATHER) {
		vec2 weave = paper*vec2(16.,22.);
		float twill = sin(weave.x*3.+sin(weave.y*1.63))*sin(weave.y*2.);
		float fold = smoothstep(.17,.48,abs(p.x)-.243*p.y+scuff);
		mask *= .97+scuff*1.025+fine*twill*.039+.064*(1.-fold);
		if (kind==LEATHER) {
			dye += vec3(.073,.037,.023)*crown;
			mask *= vec3(1.027,.968,.948);
		}
	} else if (kind==IRON || kind==BRASS) {
		// Chisel flats rather than a moving white highlight.
		float cut = p.x-.392*p.y-.216*p.z+.534*scuff;
		float flute = stroke(cut+.322,.193,.038+aa);
		float cut_edge = stroke(cut+.059,.021,.013+aa);
		float ridge = smoothstep(.493,.553,up-.154*n.x);
		float wear = scuff*1.06+fine*.021*sin(cut*168.+grain.g*4.);
		vec3 light = kind==IRON ? vec3(.755,.89,.954) : vec3(1.,.763,.362);
		mask = vec3(.783+wear+ridge*.224+sky*.083);
		dye = mix(dye,light,.218*flute+.22*cut_edge+.107*ridge);
		bloom = light*(.093*rim+.031*flute+.041*ridge);
	} else if (kind==OAK || kind==PELT) {
		float seam = sin(paper.x*26.+p.y*.792+4.4*grain.g+grain.r*1.9);
		float end = smoothstep(.76,.97,abs(p.y));
		float ring = sin(length(p.xz)*34.+grain.r*1.5);
		mask *= 1.+scuff*1.32+mix(seam,ring,end)*.076*fine;
		dye += vec3(.072,.037,.012)*crown;
	} else if (kind==SLATE || kind==COAL) {
		float facet = smoothstep(.22,.255+aa,up+.107*n.x);
		mask *= .91+scuff*1.53+facet*.173;
		dye = mix(dye,edge,.076*crown);
	} else if (kind==IVORY) {
		mask *= mix(vec3(.86,.67,.55),vec3(1.),smoothstep(-.85,.53,p.y));
		mask *= 1.+scuff*.844;
		dye += vec3(.063,.044,.017)*crown;
	} else if (kind==SCALE || kind==WING) {
		mask *= .933+scuff*.855+crown*.083;
		dye += vec3(.042,.083,.061)*crown;
		bloom = dye*.145*rim;
	} else if (kind==FLAME) {
		float core = smoothstep(-.93,.75,-p.y+.39*face+scuff);
		bloom = dye*(.42+.59*core) + accent.rgb*.216*core;
		mask *= .84+scuff;
	} else if (kind==GLASS || kind==WISP) {
		float cut = p.y+.347*p.x+scuff;
		float crystal = step(.265,cut)+step(.61,p.x-.59*p.z);
		mask *= .81+.27*sky+scuff*.87;
		float ember = clamp(.45-.39*p.y+.35*rim,0.,1.);
		if (kind==GLASS) {
			dye = mix(dye,vec3(.865,.992,1.),.126*crystal+.19*rim);
			bloom = dye*(.105+.14*ember+.084*crystal);
		} else {
			bloom = dye*(.186+.364*ember);
		}
	}

	// Saturated shadow colour, ochre top edge and one narrow ink contour.
	vec3 tint = mix(vec3(.74,.683,.798),vec3(1.066,1.016,.957),sky);
	tint *= mix(vec3(.526,.429,.534),vec3(1.),exposure);
	float cavity = 1.-exposure;
	dye = dye*mask*tint;
	dye += vec3(.013,.012,.034)*(low+cavity);
	dye *= 1.-outline*.33;
	glow = dye*(.082+rim*.138) + bloom*(kind==FLAME ? 1. : exposure);
	glow += (mix(edge,amber,sky)*.081*rim*sky)*exposure*(1.-outline);
}

// A soft two-value break follows each light. Keep the thin penumbra
// continuous in motion, in particular on small units in the horde.
void light() {
	float t = max(0.,dot(NORMAL,LIGHT));
	float ramp = t*.742+smoothstep(.208,.403,t)*.193+smoothstep(.705,.848,t)*.065;
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * ramp / PI);
}
