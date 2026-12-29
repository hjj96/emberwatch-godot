shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
#include "res://scenes/hearth_terrain.gdshaderinc"
uniform float radius;
uniform float age;
uniform float intensity;
varying vec2 point;

void vertex() {
	// Only cover the ground the shockwave has reached.
	VERTEX.xz *= radius+1.25;
	point = VERTEX.xz;
	VERTEX.y += .083;
	VERTEX.y += surface_delta(VERTEX.xz,MODEL_MATRIX[3].xyz);
}

// Fold the circle into sectors, then carve fork, lozenge and arrow runes.
float runes(float turn, float depth, float count) {
	float index = turn*count;
	float x = abs(fract(index+.5)-.5)*1.75;
	float y = depth;
	float shaft = max(x,abs(y)-.43);
	float branch = max(abs(y-x-.035)*.707,x-.29);
	float arrow = max(abs(y+x-.39)*.707,x-.31);
	float diamond = abs(x+abs(y)*.78-.30)*.77;
	float mark = mod(floor(index+.5),3.0);
	if (mark < 1.) return min(shaft,branch);
	if (mark < 2.) return min(shaft,arrow);
	return diamond;
}

void fragment() {
	float d = length(point);
	float front = radius-d;
	if (front < -1.25 || d < .95) discard;
	float turn = atan(point.y,point.x)/TAU;
	float angle = turn*TAU;
	float edge = max(.022, fwidth(d)*.65);
	vec3 cinders=texture(brush,point*.23).rgb-.5;
	vec2 flow=vec2(sin(angle),cos(angle))*age*.68;
	vec3 ripple=texture(brush,point*.126+flow).rgb-.5;
	float ripples=.068*sin(27.*angle+age*7.)+.22*ripple.b+.073*cinders.r;
	float flame=abs(front+ripples);
	float wave=1.-smoothstep(.068,.135+edge,flame);
	float tail=1.-smoothstep(.013,.032+edge,abs(front-.36-ripples*.63));
	float ring=1.-smoothstep(.015,.038+edge,abs(front-1.68));
	float glyph=1.-smoothstep(.031,.055+edge,runes(turn,front-1.02,32.));
	float veil=smoothstep(4.2,6.,radius);
	float ink=max(wave,max(.92*tail,max(glyph,ring)*veil));
	float glow=1.-smoothstep(.07,.96,flame);
	float ash=smoothstep(-.19,.25,front)*(1.-smoothstep(1.63,3.48,front+cinders.b*1.7));
	// Hairline burnt channels widen behind the wave then break into coals.
	float fissure=abs(fract(32.*turn+cinders.r*.54+.13*sin(d*4.6+angle*4.))-.5)*d*.19;
	float channels=(1.-smoothstep(.011,.04+edge,fissure))*(.46+.39*sin(d*3.+angle*29.));
	float trail=smoothstep(1.36,2.1,front)*(1.-smoothstep(2.35,6.76,front));
	float ember=smoothstep(.117,.28,cinders.b+cinders.g)*(.75+.25*cos(age*21.+angle));
	float hot=clamp(channels+ember,0.,1.);
	vec3 scorch=mix(vec3(.086,.045,.073),vec3(.48,.091,.022),ash*.89);
	scorch+=vec3(.79,.28,.015)*hot;
	vec3 heat=mix(scorch,vec3(1.,.34,.018),glow);
	float opacity=max(ink,.55*glow+.52*ash)+trail*(.32+.54*hot);
	ALBEDO=mix(heat,vec3(1.,.80,.24)+wave*vec3(.12,.19,.54),ink);
	ALPHA=min(1.,opacity)*intensity*smoothstep(.2,1.4,radius);
}
