shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The mesh stores its finish in UV.x, shared with the rigid raider kit.
uniform float charge : hint_range(0,1.5) = 0.0;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 local;
varying float finish;

void vertex() {
	local = VERTEX;
	finish = UV.x;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n,VIEW)<0.) n=-n;
	NORMAL=n;
	vec3 normal=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	vec3 reflection=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	float edge=pow(1.-clamp(dot(n,VIEW),0.,1.),2.3);
	float sky=smoothstep(-.4,.94,normal.y);
	vec2 uv=local.xz+local.y*vec2(.65,-.79);
	float scratch=texture(grain,uv*vec2(4.,1.4)).r-.38;
	vec3 tint=COLOR.rgb;
	bool steel=abs(finish-1.)<.5;
	bool gem=abs(finish-5.)<.5;
	float glint=1.-smoothstep(.0,.13,abs(reflection.y-.31*reflection.x-.23));
	float band=1.-smoothstep(.0,.19,abs(local.z-1.6*charge+.26*local.x));
	ALBEDO=tint*(.94+.10*sky+.13*scratch);
	ROUGHNESS=gem?.22:(steel?.34-.055*scratch:.83);
	METALLIC=steel?.5:0.;
	SPECULAR=steel||gem?.67:.22;
	EMISSION=tint*(.068+edge*.20);
	if (steel) {
		EMISSION+=mix(tint,vec3(1.,.96,.79),.19)*(.14*sky+.33*glint+.22*edge+.27*charge*band);
	}
	if (gem) {
		EMISSION=tint*(.74+.23*sky+1.52*charge)+vec3(.64,.85,1.)*(glint*.31+edge*.40);
	}
}
