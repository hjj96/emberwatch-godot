shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float clock;
uniform float fury;
varying vec3 local;

void vertex() {
	local=VERTEX;
}

void fragment() {
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL=dot(n,VIEW)<.0 ? -n : n;
	float rim=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	vec3 bronze=vec3(.87,.48,.125);
	vec3 steel=vec3(.108,.083,.162);
	vec3 fire=mix(vec3(1.,.51,.069),vec3(1.,.078,.009),fury);
	float h=UV.y;
	float heat=0.;
	vec3 base=steel;
	if (UV.x<.5) {
		float ring=1.-smoothstep(.0,.038,min(abs(h-.238),abs(h-.5)));
		float diamond=abs(local.y-.333)+abs(fract(atan(local.x,local.z+.00001)*8./TAU+.5)-.5)*.216;
		float motif=1.-smoothstep(.034,.059,diamond);
		base=mix(steel,bronze,max(ring,motif));
		heat=motif+.32*ring;
	} else if (UV.x<1.5) {
		float cuff=smoothstep(.15,.168,h)*(1.-smoothstep(.23,.27,h));
		float veins=1.-smoothstep(.016,.047,abs(fract(h*4.2+local.z*.54)-.5));
		base=mix(steel,bronze,cuff);
		base=mix(base,vec3(.97,.89,.73),smoothstep(.43,.88,h));
		heat=.32*cuff+smoothstep(.31,.96,h)*(.33+1.17*fury)+veins*.51*fury;
	} else {
		base=mix(steel,bronze,smoothstep(.04,.31,h));
		heat=.16+smoothstep(.38,.93,h)*(.4+fury);
	}
	ALBEDO=base;
	EMISSION=fire*heat*(.79+.16*sin(.7+clock*5.+local.y*3.))+.18*rim*rim*bronze;
	METALLIC=.38;
	ROUGHNESS=.42;
}
