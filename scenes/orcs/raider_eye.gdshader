shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;

// Keep the pupil's authored convergence in the moving EyeL and EyeR frames.
// Cornea, iris, pupil and both glints fit in the original eye-white draw.
uniform vec2 center;
uniform vec4 iris:source_color;
uniform bool magic;
varying vec3 local;

void vertex() {
	local=VERTEX;
}

void fragment() {
	vec2 p=(local.xy-center*vec2(.91,.82))*vec2(1.,.89);
	float aa=clamp(length(fwidth(p))*.56,.001,.039);
	float r=length(p);
	float opening=smoothstep(-.032,.053,local.z);
	float rim=1.-smoothstep(.068-aa,.068+aa,r);
	float disc=1.-smoothstep(.057-aa,.057+aa,r);
	float hole=length(p*vec2(magic ? 1.52 : 1.05,.94));
	float pupil=1.-smoothstep(.040-aa,.040+aa,hole);
	float lid=1.-smoothstep(.028,.145,local.y);
	vec3 white=mix(vec3(.41,.305,.23),vec3(.916,.837,.681),.10+.9*lid);
	float rays=cos(17.*atan(p.y,p.x+.00001))*(1.-smoothstep(.007,.017,aa));
	vec3 pigment=iris.rgb*(.82-.24*p.y/.075+.082*rays);
	vec3 iris_color=mix(vec3(.16,.064,.027),pigment,disc);
	vec3 paint=mix(white,mix(iris_color,vec3(.076,.047,.067),pupil),opening*rim);
	float glint=1.-smoothstep(.012-aa,.012+aa,distance(p,vec2(-.021,.025)));
	glint+=.65*(1.-smoothstep(.006-aa,.006+aa,distance(p,vec2(.023,-.026))));
	float upper=smoothstep(.071,.14,local.y);
	ALBEDO=mix(paint,vec3(.132,.076,.073),upper*.88);
	EMISSION=vec3(1.,.977,.88)*glint*opening+paint*(magic ? .46 : .17);
	SPECULAR=.51;
	ROUGHNESS=.25;
}
