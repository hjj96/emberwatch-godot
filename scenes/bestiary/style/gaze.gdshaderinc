// Camera-independent, matte eyes. XY follows the target, Z is closure,
// W is concentration. Work in a unit frame with the front facing +Z.
#include "res://scenes/bestiary/style/expression.gdshaderinc"
uniform vec4 eyelid : source_color = vec4(.27,.16,.17,1.);

vec3 frontier_eye(vec2 p, float front, vec3 iris, vec2 lid, vec4 acting) {
	float tense = acting.w;
	float shut = acting.z;
	float aa = clamp(length(fwidth(p))*.36,.013,.235);
	vec2 q = p - acting.xy * vec2(.271,.213);
	q.y *= .873;
	float r = length(q);
	float lower = 1. - smoothstep(-.46,.27,q.y);
	float face = smoothstep(.015,.38,front);
	float radius = .529 - .058*tense;
	float disc = (1.-smoothstep(radius-aa,radius+aa,r))*face;
	float ring = 1.-smoothstep(radius-.085-aa,radius-.076+aa,r);
	float pupil = 1.-smoothstep(.341-.048*tense-aa,.345-.048*tense+aa,
		length((q-vec2(0.,.047))*vec2(1.05,.97)));
	vec3 umber = vec3(.121,.065,.105);
	vec3 pigment = mix(umber,iris*(.39+lower*.63),ring);
	pigment = mix(pigment,vec3(.074,.042,.084),pupil);
	float top = lid.y>0. ? lid.y+lid.x*p.x : .73+.076*p.x;
	// The upper lid tracks a vertical glance. The lower one travels less.
	top += .137*acting.y-.261*tense-.268*p.x*p.x;
	float bottom = -.89+.044*acting.y+.10*tense+.269*p.x*p.x;
	float seam = -.136+.127*p.x*p.x;
	top = mix(top,seam,shut);
	bottom = mix(bottom,seam,shut);
	float gap = min(top-p.y,p.y-bottom);
	float lid_line = mix(.042,.083,shut);
	float edge = min(gap,(front-.088)*1.13);
	float white = smoothstep(-aa,aa,edge);
	float border = smoothstep(-lid_line-aa,-lid_line+aa,edge);
	vec3 ivory = mix(vec3(.948,.855,.682),vec3(1.,.959,.822),smoothstep(-.72,-.39,p.y));
	vec3 dye = mix(ivory,pigment,disc);
	dye *= mix(vec3(.65,.587,.594),vec3(1.),smoothstep(.01,.176+aa,top-p.y));
	dye = mix(dye,umber,smoothstep(.83,1.,shut));
	if (!OUTPUT_IS_SRGB) {
		dye = pow(dye,vec3(2.2));
		umber = pow(umber,vec3(2.2));
	}
	vec3 leather = eyelid.rgb * mix(.67,1.,smoothstep(-.38,.69,p.y));
	return mix(mix(leather,umber*.68,border),dye,white);
}
