shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float age = 0.0;
uniform float span = 1.0;
varying vec3 ember;

void vertex() {
	// One shared MultiMesh. Even in a volley each flake needs no CPU update.
	vec4 s = INSTANCE_CUSTOM;
	float life = clamp((age - s.a * .50 - .11) / (.33 + .055*s.g),0.,1.);
	float rise = 1.0-pow(1.-life,1.45);
	float spin = life * (3.8 + s.b * 6.) + s.r*6.28;
	float size = (.016+.035*s.b) * smoothstep(.0,.17,life) * (1.0-smoothstep(.5,1.,life));
	vec3 pos = VERTEX * size * vec3(1.,1.+s.g*1.65,1.) * sqrt(span);
	float c=cos(spin);
	float sn=sin(spin);
	pos.xy=mat2(vec2(c,sn),vec2(-sn,c))*pos.xy;
	pos.yz=mat2(vec2(c,sn),vec2(-sn,c))*pos.yz;
	pos += vec3(s.r-.5,s.a*.27,s.g-.5) * vec3(1.47,1.,1.08)*span;
	pos += vec3(.16*sin(spin*.86)+.32*life,.99+s.g*.47,.23*cos(spin*.67))*rise;
	VERTEX = pos;
	float hot = 1.0-smoothstep(.13,.81,life);
	ember = mix(vec3(.215,.148,.12),mix(vec3(1.,.31,.04),vec3(1.,.94,.53),hot),hot);
	if (!OUTPUT_IS_SRGB) { ember=pow(ember,vec3(2.2)); }
}
void fragment() {
	ALBEDO = ember * 1.2;
}
