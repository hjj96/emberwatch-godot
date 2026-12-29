shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The plane follows Frontier's 1 m bilinear heightfield. Coverage is sampled
// per grid vertex, not per screen pixel. Both textures are static while aimed.
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform sampler2D cover : filter_nearest, repeat_disable;
uniform float span;
uniform float reach;
uniform float previous_reach;
uniform vec2 footprints;
uniform int sample_shape;
uniform float minimum;
uniform bool indirect;
uniform float arc;
uniform float bolt_rise;
uniform float target_height;
uniform vec3 muzzle;
uniform vec3 clear_ink : source_color = vec3(.38, .97, .81);
// Cool slate hatch means obstructed fire. Reserve red for hostile attacks.
uniform vec3 cover_ink : source_color = vec3(.47, .59, .78);
uniform int zone_count = 0;
uniform vec3 zones[16];
uniform vec3 arcs[16];
varying float quiet;
varying vec2 offset;
varying float blocked;

float floor_at(vec2 p) {
	return textureLod(terrain, p/float(textureSize(terrain,0).x)+0.5, 0.).r;
}

void vertex() {
	offset = VERTEX.xz;
	vec2 at = offset + MODEL_MATRIX[3].xz;
	// Bounded per vertex, never per pixel. Silence the ally overlay only
	// where an incoming hit needs contrast, including line-of-sight hatching.
	quiet = 1.;
	for (int i = 0; i < zone_count; i++) {
		vec2 delta = at-zones[i].xy;
		float radial = length(delta);
		float dist = radial-zones[i].z;
		if (arcs[i].z>0.) {
			dist = max(dist,arcs[i].z*radial-dot(arcs[i].xy,delta));
		}
		quiet = min(quiet,smoothstep(.0,.56,dist));
	}
	float floor_y = floor_at(at);
	VERTEX.y = floor_y+.065;
	float d = length(offset);
	blocked = 0.;
	if (!indirect && d>0.1 && d<reach+1.1) {
		vec2 fwd = offset/d;
		vec2 source = -fwd*muzzle.z + vec2(-fwd.y, fwd.x)*muzzle.x;
		float finish = floor_y + target_height;
		float distance_to_target = length(vec3(offset-source, finish-muzzle.y));
		float lift = bolt_rise > 0. ? min(arc, distance_to_target*bolt_rise) : arc;
		int steps = max(2, int(ceil(distance_to_target/.24)));
		for (int i=1; i<steps; i++) {
			float u = float(i)/float(steps);
			vec2 point = mix(source, offset, u);
			float top = textureLod(cover,point/span+.5,0.).r;
			if (top == 0.) continue;
			top = top < 0. ? floor_at(point+MODEL_MATRIX[3].xz)-top : top-16.;
			float y = mix(muzzle.y, finish, u) + sin(u*PI)*lift;
			if (top >= y) {
				blocked = 1.;
				break;
			}
		}
	}
}

void fragment() {
	float d = length(offset);
	float edge = max(.018,fwidth(d)*.62);
	float inner = 1.-smoothstep(minimum+.05, minimum+.1+edge, d);
	float mask = max(inner,smoothstep(.01,.99,blocked));
	float alpha = 1.-smoothstep(reach-edge,reach+edge,d);
	if (alpha <= 0.) discard;
	// Continuous border with a mark every 15 degrees. Faint 5 m dashes
	// make the radius visible even with its far edge outside the camera.
	float inset = reach-d;
	float rim = 1.-smoothstep(.102-edge, .102+edge, inset);
	float dial = atan(offset.y,offset.x)*12./PI;
	float tick = 1.-smoothstep(.012,.036,abs(fract(dial+.5)-.5));
	tick *= 1.-smoothstep(.32,.43,inset);
	float fade = 1.-smoothstep(0.,1.05,inset);
	float limit = 1.-smoothstep(.036,.065+edge,abs(d-minimum));
	float graduations = 1.-smoothstep(.012,.036+edge,abs(mod(d+2.5,5.)-2.5));
	graduations *= smoothstep(.1,.45,sin(dial*TAU*3.))*smoothstep(.5,.8,inset);
	graduations *= smoothstep(1.0,1.2,d-minimum)*(1.-smoothstep(.05,.17,edge));
	float line = max(max(max(rim,tick),graduations*.30),limit*step(.75,minimum));
	float band = (offset.x+offset.y)*1.6;
	float hatch = smoothstep(.62,.85,sin(band*TAU))*(1.-smoothstep(.10,.43,fwidth(band)));
	ALBEDO = mix(clear_ink,cover_ink,mask*.88);
	ALPHA = alpha*min(.92,.047+fade*.13+mask*(.064+.126*hatch)+line*.75);
	vec3 prior_ink = vec3(1.,.61,.16);
	if (previous_reach > 0.) {
		float previous = 1.-smoothstep(.045,.09+edge,abs(d-previous_reach));
		ALBEDO = mix(ALBEDO,prior_ink,previous);
		ALPHA = max(ALPHA,.94*previous);
	} else if (footprints.y > .0) {
		float sample_at = min(reach*.55,max(3.8,minimum+footprints.y));
		float dist = length(offset-vec2(0.,-sample_at));
		if (sample_shape == 1) {
			// A short segment with round caps uses the same closest-point
			// distance as the line attack in forge_combat.
			dist = length(offset-vec2(0.,clamp(offset.y,-reach*.65,-1.1)));
		} else if (sample_shape == 2) {
			dist = d;
		}
		float prior = (1.-smoothstep(.045,.09+edge,abs(dist-footprints.x)))*step(.01,footprints.x);
		float proposed = 1.-smoothstep(.045,.09+edge,abs(dist-footprints.y));
		float growth = step(footprints.x,dist)*step(dist,footprints.y);
		ALBEDO = mix(ALBEDO,clear_ink,max(proposed,growth));
		ALBEDO = mix(ALBEDO,prior_ink,prior);
		ALPHA = max(ALPHA,max(.94*max(prior,proposed),growth*.23));
	}
	ALPHA *= mix(.07,1.,quiet);
}
