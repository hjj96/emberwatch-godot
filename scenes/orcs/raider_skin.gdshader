shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The two coloured head groups use common coordinates in HeadPivot. The
// face paint crosses the cheek and jaw without needing a seam in the UVs.
uniform sampler2D brush : filter_linear_mipmap,repeat_enable;
uniform int part;
uniform int tattoo;
uniform vec4 ink:source_color;
uniform vec4 tint:source_color;
varying vec3 local;

void vertex() {
	local=VERTEX;
	if (part==1 && COLOR.r>.84) {
		// The large curved replacement grows from the old ivory socket.
		// Collapse the tiny baked tooth inside the new root, never the jaw.
		VERTEX=vec3(sign(local.x)*.133,-.28,.458);
	}
	if(part>=2) COLOR=tint;
}

float line(float d,float w,float aa) {
	return 1.-smoothstep(w-aa,w+aa,abs(d));
}

float sigil(vec3 p,float aa) {
	float x=abs(p.x);
	float cheek=1.-smoothstep(-.095,.055,p.y);
	float paint=0.;
	if(tattoo==0) {
		float offset=p.x-.293-.31*p.y;
		paint=max(line(offset,.036,aa),line(offset+.089,.013,aa));
	} else if(tattoo==1) {
		paint=line(p.y+x*.48-.006,.018,aa)+line(p.y+x*.48+.063,.009,aa);
		paint*=smoothstep(.143,.214,x);
	} else if(tattoo==2) {
		paint=smoothstep(.04,.087,p.x)*smoothstep(-.29,-.159,p.y);
		paint*=1.-line(p.y-p.x*.27+.20,.019,aa);
	} else if(tattoo==3) {
		paint=max(line(x+.58*p.y-.176,.023,aa),line(x+.58*p.y-.242,.012,aa));
		paint*=cheek;
	} else if(tattoo==4) {
		paint=line(p.x+.214+.138*p.y,.032,aa);
		paint+=line(p.y+p.x*.16+.071,.018,aa)*smoothstep(.212,.284,x);
	} else {
		paint=line(x-.23-.41*p.y,.023,aa)+line(x-.30-.41*p.y,.045,aa);
	}
	float front=smoothstep(-.09,.186,p.z);
	return clamp(paint,0.,1.)*front*smoothstep(-.41,-.29,p.y);
}

void fragment() {
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 normal=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float facing=max(0.,dot(n,VIEW));
	float rim=(1.-facing)*(1.-facing);
	float sky=smoothstep(-.55,.83,normal.y);
	vec3 dye=COLOR.rgb;
	vec3 edge=vec3(0.);
	vec3 p=local;
	vec2 uv=p.xy+p.z*vec2(.73,.41);
	vec3 grain=texture(brush,uv*vec2(2.94,1.65)).rgb-.5;
	float aa=clamp(length(fwidth(p))*.42,.001,.031);
	float near=1.-smoothstep(.006,.026,aa);
	float rough=.83;
	float shine=.2;
	float metal=0.;
	float wear=near*(grain.x*.22+grain.y*.15);
	if(part<=1) {
		// Cooler occlusion at the sockets, warm reflected light on the snout.
		vec3 cheek=vec3(abs(p.x),p.y,p.z);
		float socket=1.-smoothstep(.098,.24,distance(cheek,vec3(.143,.029,.371)));
		float nose=smoothstep(.347,.422,p.z)*(1.-smoothstep(.059,.102,abs(p.x)));
		float bridge=1.-smoothstep(.026,.11,length(vec2(p.x,p.y+.077)));
		vec2 nostril=(cheek.xy-vec2(.035,-.114))*vec2(1.,1.36);
		float slit=line(length(nostril),.017,aa)*smoothstep(.483,.511,p.z);
		float mouth=(1.-smoothstep(.012,.029,abs(p.y+.24)))*smoothstep(.47,.49,p.z);
		dye*=.93+sky*.12+wear*.56;
		dye*=1.-.35*socket*(1.-nose);
		dye=mix(dye,ink.rgb,sigil(p+grain*.009,aa)*(.87+wear));
		dye=mix(dye,dye*vec3(1.11,.84,.72)+vec3(.1,.025,.02),nose*bridge*.69);
		dye*=1.-.7*max(slit,mouth);
		// A shallow healed nick with an offset, highlighted lower edge.
		float cut=p.x+.27-.41*(p.y+.028);
		float ends=smoothstep(-.196,-.136,p.y)*(1.-smoothstep(.043,.092,p.y))*smoothstep(.029,.11,p.z);
		dye*=1.+(.28*line(cut+.014,.008,aa)-.52*line(cut,.009,aa))*ends*near;
		edge=dye*(.11+rim*.22)+vec3(.086,.042,.019)*rim;
	} else if(part==2) {
		// Fingerless mitt with two leather turns and a small bronze clasp.
		float y=p.y+.17*p.z;
		float cuff=smoothstep(.051-aa,.051+aa,-y);
		float seam=line(y+.096,.009,aa)+line(y+.171,.008,aa);
		float top=line(y+.054,.013,aa);
		vec3 leather=vec3(.295,.151,.093)*(.86+.31*sky+wear);
		dye=mix(dye*(.95+wear*.51),leather,cuff);
		dye*=1.-seam*.46;
		float stitching=line(y+.079,.005,aa)*step(.42,fract(p.x*26.+p.z*22.))*near;
		float rivet=line(length(vec2(p.x,p.y+.116)),.022,aa)*step(.09,p.z);
		metal=clamp(.65*top+stitching+rivet,0.,1.);
		dye=mix(dye,vec3(.89,.562,.224),metal);
		float crease=line(abs(p.x)-.068,.006,aa)*smoothstep(.082,.122,p.y)*smoothstep(.1,.15,p.z);
		dye*=1.-crease*.32*near;
		edge=dye*(.09+.13*rim+.17*metal);
	} else if(part==3) {
		float sole=smoothstep(-.137-aa,-.137+aa,p.y);
		float seam=line(p.y+.119,.011,aa);
		float cap=smoothstep(.227-aa,.227+aa,p.z-.4*p.y);
		float strap=line(p.z-.72*p.y-.067,.039,aa);
		dye*=.88+.23*sky+wear*1.35;
		dye=mix(dye*.45,dye,sole);
		dye=mix(dye,vec3(.173,.182,.197)+wear*.42,cap*sole);
		dye=mix(dye,vec3(.48,.244,.145),strap*sole);
		float stud=line(length(vec2(abs(p.x)-.198,p.z-.72*p.y-.067)),.022,aa);
		metal=max(stud,line(p.z-.4*p.y-.227,.01,aa)*.62)*sole;
		dye=mix(dye,vec3(.94,.612,.33),metal);
		dye=mix(dye,vec3(.72,.421,.207),seam*.51);
		edge=dye*(.06+.24*rim+.24*metal);
	} else {
		float locks=sin(187.*p.x+85.*p.y+4.*grain.x);
		dye*=.76+.18*sky+near*.067*locks+wear;
		dye*=1.-.64*line(p.x+.032-.36*p.y,.008,aa)*near;
		edge=dye*(.076+.23*rim);
	}
	ALBEDO=dye;
	METALLIC=metal*.33;
	ROUGHNESS=mix(rough,.43,metal);
	SPECULAR=shine+metal*.41;
	EMISSION=edge;
	RIM=.134;
	RIM_TINT=.55;
}
