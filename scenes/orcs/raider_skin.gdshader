shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Both halves of a face share local coordinates in HeadPivot.
uniform sampler2D brush : filter_linear_mipmap,repeat_enable;
uniform int part;
uniform vec4 ink:source_color;
uniform vec4 tint:source_color;
uniform float shade=1.;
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

void fragment() {
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 normal=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float facing=max(0.,dot(n,VIEW));
	float rim=(1.-facing)*(1.-facing);
	float sky=smoothstep(-.55,.83,normal.y);
	vec3 dye=COLOR.rgb*shade;
	vec3 edge=vec3(0.);
	vec3 p=local;
	vec2 uv=p.xy+p.z*vec2(.73,.41);
	vec3 grain=texture(brush,uv*vec2(2.94,1.65)).rgb-.5;
	float aa=clamp(length(fwidth(p))*.42,.001,.031);
	float wear=(1.-smoothstep(.006,.026,aa))*(grain.x*.1+grain.y*.075);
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
		float stroke=line(p.x+.267-.28*p.y,.049,aa)*smoothstep(.10,.23,p.z);
		dye=mix(dye,ink.rgb,stroke*ink.a*smoothstep(-.336,-.207,p.y));
		dye=mix(dye,dye*vec3(1.11,.84,.72)+vec3(.1,.025,.02),nose*bridge*.69);
		dye*=1.-.7*max(slit,mouth);
		edge=dye*(.083+rim*.16);
	} else if(part==2) {
		float cuff=smoothstep(.082-aa,.082+aa,-p.y-.17*p.z);
		dye=mix(dye,vec3(.318,.168,.117),cuff)*(.879+.17*sky+wear);
		edge=dye*(.081+.17*rim);
	} else if(part==3) {
		float sole=smoothstep(-.115-aa,-.115+aa,p.y);
		dye=mix(dye*.55,dye*vec3(1.34,1.21,1.19),sole)*(.86+.24*sky+wear);
		edge=dye*(.075+.18*rim);
	} else {
		dye*=.79+.18*sky+wear;
		edge=dye*(.066+.18*rim);
	}
	ALBEDO=dye;
	ROUGHNESS=.86;
	SPECULAR=.16;
	EMISSION=edge;
}
