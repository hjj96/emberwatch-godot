shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform vec3 sunward;
uniform float night;
uniform float dusk;
uniform vec2 omen;
uniform float clock;
uniform vec4 wake[6];

varying vec3 world_p;
void vertex() {
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec2 p=world_p.xz;
	vec2 current=vec2(.21,-.98)*clock;
	vec2 flow=texture(brush,(p+current*.48)*vec2(.12,.22)).rb-.5;
	vec2 small=texture(brush,(p-current*.83)*vec2(.28,1.34)+flow*.18).rb-.5;
	float foam=0.;
	vec2 slope=flow*.31+small*.26;
	for (int i=0;i<6;i++) {
		float age=clock-wake[i].z;
		if (age<0. || age>1.17) continue;
		vec2 delta=p-wake[i].xy;
		float dist=length(delta);
		float offset=dist-.16-age*1.14+small.r*.13;
		float front=1.-smoothstep(.0,.053,abs(offset));
		float tail=1.-smoothstep(.0,.064,abs(offset+.19));
		float strength=smoothstep(.0,.14,age)*(1.-smoothstep(.27,1.17,age));
		foam+=(front+.32*tail)*strength*.48;
		slope+=delta/max(.05,dist)*(front-tail)*strength*.21;
	}
	vec3 n=normalize(vec3(slope.x,1.,slope.y));
	vec3 eye=(INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz;
	vec3 reflection=reflect(-eye,n);
	// The river's U coordinate runs from -1 to 1 across the creek, with
	// the dry part tucked under the bank at |U| ~= .64. Trace the shore
	// through bends instead of painting a straight line in world space.
	float bank=abs(UV.x)+.114*flow.y+.052*small.r;
	float shallow=smoothstep(.21,.64,bank+.34*(COLOR.r-.074));
	float shore=smoothstep(.49,.70,bank);
	float swell=.032*sin(1.81*p.y+clock*1.19+flow.r*4.2)+.014*cos(p.y*4.8-clock*.87);
	float edge=1.-smoothstep(.002,.037,abs(bank-.591+swell));
	float eddy=1.-smoothstep(.001,.017,abs(bank-.509-swell+flow.y*.156));
	float patches=smoothstep(-.048,.178,small.y+flow.x*.83+.085*sin(p.y*4.11-clock));
	foam+=(.54*edge+.15*eddy)*patches;
	float fresnel=pow(1.-clamp(dot(n,eye),0.,1.),2.);
	vec3 deep=vec3(.043,.212,.242);
	vec3 bed=mix(deep,vec3(.15,.472,.409),shallow)+.063*flow.x;
	bed=mix(bed,vec3(.325,.375,.235),shore*.68);
	vec3 sky=mix(vec3(.24,.57,.72),vec3(.96,.59,.37),dusk);
	float veil=.5+.5*sin(p.x*3.1+reflection.x*4.+p.y*.43-clock*.91);
	sky=mix(sky,mix(vec3(.085,.17,.41),vec3(.058,.54,.55),veil),night);
	sky=mix(sky,mix(vec3(.16,.109,.28),vec3(.76,.19-.12*omen.y,.18),veil),omen.x);
	vec3 source=normalize(mix(sunward,vec3(-.25,.182,-1.),night));
	float spark=pow(max(.0,dot(reflection,source)),78.);
	// Broken silver strokes follow individual ripples, leaving deep water
	// visible between them even under a bright sky.
	float pattern=abs(sin(p.y*10.1+flow.g*4.2+small.x*3.1+clock*2.7));
	float crest=(1.-smoothstep(.0,.31,pattern))*smoothstep(-.04,.18,small.y+flow.g);
	crest+=.14*smoothstep(.075,.198,flow.g+.39*small.g);
	float glint=1.-smoothstep(.0,.061,pattern);
	glint*=smoothstep(.065,.19,small.y+.91*flow.g);
	// Refracted lines cross the shallows on a slower counter-current.
	float lace=abs(flow.y*.91+small.r*.43+.12*sin(p.x*7.3+clock*1.4));
	float caustic=(1.-smoothstep(.003,.052,lace))*shallow*(1.-shore);
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ALBEDO=bed*(.83+.18*shore)+vec3(.49,.69,.66)*foam;
	ROUGHNESS=mix(.28,.61,shallow);
	SPECULAR=.64;
	EMISSION=sky*(.18+.32*fresnel+.27*crest+.12*night)*(1.-shore*.37);
	EMISSION+=mix(vec3(1.,.79,.44),vec3(.67,.89,1.),night)*spark*.81;
	EMISSION+=vec3(.36,.6,.62)*(.82*foam+.17*crest+.29*caustic);
	EMISSION+=mix(vec3(.71,.95,1.),vec3(1.,.75,.42),dusk)*glint*(.61-.23*night);
}
