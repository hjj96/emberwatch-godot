shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float charge;
uniform float clock;
uniform float burst=-1.;
uniform vec3 wool : source_color;
uniform vec3 thread : source_color = vec3(.99,.74,.36);

float stroke(float d, float half_width, float aa) {
	return 1.0 - smoothstep(half_width-aa,half_width+aa,abs(d));
}

void fragment() {
	// Facet normals follow the moving pleats on either side of the cloth.
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL = dot(n,VIEW) < 0.0 ? -n : n;
	vec2 p = vec2(abs(UV.x-.5),UV.y);
	float aa = max(.001,.51*max(fwidth(p.x),fwidth(p.y)));
	float edge = min(.5-p.x,1.0-p.y);
	float trim = stroke(edge-.055,.014,aa) + .75*stroke(edge-.089,.005,aa);
	// A spearhead above two branches and a diamond ember.
	float rune = stroke(p.x+abs(p.y-.52)*.88-.166,.023,aa);
	rune = max(rune,stroke(p.x,.021,aa)*(1.0-smoothstep(.72,.74,p.y))*smoothstep(.50,.52,p.y));
	rune = max(rune,stroke(p.y-.74+p.x*.72,.024,aa)*(1.0-smoothstep(.24,.26,p.x)));
	rune = max(rune,1.0-smoothstep(.055-aa,.055+aa,p.x+abs(p.y-.45)*.87));
	vec3 dyed = wool * mix(.67,1.0,smoothstep(.04,.52,p.y)) * mix(.6,1.0,smoothstep(.02,.04,edge));
	// Gold embroidery fills from the hem as the hearth charges. Its brief
	// flare on release also reads when the camp is behind the camera.
	float needle = clamp(trim+rune,0.,1.);
	float weave = .5+.5*sin(p.x*247.+p.y*61.)*sin(p.y*276.)*(1.-smoothstep(.002,.006,aa));
	float lit = smoothstep(.96,1.03,charge+p.y*.92);
	float peak = smoothstep(.99,1.,charge)*(.55+.45*sin(clock*5.));
	float strike = burst<0. ? 0. : 1.-smoothstep(.06,.68,burst);
	float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
	ALBEDO = mix(dyed*(.94+.1*weave),thread,needle);
	vec3 gold = vec3(1.,.51,.10);
	EMISSION = needle * (thread*.12 + gold*(.42*lit+peak*.59+strike*1.42));
	// Both mantle colours remain identifiable at tactical zoom, even
	// when an army is standing in the hearth's shadow.
	float fill = PROJECTION_MATRIX[3].w>.5 ? .29 : .105;
	EMISSION += wool*(fill+rim*.31+strike*.45)*smoothstep(.01,.15,p.y);
	ROUGHNESS = 1.0;
}
