shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool cinematic;
uniform bool fringe;
uniform float focus;
uniform float night;
uniform float flash;
uniform float hit;
uniform vec2 hearth;
uniform float pulse;
uniform vec3 wave_origin;
uniform float front;
uniform float power;
uniform vec3 gravity;
uniform mat4 clip_to_world;

vec3 glow(vec3 sample_color) {
	float peak = max(sample_color.r, max(sample_color.g,sample_color.b));
	float luma=dot(sample_color,vec3(.23,.66,.11));
	return sample_color*smoothstep(.55,.94,peak)*smoothstep(.19,.62,luma);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv-.5;
	float edge = smoothstep(.042,.49,dot(d,d));
	// Only the pressure front distorts the image. Keep the centre and the
	// topmost canvas (HUD, drafting, recipes) completely stable.
	vec2 refraction=vec2(0.);
	if (cinematic && gravity.z>.001) {
		// Inward lensing outside the event horizon. Confine the deflection
		// to this cast, so enemies remain readable beyond the orbital band.
		vec2 delta=uv-gravity.xy;
		float dist=length(delta*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.))/gravity.z;
		float bend=smoothstep(.87,1.34,dist)*(1.-smoothstep(1.37,2.77,dist));
		uv-=delta*(.139*bend);
	}
	if (power>.001) {
		vec4 ray=clip_to_world[2];
		vec4 sample_at=clip_to_world*vec4(uv*vec2(2.,-2.)+vec2(-1.,1.),0.,1.);
		vec4 ground=sample_at*(ray.y-wave_origin.y*ray.w)-ray*(sample_at.y-wave_origin.y*sample_at.w);
		float dist=length(ground.xz-wave_origin.xz*ground.w)/max(.00001,abs(ground.w));
		float offset=dist-front-.23;
		float crest=1.-smoothstep(.0,1.08,abs(offset));
		float trough=1.-smoothstep(.0,.86,abs(offset+1.12));
		vec2 outwards=(uv-hearth)/SCREEN_PIXEL_SIZE;
		outwards/=max(length(outwards),.1);
		refraction=outwards*(crest-.46*trough)*power*.0082*vec2(SCREEN_PIXEL_SIZE.x/SCREEN_PIXEL_SIZE.y,1.);
		uv-=refraction;
	}
	vec3 color = textureLod(scene,uv,0.).rgb;
	if (cinematic) {
		// Preserve the centre, placement previews and the entire co-op view.
		float rim = fringe ? smoothstep(.388,.52,abs(d.y)) : 0.;
		vec3 soft = textureLod(scene,uv,2.).rgb;
		vec3 wide = textureLod(scene,uv,4.).rgb;
		color = mix(color,soft,.55*rim);
		if (dot(refraction,refraction)>.00000016) {
			vec3 streak=textureLod(scene,uv+refraction*.62,.78).rgb;
			color=mix(color,streak,vec3(.54,.34,.11));
		}
		vec3 halo=textureLod(scene,uv,5.25).rgb;
		vec3 bloom=glow(soft)*.16+glow(wide)*.36+glow(halo)*.33;
		color+=bloom*(1.-color*.62);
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
	color=color*(1.075-.04*night)+vec3(-.022,-.018,.001);
	// A soft shoulder preserves the amber of a hot edge under bloom.
	vec3 highs=max(color-.76,vec3(0.));
	color-=highs*highs/(highs+.36);
	color = max(color,vec3(.02,.027,.05));
	color *= 1.-edge*(.23+night*.1);
	color += (vec3(.119,.067,.017)*pulse+vec3(.058,.034,.013)*flash)*(1.-edge);
	color = mix(color,vec3(.66,.036,.012),hit*(.043+.57*edge));
	COLOR = vec4(color,1.);
}
