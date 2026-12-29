shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scenes/bestiary/style/gaze.gdshaderinc"
#include "res://scenes/bestiary/style/gouache.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap, hint_default_white;
varying vec3 local;
varying flat int finish;
varying flat int motif;
varying flat vec4 intent;

// Extra tracks belong to the two-headed troll, hydra, gorgon, skull
// staff and the secondary eye pairs of the spider. All on one surface.
instance uniform vec4 look_1 : instance_index(1) = vec4(0.);
instance uniform vec4 look_2 : instance_index(2) = vec4(0.);
instance uniform vec4 look_3 : instance_index(3) = vec4(0.);
instance uniform vec4 look_4 : instance_index(4) = vec4(0.);
instance uniform vec4 look_5 : instance_index(5) = vec4(0.);

vec4 track(int number) {
	if (number==101) { return look_1; }
	if (number==102) { return look_2; }
	if (number==103) { return look_3; }
	if (number==104) { return look_4; }
	return look_5;
}

// In a single skinned draw, UV2.x selects original dye, costume, sole
// or moving eyelids. CUSTOM0 stores the paint frame before skinning.
void vertex() {
	local = CUSTOM0.xyz*2.-1.;
	motif = int(round(CUSTOM0.a*255.));
	intent = expression;
	if (motif>100) {
		intent = track(motif);
		motif = 0;
	}
	finish = UV2.x<-.5 ? LEATHER : int(round(UV2.y));
	// Fractional offsets on body and costume encode the signed eye height.
	float brow = UV2.x-round(UV2.x);
	if (UV2.x<1.5 && abs(brow)>.001) {
		VERTEX.y += abs(brow)*brow_lift(intent,sign(brow),local.x);
	}
}

void fragment() {
	vec3 atlas = texture(paint,UV).rgb;
	vec3 stock = texture(orm,UV).rgb;
	if (UV2.x>2.) {
		ALBEDO = frontier_eye(UV2-vec2(4.,-.028),COLOR.a*2.-1.,COLOR.rgb,UV,intent);
		EMISSION = vec3(0.);
	} else {
		bool dyed = UV2.x>.5;
		vec3 base = dyed ? COLOR.rgb : atlas*COLOR.rgb;
		if (UV2.x<-.5) {
			float aa = clamp(fwidth(UV2.y)*.5,.01,.17);
			base *= mix(.459,1.13,smoothstep(.19-aa,.19+aa,UV2.y));
			base += vec3(.184,.106,.059)*stroke(UV2.y-.241,.021,aa);
		}
		if (dyed && !OUTPUT_IS_SRGB) { base = pow(base,vec3(2.2)); }
		vec3 n = (INV_VIEW_MATRIX * vec4(normalize(NORMAL),0.)).xyz;
		vec3 direction = (INV_VIEW_MATRIX * vec4(VIEW,0.)).xyz;
		vec3 glow;
		int kind = finish==SKIN && !dyed && stock.b>.61 ? IRON : finish;
		float gilding = inlay(base,local,motif);
		gouache(base,glow,local,n,direction,kind,COLOR.a);
		// Flame and magical cores gather light on the same wind-up
		// as the eyes. Reserved for the body, even when the face moves.
		if (kind==WISP || kind==FLAME || kind==GLASS || kind==COAL) {
			float gather = smoothstep(.49,.92,intent.w);
			glow += gather*(glow*.42+accent.rgb*gilding*.25);
		}
		ALBEDO = base;
		EMISSION = glow + accent.rgb*gilding*(kind==COAL || kind==WISP ? .646 : .117);
	}
	ROUGHNESS = 1.;
	SPECULAR = 0.;
}
