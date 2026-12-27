// The paving is flush with the road and affects its relief, not the y used
// by aiming, placement and combat. Units throughout are metres.
uniform float ward_charge;
uniform float hearth_flame;
uniform float hearth_wave = -1.;
uniform float night_amount;

float stone_edge(float d, float aa) {
	return 1.-smoothstep(.0,aa,d);
}

void hearth_paving(vec2 p,float r,vec3 soil,vec3 grit,vec3 stroke,float aa,
		inout vec3 base, inout float height, inout float polish, inout vec3 glow) {
	float angle=atan(p.x,p.y);
	float turn=angle/TAU;
	float chip=(soil.b-.50)*.135+(grit.r-.5)*.117+stroke.r*.082;
	float split=sin(17.*angle+.7)*.021+chip;
	float stone=0.;
	float inlay=0.;
	float raised=0.;
	float wear=clamp(soil.r+stroke.b*.44+.21*(grit.b-.5),0.,1.);

	// Broken approach stones along the axes, gradually sinking into earth.
	vec2 axes=abs(p);
	vec2 road=vec2(min(axes.x,axes.y),max(axes.x,axes.y));
	if (road.x<1.78 && road.y>3.32) {
		vec2 stones=vec2(p.x,p.y);
		if(axes.x>axes.y) stones=stones.yx;
		stones+=vec2(chip,stroke.g*.17);
		stones.y*=1.51;
		stones.x+=.43*mod(floor(stones.y),2.);
		vec2 tile=floor(stones);
		float grain=fract(52.982*fract(dot(tile,vec2(.0671,.00584))));
		vec2 cut=abs(fract(stones)-.5)*vec2(1.,.72);
		float d=max(max(cut.x-.44,cut.y-.31),cut.x+cut.y-(.51+.105*grain));
		d+=.73*chip+.038*stroke.g;
		float fill=.83*smoothstep(.08,.84,grain+.68*(soil.r-.5));
		fill*=smoothstep(3.43,4.23,road.y)*(1.-smoothstep(5.2,10.8,road.y));
		fill*=1.-smoothstep(.37,1.56,road.x+.29*stroke.b);
		stone=fill*stone_edge(d,aa);
		raised=stone*smoothstep(-.018,.081,-d);
	}
	// A segmented slate apron with a recessed two-strand bronze braid.
	if (r<3.86) {
		float offset=r+split;
		float column=turn*24.;
		float index=mod(floor(column+.5),24.);
		float rand=fract(sin(index*48.1)*183.441);
		float seam=abs(fract(column+.5)-.5)*.805;
		float bevel=max(seam-.374,abs(offset-2.445)-.517);
		bevel=max(bevel,seam+abs(offset-2.445)-.792);
		bevel+=chip*.45;
		float central=stone_edge(bevel,aa);
		float upper=smoothstep(.0,.052,-bevel);
		stone=max(stone,central*.92);
		raised=max(raised,upper*(.70+.30*rand));

		float bands=abs(r-2.48);
		float wave=sin(angle*16.);
		float strand=abs(bands-.186*abs(wave))*.72;
		float border=abs(bands-.321);
		float knot=stone_edge(min(strand-.023,border-.017),aa);
		float groove=stone_edge(min(strand-.053,border-.047),aa);
		inlay=knot*upper*smoothstep(.04,.40,wear);
		raised*=1.-.77*groove;
		// Eight spear points set between irregular outer blocks.
		float x=abs(fract(turn*8.+.5)-.5)*TAU*.125*r;
		float tip=abs(r-3.13)*.60+x;
		float diamond=stone_edge(tip-.28+chip*.69,aa);
		float wedge=max(abs(offset-3.232)-(.18+.121*rand),seam-.321);
		wedge=max(wedge,.335-x);
		float stone_fragment=stone_edge(wedge,aa)*(.36+.51*rand);
		stone=max(stone,max(diamond,stone_fragment));
		raised=max(raised,max((1.-smoothstep(.15,.282,tip+chip*.69)),stone_fragment*.67));
		inlay=max(inlay,stone_edge(abs(tip-.135)-.027,aa)*diamond);
		base*=1.-.37*(1.-smoothstep(.0,.14,bevel))*(1.-central);
	}
	base=mix(base,vec3(.125,.112,.119),stone*.91);
	vec3 slate=mix(vec3(.286,.288,.311),vec3(.452,.418,.378),wear);
	slate*=.85+.24*raised+stroke.r*.28+grit.r*.087;
	base=mix(base,slate,raised);
	base=mix(base,vec3(.48,.28,.105),inlay);
	height+=raised*.023+inlay*.009;
	polish=max(polish,.53*raised+.31*inlay);
	float filled=ward_charge*8.-mod(floor(turn*8.+.5),8.);
	float heat=.035+.49*smoothstep(0.,1.,filled);
	float flicker=.86+.14*sin(air_clock*3.-turn*TAU*2.);
	if (hearth_wave>=.0) heat+=1.02*(1.-smoothstep(2.,11.,hearth_wave));
	glow=vec3(1.,.39,.071)*heat*flicker*inlay*hearth_flame;
}
