shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Both the flying scout and the spider are read mostly from above.
uniform bool spider;
uniform bool painted = true;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float sky = smoothstep(-.5,.85,(INV_VIEW_MATRIX * vec4(n,0.)).y);
	float rim = 1. - clamp(dot(n,VIEW),0.,1.);
	vec3 ink = COLOR.rgb;
	if (spider) {
		ink = mix(ink,vec3(.22,.15,.235),.58);
		// Two wedges make an hourglass on the domed back, clear of the face.
		vec2 q = vec2(abs(local.x),abs(local.z-.245));
		float edge = max(q.x-.049-.59*q.y,q.y-.289);
		float aa = max(fwidth(edge),.006);
		float mark = (1.-smoothstep(-aa,aa,edge))*smoothstep(.285,.545,local.y);
		ink = mix(ink,vec3(.898,.30,.15),mark);
	} else {
		ink = ink * vec3(1.13,.97,1.31) + vec3(.067,.041,.09);
	}
	NORMAL = n;
	ALBEDO = ink * (.805+.225*sky);
	EMISSION = ink * (.08+rim*rim*.31);
	ROUGHNESS = .87;
	SPECULAR = .17;
}
