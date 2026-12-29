shader_type spatial;
render_mode cull_disabled;

// Sample the *posed* surface, so the fire front crosses adjoining pieces
// continuously. The living mesh and its combat overlays never use this pass.
uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool painted = false;
uniform bool carved = false;
uniform bool batched = false;
uniform float age : hint_range(0.0,1.0) = 0.0;
varying flat float elapsed;
varying vec3 cell;

void vertex() {
	elapsed = batched ? INSTANCE_CUSTOM.x : age;
	cell = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

// A low-frequency curling front and smaller angular scales of ash.
// No screen-space dither, alpha sorting, animation noise or depth prepass.
void fragment() {
	vec3 p = cell * 5.0;
	vec3 bend = sin(p + sin(p.zxy * 1.38));
	vec3 facet = fract(floor(p * 3.5) * vec3(.1031,.11369,.13787));
	facet += dot(facet,facet.yzx+19.19);
	float grain = fract((facet.x + facet.y) * facet.z);
	float front = .47 + dot(bend,vec3(.15,.13,.11)) + .17 * (grain - .5);
	float edge = front - (elapsed * 1.23 - .15);
	if (edge < 0.) { discard; }

	vec3 albedo = texture(paint,UV).rgb * tint.rgb;
	if (painted) { albedo *= COLOR.rgb; }
	if (carved) {
		albedo = UV2.x > .5 ? COLOR.rgb : albedo * COLOR.rgb;
		if (UV2.x > 2.) { albedo = vec3(.16,.095,.102); }
	}
	float heat = 1.0 - smoothstep(.005, .084 + grain * .025, edge);
	float burn = smoothstep(.04,.43,elapsed) * .65 + .35 * (1.-smoothstep(.09,.24,edge));
	vec3 embers = mix(vec3(.83,.105,.018),vec3(1.0,.85,.33),heat*heat);
	if (!OUTPUT_IS_SRGB) { embers = pow(embers,vec3(2.2)); }
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = mix(albedo,albedo * vec3(.21,.15,.18),burn);
	ROUGHNESS = .9;
	EMISSION = embers * (heat*1.32 + max(0.,.1-edge)*grain);
}
