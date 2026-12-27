shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying flat float phase;

void vertex() {
	phase=sin(dot(MODEL_MATRIX[3].xz,vec2(.73,.41)))*8.;
}

float band(float x, float width, float feather) {
	return 1.-smoothstep(width,width+feather,abs(x));
}

void fragment() {
	vec2 p=(UV-.5)*7.4;
	float r=length(p);
	float aa=clamp(fwidth(r),.004,.095);
	if (r>3.64) discard;
	vec3 hue=COLOR.rgb;
	float t=clock*2.7+phase;
	// Tilt the luminous stream to match the orbit of the stone fragments.
	vec2 q=mat2(vec2(.952,-.305),vec2(.305,.952))*p;
	vec2 plane=vec2(q.x,q.y*3.07);
	float rho=length(plane);
	float theta=atan(plane.y,plane.x+.00001);
	// A repeated angular coordinate joins cleanly on the far side.
	vec2 warp=vec2(theta/TAU-t*.24+rho*.19,rho*.39-t*.013);
	vec3 grain=textureLod(brush,warp,1.9).rgb;
	float veins=textureLod(brush,warp*vec2(1.,4.7)+grain.rb*.047,1.4).r;
	float mask=smoothstep(.86,1.27,rho)*(1.-smoothstep(1.7,3.54,rho));
	float behind=1.-smoothstep(-.02,.08,q.y);
	mask*=1.-behind*(1.-smoothstep(.97,1.036,r));
	float stream=mask*(.21+.46*smoothstep(.32,.68,grain.r)+.17*sin(39.*rho+theta*3.-t));
	stream*=.31+.52*smoothstep(.29,.76,veins);
	float edge=band(r-1.014,.011,.036+aa);
	float halo=band(r-1.045,.0,.32);
	float fold=band(r-.91,.014,.025+aa)*smoothstep(.04,.75,-q.y);
	// Diffraction around the rim, hottest where it meets the near-side disk.
	vec3 tint=mix(hue,vec3(1.,.86,.89),smoothstep(.39,.84,veins)*.38);
	vec3 light=tint*stream*.66+hue*halo*.29;
	light+=vec3(.97,.91,1.)*(edge+.51*fold);
	ALBEDO=light;
	ALPHA=COLOR.a;
}
