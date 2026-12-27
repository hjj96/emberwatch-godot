shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D brush : filter_linear_mipmap,repeat_enable;
varying vec3 local;
varying float kind;
varying float weight;

void vertex() {
	local=VERTEX;
	kind=UV.x;
	weight=UV.y;
	// Follow the moving joint. This also keeps cloth still on pause, in an
	// inspection pose and after a fall, without an extra timer on each body.
	if (weight>0.) {
		vec3 up=normalize(MODEL_MATRIX[1].xyz);
		vec3 side=normalize(MODEL_MATRIX[0].xyz);
		vec3 front=normalize(MODEL_MATRIX[2].xyz);
		float step=dot(MODEL_MATRIX[3].xz,vec2(2.87,3.54))+.7*weight;
		float free_end=weight*weight;
		VERTEX.x+=(.047*sin(step)-.32*side.y)*free_end;
		VERTEX.z+=(.034*cos(step)-.22*front.y)*free_end;
		VERTEX.y+=.027*sin(step+local.x*2.7)*free_end*up.y;
	}
}

void fragment() {
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 normal=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float facing=max(0.,dot(n,VIEW));
	float rim=(1.-facing)*(1.-facing);
	float sky=smoothstep(-.65,.85,normal.y);
	vec2 uv=local.xy+local.z*vec2(.73,.41);
	vec3 grain=texture(brush,uv*vec2(2.8,1.9)).rgb-.5;
	float near=1.-smoothstep(.007,.044,length(fwidth(local)));
	vec3 dye=COLOR.rgb;
	vec3 edge=vec3(0.);
	float shine=.2;
	float rough=.88;
	float steel=0.;
	float wear=near*(grain.x*.23+grain.y*.12);
	if(kind<.5) {
		dye*=.92+wear+sky*.11;
		edge=dye*rim*.22;
		rough=.74;
	} else if(kind<1.5) {
		vec3 reflection=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
		float seam=1.-smoothstep(.035,.28,abs(reflection.y-.27*reflection.x-.17));
		float polish=1.-smoothstep(.1,.67,abs(reflection.y+.28));
		dye*=.81+sky*.25+wear*.92+near*.046*sin(uv.y*316.+3.*grain.b);
		vec3 gleam=mix(dye,vec3(1.,.92,.76),.24);
		edge=gleam*(.061+.12*polish+.28*seam+.29*rim);
		shine=.68;
		rough=.39+.1*grain.z;
		steel=.37;
	} else if(kind<2.5) {
		float hair=sin(local.x*203.+local.z*89.+sin(local.y*23.)+grain.x);
		dye*=.91+wear*1.35+.073*hair*near+.098*sky;
		edge=dye*(.11+.11*sky)*rim;
		shine=.13;
		rough=.94;
	} else if(kind<3.5) {
		dye*=.97+wear+near*.036*sin(uv.y*120.);
		shine=.4;
		rough=.58;
		edge=vec3(.18,.133,.085)*rim;
	} else if(kind<4.5) {
		float weave=sin(uv.x*345.)*sin(uv.y*304.);
		dye*=.94+wear+near*weave*.052+.04*sky;
		shine=.12;
		rough=.98;
		edge=dye*rim*.19;
	} else if(kind<5.5) {
		edge=dye*(.43+.64*sky+.43*rim)+vec3(.29,.22,.38)*pow(facing,14.);
		shine=.79;
		rough=.21;
	} else {
		dye*=.93+wear*1.6;
		shine=.14;
	}
	ALBEDO=dye;
	METALLIC=steel;
	ROUGHNESS=rough;
	SPECULAR=shine;
	EMISSION=edge+dye*.062;
	RIM=.18;
	RIM_TINT=.67;
}
