shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float clock;
varying vec3 local;
varying flat float phase;

void vertex() {
	// Six faces, a short stem and an off-centre cut. Keep both endpoints
	// on the shot axis so a travelling bolt still meets its target.
	float h=VERTEX.y+.5;
	float crown=smoothstep(.64,1.,h);
	VERTEX.xz*=mix(.67,1.,smoothstep(.0,.27,h))*(1.-crown*.97);
	VERTEX.x+=.12*sin(PI*h);
	local=VERTEX;
	phase=float(INSTANCE_ID)*1.937;
}

void fragment() {
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	float h=local.y+.5;
	vec3 eye=reflect(-VIEW,n);
	float facet=clamp(.47+.37*eye.x+.20*eye.y,.0,1.);
	float rim=1.-abs(dot(n,VIEW));
	// An internal fracture with a narrow moving caustic. The reflection
	// changes on each face as the shard turns towards the camera.
	float seam=h+.31*local.x+.18*local.z;
	float aa=max(.008,fwidth(seam));
	float crack=1.-smoothstep(.0,aa+.012,abs(seam-.41));
	float band=sin(5.*clock+phase+5.88*seam+eye.y*2.);
	float glint=smoothstep(.82,1.,band)*smoothstep(.09,.79,facet);
	vec3 core=mix(vec3(.028,.16,.41),COLOR.rgb,facet*.73+.22*h);
	vec3 frost=vec3(.67,1.,1.);
	float tip=smoothstep(.62,1.,h);
	ALBEDO=mix(core,frost,.44*tip+.42*rim*rim)+frost*(.42*glint+.22*crack);
}
