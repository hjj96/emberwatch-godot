shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

varying vec2 p;
varying vec2 trail;
varying float reach;
varying float phase;

void vertex() {
	// Keep the lens round in either projection. The tail follows the recent
	// travel projected onto the camera plane, even when looking down the arc.
	float radius = length(MODELVIEW_MATRIX[0].xyz);
	vec2 velocity = (VIEW_MATRIX * vec4(INSTANCE_CUSTOM.xyz, 0.0)).xy / radius;
	reach = min(length(velocity), 11.0);
	vec2 axis = reach > 0.001 ? normalize(velocity) : vec2(1.0, 0.0);
	trail = vec2(mix(-reach - 2.4, 2.4, UV.x), (0.5 - UV.y) * 4.8);
	p = axis * trail.x + vec2(-axis.y, axis.x) * trail.y;
	phase = INSTANCE_CUSTOM.w * 6.2831853;
	POSITION = PROJECTION_MATRIX * vec4(MODELVIEW_MATRIX[3].xyz + vec3(p * radius, 0.0), 1.0);
}

void fragment() {
	float r = length(p);
	float u = clamp(-trail.x / max(reach, 0.01), 0.0, 1.0);
	float taper = (1.0-u) * smoothstep(0.0, 0.65, -trail.x);
	float y = abs(trail.y + 0.21 * u * sin(phase + u * 5.0));
	float streak = taper * (1.0 - smoothstep(0.0, 0.07 + 0.72 * taper, y));
	float haze = pow(max(0.0, 1.0 - r / 2.4), 2.0);
	float spark = 0.0;
	for (int i=0; i<3; i++) {
		float offset = float(i) * 2.0944;
		float s = fract(phase * 0.32 + float(i) / 3.0);
		vec2 fleck = vec2(-s*reach, sin(phase+offset)*(0.68+s));
		spark += (1.0-s) * (1.0-smoothstep(0.035,0.21,length(trail-fleck)));
	}
	// Translucent amber shell with a hot core, a curved lower rim and glint.
	float skin = 1.0 - smoothstep(0.91, 1.02, r);
	float rim = smoothstep(0.65, 0.94, r) * skin;
	float ember = 1.0 - smoothstep(0.07,0.64,length(p-vec2(0.0,0.08*sin(phase))));
	float shine = 1.0-smoothstep(0.04,0.19,length((p-vec2(-0.4,0.48))*vec2(0.8,1.25)));
	vec3 amber = mix(vec3(1.0,0.24,0.025), vec3(1.0,0.57,0.045), skin*0.52+streak*0.46);
	amber = mix(amber, vec3(1.0,0.79,0.24), rim * (0.55-0.38*p.y));
	ALBEDO = mix(amber,vec3(1.0,0.96,0.67),clamp(ember*0.96+shine+spark,0.0,1.0));
	ALPHA = clamp(max(0.59*skin+0.29*rim+0.36*ember+shine, 0.78*haze+0.89*streak+spark),0.0,1.0);
}
