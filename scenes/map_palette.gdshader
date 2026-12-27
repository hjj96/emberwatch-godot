shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

varying vec3 sky_direction;
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sunset_amount : hint_range(0.0, 1.0) = 0.0;
uniform bool dawn_side = false;
uniform float sky_clock = 0.0;
uniform vec2 omen;
uniform vec3 sunlight = vec3(-.69,.55,-.47);

float hash_sky(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise_sky(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash_sky(i),hash_sky(i+vec2(1.,0.)),f.x),
		mix(hash_sky(i+vec2(0.,1.)),hash_sky(i+1.),f.x),f.y);
}

// Project the sky onto a prism around the horizon. Keep the angular origin
// outside the normal camera heading. Each curtain has a bright folded hem.
vec3 curtain(vec2 p, float time, float seed) {
	float x=p.x;
	float bend=sin(x*6.+time*.27+seed)*.042+sin(x*13.-time*.19+seed)*.018;
	float pleat=noise_sky(vec2(x*19.+time*.26,seed))-.5;
	float hem=.106+bend+pleat*.037+seed*.009;
	float y=p.y-hem;
	float ray=noise_sky(vec2(x*114.-time*.84,seed+time*.15));
	float rib=noise_sky(vec2(x*46.+time*.40,seed+time*.19));
	float falloff=exp(-max(0.,y)*(8.5+5.*rib));
	float bright=smoothstep(-.032,.024,y)*falloff;
	float shape=.34+.66*noise_sky(vec2(x*4.4-time*.23,seed+6.6));
	vec3 hue=mix(vec3(.045,.94,.71),vec3(.37,.32,.94),smoothstep(.0,.13,y+pleat*.12));
	return hue*bright*shape*(.23+.46*ray+.49*rib);
}

float stars(vec2 p,float t) {
	vec2 id=floor(p);
	float seed=hash_sky(id);
	vec2 delta=fract(p)-.14-.72*vec2(hash_sky(id+.578),hash_sky(id+.227));
	float local=dot(delta,delta);
	float glow=exp(-local*93.)+.095*exp(-local*14.);
	return glow*step(.865,seed)*(.51+.22*sin(t*1.72+seed*348.));
}

void vertex() {
	// Keep the outer sphere at infinity even when looking back across the
	// valley from a map edge. Near-plane changes cannot clip the horizon.
	sky_direction=VERTEX;
	POSITION=PROJECTION_MATRIX*vec4(mat3(VIEW_MATRIX)*VERTEX,1.);
	POSITION.z=mix(CLIP_SPACE_FAR,1.,.000001)*POSITION.w;
}

void fragment() {
	vec3 dir=normalize(sky_direction);
	float h=max(0.,dir.y);
	vec3 sky=mix(vec3(.95,.83,.62),vec3(.21,.56,.78),smoothstep(.0,.48,h));
	sky=mix(sky,vec3(.105,.31,.60),smoothstep(.31,.98,h));
	vec3 light=normalize(sunlight);
	float facing=max(0.,dot(dir,light));
	float warm=pow(facing,9.);
	vec3 low=dawn_side ? vec3(1.,.79,.52) : vec3(1.,.55,.29);
	vec3 high=dawn_side ? vec3(.32,.54,.73) : vec3(.29,.26,.56);
	vec3 evening=mix(low,high,smoothstep(.04,.44,h));
	evening+=vec3(.21,.088,.05)*warm;
	sky=mix(sky,evening,sunset_amount);
	sky+=vec3(.52,.33,.13)*pow(facing,28.)+vec3(.64,.6,.34)*pow(facing,235.);
	vec2 p=dir.xz/(.39+h)*vec2(3.2,5.8)+vec2(17.,9.)+vec2(sky_clock*.009,0.);
	float cloud=noise_sky(p)*.57+noise_sky(p*2.6+12.)*.27+noise_sky(p*6.4+3.1)*.16;
	float bank=smoothstep(.48,.74,cloud)*smoothstep(.015,.16,h);
	vec3 clouds=mix(vec3(.75,.82,.86),vec3(.95,.55,.37),sunset_amount)+warm*.16;
	clouds+=vec3(.19,.12,.034)*(1.-smoothstep(.49,.67,cloud));
	sky=mix(sky,clouds,bank*.81);
	sky=mix(sky,vec3(1.,.995,.82),smoothstep(.9991,.99936,facing)*(1.-bank*.73));
	float dark=max(night_amount,omen.x);
	if (dark>.002) {
		float time=sky_clock;
		vec3 navy=mix(vec3(.085,.205,.345),vec3(.033,.059,.175),smoothstep(.0,.49,h));
		vec2 chart=vec2(atan(dir.x,-dir.z),h);
		float field=stars(chart*49.,time)+.43*stars(chart*84.+12.4,time);
		navy+=vec3(.76,.88,1.)*field*smoothstep(.008,.21,h);
		// Blend across the back seam of the cylindrical projection.
		float back=smoothstep(2.8,3.14159,abs(chart.x));
		vec2 uv=vec2(chart.x+.056*sin(h*5.+time*.12)+h*.14,h);
		vec3 aurora=curtain(uv,time,1.)+.71*curtain(uv*vec2(1.37,1.)+vec2(.55,.02),time,8.);
		if (back>0.) {
			uv.x-=sign(chart.x)*TAU;
			vec3 opposite=curtain(uv,time,1.)+.71*curtain(uv*vec2(1.37,1.)+vec2(.55,.02),time,8.);
			aurora=mix(aurora,opposite,back*.5);
		}
		vec3 ember=mix(vec3(1.,.31,.119),vec3(1.,.064,.021),omen.y);
		if (omen.x>.001) {
			navy=mix(navy,navy*vec3(1.75,.39,.62)+ember*.18*(1.-h),omen.x);
			aurora=mix(aurora,ember*aurora.g*1.41+vec3(.25,.023,.47)*aurora.b,omen.x);
		}
		navy+=aurora*smoothstep(.012,.102,h);
		vec3 moon_dir=normalize(vec3(-.25,.182,-1.));
		float angle=distance(dir,moon_dir);
		navy+=vec3(.31,.6,.89)*(.52*exp(-angle*10.)+.5*exp(-angle*42.));
		float moon=1.-smoothstep(.039,.042,angle);
		float maria=smoothstep(.41,.69,noise_sky((dir.xy-moon_dir.xy)*68.));
		vec3 moonlight=vec3(.83,.94,1.)*(.97-.21*maria+.03*cloud);
		navy=mix(navy,moonlight,moon);
		navy=mix(navy,vec3(.135,.235,.38),bank*.27);
		if (omen.x>.001) {
			// A dark disc crosses the moon as the Warlord enters the field.
			vec3 center=normalize(moon_dir+vec3(.099*(1.-omen.x),.0,.0));
			float d=distance(dir,center);
			float corona=abs(angle-.042);
			float rays=exp(-23.*corona)*(.46+.76*noise_sky(dir.xy*127.+time*.13));
			navy+=ember*(rays+exp(-125.*corona))*omen.x;
			navy=mix(navy,vec3(.061,.026,.097),(1.-smoothstep(.037,.04,d))*omen.x);
		}
		sky=mix(sky,navy,dark);
	}
	ALBEDO=sky;
}
