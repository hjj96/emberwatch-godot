shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D footprints : hint_default_black, filter_linear, repeat_disable;
uniform float footprint_span=104.;
uniform sampler2D coverage : filter_linear, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float air_clock = 0.0;
uniform float span = 208.0;
uniform float hearth_radius;
uniform vec4 low_grass : source_color = vec4(.185,.343,.285,1.0);
uniform vec4 meadow_grass : source_color = vec4(.287,.452,.287,1.0);
#include "res://scenes/hearth_paving.gdshaderinc"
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
	float clearing = 1.0-smoothstep(14.2,18.3,max(abs(p.x),abs(p.y)));
	float dry = 1.0-smoothstep(.035,.48,zone.b);
	vec3 sward = mix(low_grass.rgb,meadow_grass.rgb,habitat);
	vec3 field = mix(COLOR.rgb,sward,habitat*path*dry*.92);

	// Material masks in world metres. Use different directions and scales
	// for packed clay, fine gravel, and larger patches of wear.
	mat2 rotate_uv = mat2(vec2(.8,.6),vec2(-.6,.8));
	vec3 brushwork = texture(brush,p/13.7).rgb - .5;
	vec2 along = mat2(vec2(.96,-.28),vec2(.28,.96))*p;
	vec3 soil = texture(soil_detail,(along+brushwork.rb*.1)/8.0).rgb;
	vec3 grit = texture(soil_detail,rotate_uv*p/1.26+vec2(.45,.23)).rgb;
	float close = 1.0-smoothstep(14.,42.,length(VERTEX));

	// The old yard has no habitat in coverage.r. Carry the meadow across it
	// with small painted leaf strokes, leaving the trails and water clear.
	vec3 lawn = meadow_grass.rgb * (1.0 + brushwork.r*.16 + brushwork.g*.46
			+ (grit.r-.5)*.11 + (soil.r-.5)*.13);
	// Reuse the painted mask for broad warm and cool patches under the tufts.
	lawn *= vec3(1.0) + vec3(.24,.065,-.20) * brushwork.b;
	field = mix(field,lawn,clearing*dry);

	// Coverage green encodes metres to the closest authored trail divided by 9.
	float hearth = length(p);
	float edge = min(9.*zone.g-1.75,hearth-hearth_radius);
	edge += brushwork.r*.95 + (soil.b-.5)*.72 + (grit.b-.5)*.28;
	float feather = clamp(fwidth(edge),.13,.46);
	float road = 1.0-smoothstep(-.19-feather,.14+feather,edge);
	float shoulder = 1.0-smoothstep(-.12,.85,edge);
	float blend = dry*(1.0-smoothstep(.15,2.1,edge));

	// A strip of short grass, a ragged dusty lip and a lighter worn centre.
	// Use unstamped clay pigment underneath the stones, without the old flat outlines.
	float marks = (soil.b-.5)*.29 + (grit.r-.5)*.13 + brushwork.g*.31;
	vec3 verge = mix(low_grass.rgb,meadow_grass.rgb,.44+brushwork.r);
	verge *= 1.0 + marks*.48;
	vec3 margin = mix(verge,vec3(.405,.325,.167)*(1.+marks),shoulder);
	float traffic = smoothstep(-.25,1.62,-edge+brushwork.b*.47);
	vec3 clay = mix(vec3(.36,.245,.173),vec3(.493,.367,.247),traffic);
	clay *= 1.0 + marks*1.25 + brushwork.r*.31;
	// Leave fine gravel on the clay. Nearby larger stones have their own geometry.
	float chips = max(soil.g*(1.0-close),grit.g*.47);
	float stone = smoothstep(.08,.50,chips)*mix(1.0,.74,close);
	float face = chips > grit.g*.47 ? soil.r : grit.r;
	vec3 rock = mix(vec3(.423,.364,.292),vec3(.66,.568,.424),smoothstep(.24,.74,face));
	vec3 ground = mix(clay,rock,stone);

	// Ash and burnt umber belong only to the existing ring of hearth stones.
	float ash = 1.0-smoothstep(1.05,2.52,hearth+(grit.b-.5)*.6+brushwork.r*.42);
	ground = mix(ground,vec3(.205,.154,.132)*(1.+marks+chips*.56),ash*.91);
	// Polished patches of compressed clay reflect low light. The pools
	// are irregular masks on the surface, never floating overlays.
	float wet = smoothstep(.49,.78,soil.r*.58+brushwork.b*.65+.26+grit.r*.038);
	wet *= road*blend*close*smoothstep(2.,3.2,hearth);
	float polish = wet*.84;
	float relief = grit.g*.0033+(soil.r-.5)*.014;
	vec3 glow=vec3(0.);
	vec3 earth = mix(field,mix(margin,ground,road),blend);
	float pixel=clamp(length(fwidth(p))*.48,.009,.064);
	if (hearth>1.36 && hearth<11.) {
		hearth_paving(p,hearth,soil,grit,brushwork,pixel,earth,relief,polish,glow);
	}
	// Broad contact penumbra and a short, darker core under the sill.
	float contact=texture(footprints,p/footprint_span+.5).r;
	float occlusion=contact*contact*(.33+.32*smoothstep(.61,.98,contact));
	ALBEDO=earth*(1.-wet*.11)*(1.-occlusion);
	// Broad, wind-driven pools of light. Keep the centre of the hearth clear.
	vec2 drift = vec2(.36,.154)*air_clock;
	float cloud = texture(brush, (p-drift)/53.0).r;
	float shade = smoothstep(.44,.73,cloud+.17*brushwork.b)*smoothstep(1.9,6.8,hearth);
	ALBEDO *= mix(vec3(1.02,1.01,1.),vec3(.74,.82,.92),shade);

	NORMAL = earth_normal(VERTEX,NORMAL,relief,blend*road*close);
	ROUGHNESS=1.-.59*polish;
	SPECULAR=.16+.48*polish;
	// Cold iridescence on rain-dark stone inside the reflected night sky.
	float ribbon=.5+.5*sin(p.x*1.73-p.y*.57+air_clock*.52);
	vec3 northern=mix(vec3(.048,.068,.20),vec3(.054,.217,.227),ribbon);
	EMISSION=(glow+northern*night_amount*polish*(.28+.57*wet))*(1.-occlusion);
}
