shader_type spatial;
render_mode cull_disabled,unshaded,skip_vertex_transform;

uniform float clock=0.;
uniform float night=0.;
uniform float dusk=0.;

void vertex() {
	float action=INSTANCE_CUSTOM.a;
	float seed=fract(INSTANCE_CUSTOM.g);
	float side=fract(23.571*seed);
	float bend=fract(11.451*seed);
	bool birch=INSTANCE_CUSTOM.b>.5;
	bool ambient=action<1.5;
	bool landing=action>2.5;
	float age=clock-INSTANCE_CUSTOM.r;
	float life=landing ? .96 : 1.48;
	float t=ambient ? fract(seed+clock*(.127+.059*side)) : clamp(age/life,0.,1.);
	float size=(.081+.055*side)*(ambient ? .91 : 1.23);
	size*=smoothstep(0.,.075,t)*(1.-smoothstep(.76,1.,t));
	if (action>3.5) {
		vec3 pos=MODEL_MATRIX[3].xyz;
		vec2 grain=vec2(sin(seed*TAU),cos(seed*TAU));
		vec2 across=vec2(-grain.y,grain.x);
		pos.xz+=(VERTEX.y*grain+VERTEX.x*across)*(.102+.068*bend);
		pos.y+=VERTEX.z*.13+.021*VERTEX.y;
		vec3 dry=INSTANCE_CUSTOM.b>1.5 ? vec3(.71,.63,.227) : vec3(.951,.53,.127);
		dry*=.65+.24*side+.091*step(0.,VERTEX.x);
		dry*=mix(vec3(1.),vec3(.29,.39,.61),night);
		COLOR=vec4(OUTPUT_IS_SRGB ? dry : pow(dry,vec3(2.2)),1.);
		VERTEX=(VIEW_MATRIX*vec4(pos,1.)).xyz;
	} else if (action<.5 || size<.001) {
		VERTEX=vec3(0.,0.,1.);
	} else {
		float angle=seed*TAU+2.7;
		vec3 pos=MODEL_MATRIX[3].xyz;
		float h=length(MODEL_MATRIX[1].xyz);
		float turn=mix(8.,16.,bend)*t+angle;
		vec2 outward=vec2(cos(angle),sin(angle));
		float offset=sin(turn)*.23;
		if (ambient) {
			pos.xz+=outward*(.85+.48*side+offset)+vec2(1.6,.68)*t+vec2(-.18,.34)*cos(turn*.89);
			pos.y+=max(.0,h*(1.12-.43*bend-t*1.11)+offset*.41);
		} else {
			float rise=(landing ? 2.9 : 1.4)*(.64+.46*side);
			pos.y+=max(0.,h*(.69+.51*bend)*(1.-t)+rise*t-(rise+.3)*t*t);
			pos.xz+=outward*((landing ? .04 : .56)+t*(.86+side*1.1))+vec2(.39,.17)*t;
			pos.xz+=vec2(outward.y,-outward.x)*offset;
		}
		vec3 local=VERTEX*size;
		local.x*=birch ? 1. : .45;
		vec3 tangent=vec3(cos(turn),0.,sin(turn));
		vec3 across=vec3(-tangent.z,0.,tangent.x);
		float spin=turn*1.74;
		vec3 ray=across*cos(spin)+vec3(0.,sin(spin),0.);
		vec3 normal=cross(tangent,ray);
		pos+=local.x*tangent+local.y*ray+local.z*normal;
		VERTEX=(VIEW_MATRIX*vec4(pos,1.)).xyz;
		vec3 color=vec3(.39,.64,.27);
		if (birch) color=INSTANCE_CUSTOM.b>1.5 ? vec3(.79,.84,.285) : vec3(1.,.645,.163);
		color*=.66+.3*abs(normal.y)+.11*bend+.11*step(0.,local.x);
		color*=mix(vec3(1.),vec3(1.12,.84,.61),dusk)*mix(vec3(1.),vec3(.395,.59,.79),night);
		COLOR=vec4(OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2)),1.);
	}
}

void fragment() {
	ALBEDO=COLOR.rgb;
}
