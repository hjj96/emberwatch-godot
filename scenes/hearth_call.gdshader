shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float radius;
uniform float age;
uniform float intensity;
varying vec2 point;

void vertex() {
	// Only cover the ground the shockwave has reached.
	VERTEX.xz *= radius+1.25;
	point = VERTEX.xz;
	VERTEX.y += .083;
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
	float ripples = .080*sin(27.*angle+age*7.) + .042*cos(53.*angle-age*13.);
	float flame = abs(front+ripples);
	float wave = 1.-smoothstep(.055,.105+edge,flame);
	float tail = 1.-smoothstep(.025,.050+edge,abs(front-.28-ripples*.43));
	float ring = 1.-smoothstep(.02,.046+edge,abs(front-1.54));
	float glyph = 1.-smoothstep(.020,.042+edge,runes(turn+.03*age,front-.91,30.));
	float veil = smoothstep(4.2,6.,radius);
	float ink = max(wave,max(.92*tail,max(glyph,ring)*veil));
	// A second, anchored seal marks the source while the outer band expands.
	float fixed_ink = 1.-smoothstep(.018,.036+edge,abs(abs(d-2.69)-.61));
	fixed_ink = max(fixed_ink,1.-smoothstep(.026,.043+edge,runes(turn-.035*age,d-2.69,12.)));
	float wake = smoothstep(1.6,3.8,radius)*(1.-smoothstep(.56,1.27,age));
	ink = max(ink,fixed_ink*wake);
	float glow = 1.-smoothstep(.05,.94,flame);
	float ash = smoothstep(-.19,.25,front)*(1.-smoothstep(1.5,3.3,front));
	ash = max(ash,wake*(1.-smoothstep(.60,1.02,abs(d-2.69))));
	float opacity = max(ink,.55*glow+.54*ash);
	vec3 heat = mix(vec3(.44,.082,.022),vec3(1.,.34,.018),glow);
	ALBEDO = mix(heat,vec3(1.,.82,.33)+wave*vec3(.18,.16,.42),ink);
	ALPHA = min(1.,opacity)*intensity*smoothstep(.2,1.4,radius);
}
