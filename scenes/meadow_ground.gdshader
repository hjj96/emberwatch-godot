shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float span = 208.0;
uniform vec4 low_grass : source_color = vec4(.330,.457,.272,1.0);
uniform vec4 meadow_grass : source_color = vec4(.398,.512,.293,1.0);
varying vec3 world_p;

void vertex() { world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }

// View-space surface gradient. Only lighting changes: the ground remains flush
// with existing road markers, the fire apron and building previews.
vec3 earth_normal(vec3 v, vec3 n, float height, float weight) {
	vec3 dx = dFdx(v);
	vec3 dy = dFdy(v);
	vec3 a = cross(dy,n);
	vec3 b = cross(n,dx);
	float det = dot(dx,a);
	vec3 grad = (dFdx(height)*a + dFdy(height)*b)*sign(det);
	return normalize(n - weight*grad/max(abs(det),1e-8));
}

void fragment() {
	vec2 p = world_p.xz;
	vec3 zone = texture(coverage,p/span+.5).rgb;
	float habitat = smoothstep(.075,.66,zone.r);
	float path = smoothstep(.22,.46,zone.g);
	float yard = smoothstep(14.20,17.4,max(abs(p.x),abs(p.y)));
	float dry = 1.0-smoothstep(.035,.48,zone.b);
	vec3 sward = mix(low_grass.rgb,meadow_grass.rgb,habitat);
	vec3 field = mix(COLOR.rgb,sward,habitat*path*yard*dry*.92);

	// Material masks in world metres. Use different directions and scales
	// for packed clay, fine gravel, and larger patches of wear.
	mat2 rotate_uv = mat2(vec2(.8,.6),vec2(-.6,.8));
	vec3 brushwork = texture(brush,p/13.7).rgb - .5;
	vec2 along = mat2(vec2(.96,-.28),vec2(.28,.96))*p;
	vec3 soil = texture(soil_detail,(along+brushwork.rb*.1)/8.0).rgb;
	vec3 grit = texture(soil_detail,rotate_uv*p/3.15+vec2(.45,.23)).rgb;
	float close = 1.0-smoothstep(14.,42.,length(VERTEX));

	// Coverage green encodes metres to the closest authored trail divided by 9.
	float hearth = length(p);
	float edge = min(9.*zone.g-1.75,hearth-4.15);
	edge += brushwork.r*1.1 + (soil.b-.5)*.88 + (grit.b-.5)*.48;
	float feather = clamp(fwidth(edge),.13,.46);
	float road = 1.0-smoothstep(-.19-feather,.14+feather,edge);
	float shoulder = 1.0-smoothstep(-.12,.85,edge);
	float blend = dry*(1.0-smoothstep(.15,2.1,edge));

	// A strip of short grass, a ragged dusty lip and a lighter worn centre.
	float marks = (soil.r-.5)*.76 + (grit.r-.5)*.27 + brushwork.g*.46;
	vec3 verge = mix(low_grass.rgb,meadow_grass.rgb,.44+brushwork.r);
	verge *= 1.0 + marks*.48;
	vec3 margin = mix(verge,vec3(.405,.325,.167)*(1.+marks),shoulder);
	float traffic = smoothstep(-.25,1.62,-edge+brushwork.b*.47);
	vec3 clay = mix(vec3(.421,.295,.176),vec3(.573,.438,.282),traffic);
	clay *= 1.0 + marks + brushwork.r*.16;
	float chips = max(soil.g,grit.g*.72);
	float stone = smoothstep(.13,.41,chips);
	vec3 rock = mix(vec3(.41,.332,.259),vec3(.73,.617,.453),soil.b);
	rock *= 1.0 + marks*.85;
	vec3 ground = mix(clay,rock,stone);

	// Ash and burnt umber belong only to the existing ring of hearth stones.
	float ash = 1.0-smoothstep(1.05,2.52,hearth+(grit.b-.5)*.6+brushwork.r*.42);
	ground = mix(ground,vec3(.205,.154,.132)*(1.+marks+chips*.56),ash*.91);
	ALBEDO = mix(field,mix(margin,ground,road),blend);
	float relief = soil.g*.019 + grit.g*.006 + soil.r*.01 + grit.r*.004;
	NORMAL = earth_normal(VERTEX,NORMAL,relief,blend*road*close);
	ROUGHNESS = 1.0;
}
