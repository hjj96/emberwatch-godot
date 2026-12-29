shader_type spatial;
render_mode world_vertex_coords, specular_disabled;

// The entire forest uses the game clock. Capture tools can pin a wind phase.
uniform sampler2D woodcut : filter_linear_mipmap,repeat_disable;
uniform vec4 first_hero = vec4(0.);
uniform vec4 second_hero = vec4(0.);
uniform bool batched=false;
uniform bool outer=false;
uniform bool grove=false;
uniform bool stump=false;
uniform bool vertex_tint=true;
uniform float wind_clock=-1.;
uniform float scene_clock=-1.;
uniform float night=0.;
uniform float dusk=0.;
uniform vec3 sunlight=vec3(.8,.6,0.);
uniform vec2 wave=vec2(-1.,0.);
uniform vec2 wave_origin=vec2(0.);
uniform vec4 cut_a=vec4(0.,0.,-2.,0.);
uniform vec4 cut_b=vec4(0.,0.,-2.,0.);

varying vec4 foliage;
varying vec3 ambient;
varying vec2 paper;
varying float dissolve;
varying float cut_plane;

vec2 kick(vec2 p,vec4 hit,float t) {
	float age=t-hit.z;
	if (age<0. || age>.58 || distance(p,hit.xy)>.41) return vec2(0.);
	float recoil=sin(age*22.)*exp(-7.3*age);
	return vec2(cos(hit.w),sin(hit.w))*.34*recoil;
}

// Low tips brush aside at shoulder height, then spring back into the wind.
vec3 brush_past(vec3 pos,vec4 hero) {
	if (hero.w==0.) return vec3(0.);
	vec3 gap=pos-hero.xyz;
	float push=1.-smoothstep(.31,1.08,length(gap*vec3(1.,.88,1.)));
	return vec3(gap.x,.26,gap.z)*(.39*push);
}

void vertex() {
	float t=wind_clock>=0. ? wind_clock : (scene_clock>=0. ? scene_clock : TIME);
	bool falling=INSTANCE_CUSTOM.a>1.5;
	dissolve=falling ? INSTANCE_CUSTOM.a-2. : 0.;
	vec3 origin=falling ? INSTANCE_CUSTOM.xyz : MODEL_MATRIX[3].xyz;
	float phase=batched && !falling ? INSTANCE_CUSTOM.b : dot(origin.xz,vec2(.13,.18));
	float alive=(stump || falling) ? 0. : (batched ? INSTANCE_CUSTOM.a : 1.);
	float seed=fract(dot(origin.xz,vec2(.2177,.4211))+.137);
	float kind=UV2.x;
	float birch=step(6.5,kind)*(1.-step(8.5,kind));
	float leaf=(abs(kind-1.)<.1 || abs(kind-5.)<.1 || kind>6.5) ? 1. : 0.;
	float green=leaf+(abs(kind-2.)<.1 ? .42 : 0.);
	float flex=COLOR.a;
	float h=clamp(UV2.y,0.,1.);
	if (batched && alive>.5) {
		h=clamp((VERTEX.y-INSTANCE_CUSTOM.r)/max(INSTANCE_CUSTOM.g,1.),0.,1.);
	}
	vec3 trunk=MODEL_MATRIX[1].xyz;
	float rise=length(trunk);
	vec3 up=trunk/max(rise,.0001);
	vec3 local=VERTEX-MODEL_MATRIX[3].xyz;
	cut_plane=falling ? dot(local,up)-INSTANCE_CUSTOM.g : 1.;
	vec3 span3=local-up*dot(local,up);
	vec2 radial=local.xz;
	if (outer) {
		h=alive>.5 ? clamp((VERTEX.y-INSTANCE_CUSTOM.r)/7.6,0.,1.) : clamp(VERTEX.y-origin.y+.37,0.,1.);
	}
	// In the large instanced grove vary spread, skirt and lean per sapling.
	if (outer && leaf>.5) {
		float span=max(.15,length(MODEL_MATRIX[0].xyz));
		VERTEX+=span3*(clamp(.369*rise/span,.91,1.44)-1.);
	}
	if (grove) {
		float temper=fract(seed*37.18);
		float key=UV2.y;
		float width=mix(.82,1.18,seed)+(.5-temper)*(.42-key)*.87;
		VERTEX+=span3*(width-1.)*smoothstep(.06,.32,key);
		vec3 lean=MODEL_MATRIX[0].xyz*(seed-.5)+MODEL_MATRIX[2].xyz*(temper-.5);
		VERTEX+=lean*.92*key*key+up*(.45-temper)*.49*flex*leaf;
	}

	// Follow the same travelling front as the meadow grass. Bark rests
	// at the root, while the needles recoil a beat after the main bough.
	vec2 wind=vec2(.92,.39);
	vec2 side=vec2(-wind.y,wind.x);
	float along=dot(origin.xz,wind);
	float across=dot(origin.xz,side);
	float crest=.5+.5*sin(along*.30-t*1.20+.50*sin(across*.20-t*.43)-h*.67);
	float gust=crest*crest;
	float buffeting=sin(phase*1.64-t*2.08+h*1.18);
	float tip=sin(t*3.48+phase*1.9+dot(radial,vec2(1.41,.63)));
	vec2 drift=wind*(.035+.185*gust+.022*buffeting)+side*(.048*buffeting-.016);
	float load=smoothstep(.058,1.,h)*h;
	vec2 sway=drift*load;
	float toss=(.022+.05*gust)*tip-.075*gust;
	if (kind>7.5) toss+=.051*sin(phase*14.+t*4.85+1.6*radial.x);
	vec2 away=origin.xz-wave_origin;
	float swash=wave.y*(1.-smoothstep(.0,2.4,abs(length(away)-wave.x)));
	sway+=away*(.174*swash*load/max(length(away),.1));
	sway+=(kick(origin.xz,cut_a,t)+kick(origin.xz,cut_b,t))*(.77*load+.25*flex);
	VERTEX.xz+=(sway+wind*flex*.036*tip)*alive;
	VERTEX.y+=flex*(toss+.08*swash)*alive;
	if (flex*leaf*alive>.0) {
		VERTEX+=(brush_past(VERTEX,first_hero)+brush_past(VERTEX,second_hero))*flex;
	}
	NORMAL.y-=dot(NORMAL.xz,drift)*load*.36*alive;
	NORMAL=normalize(NORMAL);
	// A zero basis is the existing harvest protocol for a hidden slot.
	if (rise<.0001) VERTEX=vec3(0.);

	vec3 base=vertex_tint ? COLOR.rgb : vec3(.23,.48,.29);
	float warm=smoothstep(.69,.96,seed);
	float sky=smoothstep(-.56,.84,NORMAL.y);
	vec3 tint=mix(vec3(.94,.88,.90),vec3(1.02,.92,.78),smoothstep(.15,.82,seed));
	tint=mix(tint,vec3(1.26,.94,.62),warm);
	vec3 dye=mix(base,base*tint,green*(1.-birch));
	float fresh=flex*leaf;
	dye+=vec3(.064,.037,.006)*fresh*sky;
	dye*=mix(vec3(.735,.77,.87),vec3(1.02,1.02,1.),sky);
	dye*=mix(1.06,1.-.088*h,green);
	vec3 rim=mix(vec3(1.,.817,.458),vec3(1.,.483,.153),dusk);
	rim=mix(rim,vec3(.25,.68,1.),night);
	float shine=clamp(.17+.85*dot(sunlight,NORMAL),0.,1.);
	dye+=rim*fresh*shine*(.124+.246*dusk);
	dye*=1.-.126*birch;
	if (outer) dye*=mix(.88,.97,leaf);
	float hue=dot(dye,vec3(.33,.56,.11));
	dye=mix(dye,vec3(hue),.14*green);
	vec3 bounce=mix(vec3(.106,.052,.025),vec3(.037,.068,.071),green);
	bounce*=.72+.35*sky+.20*h;
	bounce+=fresh*vec3(.033,.039,.036)*(.6+.4*sky);
	bounce=mix(bounce,base*vec3(.19,.178,.14)+vec3(.035,.015,.006),birch);
	bounce+=vec3(.036,.024,.016)*step(5.5,kind);
	bounce=mix(bounce,bounce*vec3(.27,.57,1.06),night);
	if (!OUTPUT_IS_SRGB) {
		dye=pow(dye,vec3(2.2));
		bounce=pow(bounce,vec3(2.2));
	}
	vec2 tile=leaf>.5 ? vec2(step(4.5,kind),0.) : vec2(step(2.5,kind)*step(kind,3.5),1.);
	if (kind>5.5) tile=vec2(1.-birch,2.);
	if (kind>7.5) tile=vec2(step(8.5,kind),3.);
	paper=vec2(.5,.25)*(tile+clamp(UV,vec2(.01),vec2(.99)));
	COLOR=vec4(dye,1.);
	foliage=vec4(leaf,sky,fresh,kind);
	ambient=bounce;
}

// Open a sight line only between the camera and a hero. Work in metres
// in the hero's view plane, so the opening follows zoom and split heights.
float obstruction(vec3 pos,vec4 target,mat4 view,bool ortho) {
	if (target.w==0.) return 0.;
	vec3 focus=(view*vec4(target.xyz,1.)).xyz;
	if (pos.z<focus.z+.12 || focus.z>-.02) return 0.;
	vec2 gap=pos.xy*(ortho ? 1. : focus.z/min(pos.z,-.01))-focus.xy;
	// Follow the projected torso. Keep the overlapping crown as a soft
	// stipple instead of punching a fully transparent hole through the tree.
	float distance_to_focus=length(gap*vec2(.98,.78));
	float center=1.-smoothstep(.58,1.23,distance_to_focus);
	float fringe=1.-smoothstep(.85,1.82,distance_to_focus);
	float leaves=.70*center+.17*fringe;
	float trunk=1.-smoothstep(.38,.78,distance_to_focus);
	return mix(trunk,leaves,foliage.x)*smoothstep(.12,.48,pos.z-focus.z);
}

void fragment() {
	if (cut_plane<0.) discard;
	if (!IN_SHADOW_PASS) {
		bool ortho=PROJECTION_MATRIX[3][3]>.5;
		float fade=obstruction(VERTEX,first_hero,VIEW_MATRIX,ortho);
		fade=max(fade,obstruction(VERTEX,second_hero,VIEW_MATRIX,ortho));
		if (!ortho) fade=max(fade,1.-smoothstep(.72,1.31,-VERTEX.z));
		float threshold=fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		if (max(fade,dissolve)>threshold) discard;
	} else if (dissolve>.45) {
		discard;
	}
	vec4 brush=texture(woodcut,paper);
	if (foliage.w>7.5 && brush.a<.42) discard;
	vec3 ink=brush.rgb;
	float leaf=foliage.x;
	float cut=1.-step(.25,abs(3.-foliage.w));
	float silver=1.-step(.25,abs(6.-foliage.w));
	float carved=ink.r*mix(.36,.22,leaf);
	carved=mix(carved,ink.r*.92,silver);
	vec3 pigment=COLOR.rgb;
	pigment*=1.-carved+mix(.24,.18,leaf)*ink.g;
	pigment+=mix(vec3(.067,.043,.012),vec3(.062,.065,.016),leaf)*ink.g;
	pigment+=vec3(.104,.055,.006)*ink.b*leaf;
	pigment=mix(pigment,vec3(.4,.42,.18),.58*ink.b*(1.-leaf)*(1.-cut));
	ALBEDO=pigment;
	// Thin amber edges at sunset and a cooler wash on the moonlit side.
	float rim=1.-smoothstep(.06,.55,abs(dot(NORMAL,VIEW)));
	float sun=clamp(.5+.48*dot((VIEW_MATRIX*vec4(sunlight,0.)).xyz,NORMAL),0.,1.);
	vec3 line=mix(vec3(.99,.52,.174),vec3(.117,.685,.962),night);
	line*=rim*leaf*(.006+.066*dusk+.046*night)*(.29+.94*sun);
	line+=pigment*vec3(.046,.021,.009)*dusk;
	ROUGHNESS=1.;
	SPECULAR=0.;
	EMISSION=line+ambient*(1.-carved)+vec3(.034,.024,.01)*ink.g*(1.-night);
}

void light() {
	float n=dot(NORMAL,LIGHT);
	float value=.81*max(0.,n)+.19*smoothstep(.14,.37,n);
	float lit=value+foliage.x*(.092+.205*max(0.,-n));
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*lit/PI;
}
