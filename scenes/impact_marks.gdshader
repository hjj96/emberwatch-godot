shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scenes/scene_depth.gdshaderinc"
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;

varying flat vec4 footprint;
varying flat vec3 state;
void vertex() {
	footprint=vec4(MODEL_MATRIX[3].xyz,length(MODEL_MATRIX[0].xyz)*.5);
	state=INSTANCE_CUSTOM.xyz;
}

// Nearest two grains yield both the fractured edge and a stable facet tint.
vec3 fracture(vec2 uv) {
	vec2 cell=floor(uv);
	vec2 local=fract(uv);
	float d0=4.;
	float d1=4.;
	float tint=0.;
	for (int i=-1;i<=1;i++) {
		for (int j=-1;j<=1;j++) {
			vec2 n=vec2(float(i),float(j));
			vec3 h=fract((cell+n).xyx*vec3(.1031,.11369,.13787));
			h+=dot(h,h.yzx+19.19);
			vec2 offset=fract((h.xx+h.yz)*h.zy);
			vec2 delta=n-local+.14+.72*offset;
			float d=dot(delta,delta);
			d1=min(d1,max(d,d0));
			if (d<d0) {
				d0=d;
				tint=offset.x;
			}
		}
	}
	return vec3(d1-d0,d0,tint);
}

float trace(float d, float half_width, float aa) {
	return 1.-smoothstep(half_width,half_width+aa,abs(d));
}

void fragment() {
	vec3 p=(INV_VIEW_MATRIX*vec4(view_position(SCREEN_UV,INV_PROJECTION_MATRIX),1.)).xyz;
	vec3 n=cross(dFdx(p),dFdy(p));
	vec3 delta=p-footprint.xyz;
	vec2 q=delta.xz/footprint.w;
	float r=length(q);
	float aa=clamp(fwidth(r),.004,.095);
	// Project onto the real ground. Reject walls, bodies and silhouettes.
	float ground=smoothstep(.57,.84,abs(n.y)/max(.000001,length(n)));
	ground*=1.-smoothstep(.078,.34,abs(delta.y));
	if (r>=1. || ground<.01) discard;
	int kind=int(state.x*8.+.5);
	float t=state.y;
	float seed=state.z;
	vec2 offset=vec2(seed,seed*.39);
	vec3 grain=textureLod(brush,q*.57+offset,.58).rgb-.5;
	vec2 warp=textureLod(brush,q*.21+offset.yx,1.55).rb-.5;
	float edge=r+warp.x*.41+grain.b*.24;
	float front=.15+.75*smoothstep(0.,.16,t);
	float mask=(1.-smoothstep(front-.12,front+.04,edge))*(1.-smoothstep(.8,1.,r));
	float fall=1.-smoothstep(.56,1.,t);
	float a=atan(q.y,q.x+.00001)+seed*6.28;
	float light=1.-smoothstep(.12,.84,t);
	float coverage=mask*.76;
	vec3 col=vec3(.18,.108,.089);
	if (kind<=2) {
		vec3 rock=fracture(q*(kind==2 ? 3.9 : 3.3)+offset*9.+grain.rb*.27);
		float cracks=trace(rock.x,.013,aa*2.85);
		float lines=trace(rock.x,.0,aa*6.+.15);
		if (kind==0) {
			float bevel=smoothstep(.54,.65,edge)*(1.-smoothstep(.66,.79,edge));
			col=mix(vec3(.11,.072,.077),vec3(.74,.52,.33),bevel*(.56+.44*rock.z));
			col+=.14*(rock.z-cracks)+.14*grain.y;
			coverage=mask*(.46+.33*cracks+.13*grain.r);
		} else if (kind==1) {
			float lava=light*(.67+.33*sin(rock.z*13.+t*17.));
			float glow=cracks*lava+trace(edge-.64,.017,.089)*(.47+grain.g)*light;
			col=vec3(.115,.058,.065)+.073*rock.z;
			col+=vec3(.74,.091,.005)*(lines+.67*(1.-r))*lava;
			col+=vec3(1.,.51,.051)*glow+vec3(1.,.34,.04)*smoothstep(.175,.3,grain.g)*light;
			coverage=mask*(.74+.23*cracks);
		} else {
			float shine=trace(q.x*.76-q.y*.37+rock.z*.16-2.6*t+.7,.023,.082);
			col=mix(vec3(.035,.22,.46),vec3(.42,.85,.98),.78*rock.z+.24*lines);
			col+=vec3(.48,.81,.94)*(cracks*.9+shine+.26*light);
			coverage=mask*(.5+.32*cracks+.14*rock.z)*smoothstep(.05,.46,rock.z+fall*.56);
		}
	} else if (kind==3) {
		// Irregular, forked ground current, followed by a fainter return stroke.
		float zig=abs(fract(r*4.6+seed)-.5);
		float phase=a*6.+1.95*zig+warp.r*5.5+grain.b*4.61;
		float ramp=smoothstep(.13,.25,r);
		float main_arc=abs(fract(phase/TAU)-.5)*r;
		float limb=abs(fract(phase/TAU+2.16*r+seed)-.5)*r;
		float wire=trace(main_arc,.003,aa*1.34)+.74*ramp*trace(limb,.0,aa);
		float glow=trace(main_arc,.0,.08)+.67*(1.-smoothstep(.0,.38,r));
		float flash=.15+.85*light+.6*trace(t-.36,.017,.061);
		col=vec3(.045,.23,.64)+vec3(.61,.91,1.)*wire*flash+.14*glow;
		coverage=mask*clamp((.14+glow*.42+wire)*flash,.0,1.);
	} else if (kind==4) {
		vec3 cell=fracture(q*3.25+offset*9.);
		float wave=fract(t*2.87+cell.z);
		float bubble=trace(sqrt(cell.y)-wave*.41,.017,aa*2.8)*sin(PI*wave);
		float scum=trace(edge-.66,.01,.084);
		col=mix(vec3(.033,.15,.116),vec3(.35,.76,.065),clamp(.27+scum*.58+grain.r+.2*cell.z,.0,1.));
		col+=vec3(.52,.79,.19)*bubble;
		coverage=mask*(.68+.21*bubble);
	} else if (kind==5) {
		float angle=a*3.+r*13.+t*7.;
		float spiral=abs(fract(angle/TAU)-.5);
		float arms=trace(spiral,.013,aa*1.9+.08);
		float halo=trace(r-.71*(1.-.56*t*t),.013,aa);
		float dashes=smoothstep(.04,.18,cos(14.*a-4.*t));
		col=vec3(.13,.042,.25)+vec3(.52,.14,.87)*arms;
		col+=vec3(.84,.71,1.)*halo*dashes;
		coverage=mask*(.56+.36*arms+.33*halo);
	} else {
		// Three pressure crests drift apart and vanish in the same order.
		float waves=fract(3.2*r-t*2.7+.054*sin(a*8.+t*8.));
		float crest=trace(waves-.5,.03,aa*3.2+.034);
		col=mix(vec3(.78,.28,.05),vec3(1.,.91,.54),crest);
		coverage=mask*(.09+.73*crest)*(1.-smoothstep(.22,.96,t));
	}
	ALBEDO=clamp(col,vec3(0.),vec3(1.));
	ALPHA=min(coverage,.96)*fall*ground;
}
