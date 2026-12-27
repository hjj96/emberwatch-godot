shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying vec3 local;
varying flat float phase;

void vertex() {
	local=VERTEX;
	float h=VERTEX.y+.5;
	phase=clock*8.7+float(INSTANCE_ID)*1.78;
	float bend=phase-h*4.4;
	float taper=1.-.94*h*h;
	VERTEX.xz*=taper*(.89+.14*cos(bend*1.6));
	VERTEX.xz+=h*vec2(sin(bend)*.22,cos(bend*1.24)*.16);
	VERTEX.y+=h*h*.16*sin(phase*1.3);
}

void fragment() {
	float h=local.y+.5;
	vec2 p=vec2(local.x+.63*local.z,h);
	vec2 uv=vec2(p.x*.62+phase*.051,h*.61-phase*.124);
	vec2 grain=texture(brush,uv).rg-.5;
	float wisps=texture(brush,1.93*uv+grain*.39).r-.5;
	float edge=1.-abs(dot(normalize(NORMAL),VIEW));
	float heat=1.05-h*.83+.91*grain.x+.37*wisps-edge*.38;
	vec3 ember=mix(vec3(.74,.054,.009),COLOR.rgb,smoothstep(.04,.57,heat));
	vec3 flame=mix(ember,vec3(1.,.88,.18),smoothstep(.48,.84,heat));
	ALBEDO=mix(flame,vec3(1.,.98,.83),smoothstep(.84,1.16,heat));
	ALPHA=smoothstep(.06,.43,heat)*(1.-smoothstep(.83,1.,h))*(1.-edge*.36);
}
