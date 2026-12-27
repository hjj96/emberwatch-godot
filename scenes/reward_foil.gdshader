shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 metal : source_color;
uniform float lift;
uniform float age;
uniform vec2 lean;
uniform float chosen;

// Gold catches on the actual silhouette of the reward as the card turns.
// This pass is restricted to the illustration, independent of labels and keys.
void fragment() {
	vec4 art=texture(TEXTURE,UV);
	vec2 d=UV-.5;
	float tilt=.22+lean.y*.43;
	float sweep=mix(-.83,.88,smoothstep(.0,.68,age))-.21*lean.x;
	float x=d.x+tilt*d.y;
	float shine=1.-smoothstep(.0,.133,abs(x-sweep));
	float bright=1.-smoothstep(.0,.025,abs(x-sweep+.091));
	float gleam=1.-smoothstep(.0,.19,abs(x-.24*lean.x-.14*sin(2.42*age)));
	float intensity=dot(art.rgb,vec3(.29,.57,.14));
	vec2 offset=max(TEXTURE_PIXEL_SIZE*1.5,vec2(.007));
	float bevel=1.-texture(TEXTURE,UV+offset*vec2(1.,-.93)).a;
	vec3 gold=mix(metal.rgb,vec3(1.,.79,.32),.58);
	vec3 edge=mix(gold,vec3(1.,.94,.76),intensity);
	vec3 reflected=edge*(.55*shine+.24*bright+.17*gleam)*(.34+.76*intensity);
	reflected+=gold*bevel*(.59+.37*gleam);
	COLOR=vec4(reflected+chosen*edge*.66,art.a*lift);
}
