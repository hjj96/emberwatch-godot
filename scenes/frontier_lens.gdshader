shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool cinematic;
uniform bool fringe;
uniform float focus;
uniform float night;
uniform float dusk;
uniform float flash;
uniform float hit;
uniform vec2 hearth;
uniform float pulse;

vec3 glow(vec3 sample_color) {
	float peak = max(sample_color.r, max(sample_color.g,sample_color.b));
	return sample_color*smoothstep(.66,.97,peak);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv-.5;
	float edge = smoothstep(.042,.49,dot(d,d));
	vec3 color = textureLod(scene,uv,0.).rgb;
	if (cinematic) {
		// Preserve the centre, placement previews and the entire co-op view.
		float rim = fringe ? smoothstep(.388,.52,abs(d.y)) : 0.;
		vec3 soft = textureLod(scene,uv,2.).rgb;
		vec3 wide = textureLod(scene,uv,4.).rgb;
		color = mix(color,soft,.55*rim);
		if (pulse>.001) {
			vec2 radial = (uv-hearth)*.018*pulse;
			vec3 streak = textureLod(scene,uv-radial,1.).rgb + textureLod(scene,uv-radial*.5,1.).rgb;
			color = mix(color,.5*streak,.5*pulse);
		}
		vec3 bloom = glow(soft)*.14 + glow(wide)*.36;
		color += bloom*(1.-color*.43);
		// Shallow shafts catching the western edge of the clearing at sunset.
		float shaft = uv.x + uv.y*.63;
		float beam = .5+.26*sin(shaft*27.)+.16*sin(shaft*43.+.74)+.08*sin(shaft*72.);
		float sun = (1.-smoothstep(.0,1.07,shaft))*(.061+dusk*.092)*(1.-night);
		color += vec3(1.,.79,.44)*sun*(.57+beam);
		if (focus>0.) {
			// A single filtered mip can show block boundaries on bright particles.
			vec2 k = SCREEN_PIXEL_SIZE*5.;
			vec3 blur = textureLod(scene,uv+vec2(k.x,k.y),3.1).rgb
				+textureLod(scene,uv+vec2(k.x,-k.y),3.1).rgb
				+textureLod(scene,uv+vec2(-k.x,k.y),3.1).rgb
				+textureLod(scene,uv-k,3.1).rgb;
			color = mix(color,blur*.25,focus);
		}
	}
	float luma = dot(color,vec3(.2126,.7152,.0722));
	vec3 grade = mix(vec3(.83,.96,1.15),vec3(1.09,1.038,.985),smoothstep(.0,.82,luma));
	color = mix(vec3(luma),color,1.085)*grade;
	color = color*(1.095-.04*night) + vec3(-.028,-.024,-.009);
	color = max(color,vec3(.02,.027,.05));
	color *= 1.-edge*(.23+night*.1);
	color += (vec3(.18,.092,.032)*pulse+vec3(.058,.034,.013)*flash)*(1.-edge);
	color = mix(color,vec3(.66,.036,.012),hit*(.043+.57*edge));
	COLOR = vec4(color,1.);
}
