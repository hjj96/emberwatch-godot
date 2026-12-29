shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scenes/bestiary/style/gaze.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap, hint_default_white;

// Keep the atlas and added colours in one opaque surface. UV2 contains
// (0,0) on the original paint, (1,metal) on the costume, and (4+x,y)
// on the eyes. Alpha stores eye depth, never material transparency.
void fragment() {
	vec3 atlas = texture(paint, UV).rgb;
	vec3 stock = texture(orm, UV).rgb;
	if (UV2.x > 2.0) {
		vec3 dye;
		vec3 light;
		frontier_eye(UV2 - vec2(4.,0.), COLOR.a * 2.0 - 1.0, COLOR.rgb, UV, dye, light);
		ALBEDO = dye;
		EMISSION = light;
		ROUGHNESS = .53;
		SPECULAR = .17;
		METALLIC = 0.;
	} else {
		bool dyed = UV2.x > .5;
		vec3 base = dyed ? COLOR.rgb : atlas * COLOR.rgb;
		if (UV2.x < -.5) {
			float edge = clamp(fwidth(UV2.y) * .5,.01,.17);
			base *= mix(.48,1.08,smoothstep(.19-edge,.19+edge, UV2.y));
		}
		if (dyed && !OUTPUT_IS_SRGB) { base = pow(base, vec3(2.2)); }
		vec3 n = normalize(NORMAL);
		float up = (INV_VIEW_MATRIX * vec4(n,0.)).y;
		float sky = smoothstep(-.56, .78, up);
		float rim = 1.0 - clamp(dot(n,VIEW), 0., 1.);
		float metal = dyed ? UV2.y : stock.b;
		float luminance = dot(base,vec3(.28,.61,.11));
		base = mix(base,vec3(luminance),.127);
		base *= mix(vec3(.72,.708,.77),vec3(1.025,1.,.954),sky);
		ALBEDO = base;
		METALLIC = metal * .36;
		ROUGHNESS = mix(.87, .49, metal);
		SPECULAR = mix(.14, .38, metal);
		EMISSION = base * (.078 + rim * rim * (.12 + sky * .10));
	}
}
