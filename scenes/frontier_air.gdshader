shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec2 eye;
uniform float clock;
uniform float night;
uniform vec2 omen;
varying vec3 tint;
varying float strength;

// A world-space tile follows the hero. Hidden edges wrap before they can pop.
void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	vec3 seed = fract(vec3(.75487767, .56984029, .3987421) * id);
	float phase = seed.y*6.28318;
	float t = clock*(.54 + seed.z*.52);
	vec2 drift = vec2(.46,.19)*clock + vec2(sin(t+phase),cos(t*.83+id))*.67;
	vec2 offset = mod(seed.xz*36. + drift - eye + 18., 36.) - 18.;
	vec2 at = offset+eye;
	float y = .79 + 3.2*seed.y + .46*sin(t*1.7 + phase);
	vec3 center = vec3(at.x,y,at.y);
	float flutter = .5+.5*sin(id*1.41+t*1.63);
	float size = mix(.102,.24,seed.z)*(.7+.5*flutter);
	strength = (1.-smoothstep(12.,17.9,length(offset))) * smoothstep(2.,6.,distance(CAMERA_POSITION_WORLD, center));
	strength *= mix(.29,.83,night)*(.15+.85*flutter*flutter);
	tint = mix(vec3(1.,.79,.37),vec3(.27,.96,.98),night*step(.40,seed.x));
	tint = mix(tint,vec3(1.,.47-.32*omen.y,.067),omen.x);
	strength *= 1.+omen.x*.67;
	VERTEX = center + (INV_VIEW_MATRIX * vec4(VERTEX.xy*size,0.,0.)).xyz;
}
void fragment() {
	vec2 p = (UV-.5)*2.;
	float r = dot(p,p);
	ALBEDO = tint;
	ALPHA = strength*(exp(-r*36.)+.22*exp(-r*5.));
}
