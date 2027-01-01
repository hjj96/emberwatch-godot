extends "res://scenes/forge_fx_shots.gd"
## These cues share the siege clock with the strike and aftershock. In a crowd
## retain the full attack footprint and drop only secondary spray and sparks.
const SUNSET := Color("ff4817")
const SEA := Color("29e6bb")
const ARC_BLUE := Color("3886ff")

func warning(from: Vector2,to: Vector2,tone: Color,age: float,id: int,s: Dictionary={}) -> void:
	if not visible_fx or from.is_equal_approx(to) or age <= 0.0: return
	var a := _at(from,.11)
	var b := _at(to,.11)
	var salvo_scale: float = s.get("salvo_scale",1.0)
	var extra := (1.02 if id==65 else .74)*salvo_scale
	var fault := PackedVector3Array()
	if id == 63:
		# Sample the path once. The second part of the fissure can cross
		# most of Frontier, long enough for an interpolated floor to clip.
		var n := clampi(ceili(from.distance_to(to)/1.21),12,30)
		var side := -from.direction_to(to).orthogonal()
		# Keep the fissure jagged in the foreground on map-spanning casts.
		var first_step := minf(1.26,from.distance_to(to)/n)
		var detail := mini(12,n-1)
		var split := first_step*detail/from.distance_to(to)
		for i in range(1,n+1):
			var offset := side*(sin(i*3.47)*.46+cos(i*1.72)*.23) if i < n else Vector2.ZERO
			var u := split*i/detail if i<=detail else lerpf(split,1.0,float(i-detail)/(n-detail))
			fault.append(_at(from.lerp(to,u)+offset,.11))
	_cue(Layer.FLIGHT,_legend,age+extra,{"a":a,"b":b,"delay":age,"id":id,"tone":tone,"salvo_scale":salvo_scale,
		"muzzle":s.get("muzzle",a+UP*1.72),"wave_end":_at(s.get("aim",to),.68),"fault":fault,
		"radius":float(s.get("radius",2.0))})

func _legend(c: Dictionary,_t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var warm := clampf(sec/float(c.delay),0,1)
	var age := (sec-float(c.delay))/float(c.salvo_scale)
	var dir := a.direction_to(b)
	var side := dir.cross(UP).normalized()
	var muzzle: Vector3 = c.muzzle
	if age < 0:
		var color := VENOM if c.id == 64 else GOLD if c.id == 65 else ICE
		_halo(muzzle,3.7*warm,color,.81)
		# Dashes travel down the outer edges of the primary hit.
		var dst := Vector3(c.wave_end)-UP*.57 if c.id == 63 else b
		for i in 4:
			var u := fmod(.25*i+.62*warm,1.0)
			var p := a.lerp(dst,u)
			for s: int in [-1,1]:
				var edge: Vector3 = p+side*c.radius*s
				_streak(edge,edge+dir*1.72,.38,color,sin(u*PI)*.91)
	match c.id:
		63:
			for i in 3:
				var u := clampf((warm-i*.18)/(1.0-i*.085),0,1)
				if u < .001 or age > .12: continue
				var alpha := (.88-u*.42)*(1.0-smoothstep(0,.12,age))
				var p := muzzle.lerp(c.wave_end,u)
				var r := .54+u*float(c.radius)*.76
				_ring(p,r,Color(ICE,alpha),dir,3.8)
				_wave(p,r,ICE,alpha,dir if dir.dot(view.z) >= 0 else -dir)
				if not crowded:
					if i==0: _runes(p,r*.91,GOLD,alpha,-u*2.,dir)
					for j in 6:
						var spoke := side.rotated(dir,j*TAU/6+u*2)
						var edge := p+spoke*r
						_streak(edge,edge-dir*1.56,.54,ICE,alpha)
						_rod(edge-spoke*.14,edge+dir*.45,.16*alpha,GOLD,Shape.CONE)
				if i == 0:
					_ribbon(muzzle,p,r*2.7,ARC_BLUE,alpha*.6)
					_arc(muzzle,p,.15*alpha,ICE,sec)
			_fault(a,c.fault,side,warm,age)
		64:
			_kraken(a.lerp(b,.13),b,dir,side,warm,age,c.radius)
		65:
			var k := smoothstep(.08,.91,warm)*(1.0-smoothstep(.57,1.02,age))
			# Quicker casts dim the whole screen less. Keep the local beam bright.
			night = maxf(night,k*float(c.salvo_scale))
			_eclipsed_sun(muzzle+UP*2.17+dir*1.92,muzzle,warm,sec/float(c.salvo_scale),k)
			if age >= 0:
				_solar_ray(muzzle,b+UP*.53,dir,side,age)

func _fault(a: Vector3,path: PackedVector3Array,side: Vector3,warm: float,age: float) -> void:
	var segments := path.size()
	var detailed: bool = not crowded and clips[Layer.FLIGHT].size() <= 4
	var prev := a
	var fade := 1.0-smoothstep(.54,.74,age)
	# The whole fault flares at the aftershock, including the distant end.
	var flare := smoothstep(.28,.48,age)*fade
	for i in range(1,segments+1):
		var u := float(i)/segments
		if u > warm: break
		var point := path[i-1]
		var lip := side*(.86 if i%2 else -.86)
		var width := .58+.19*sin(i*1.77)
		var heat := EMBER.lerp(GOLD,flare)
		_rod(prev,point,width*fade,Color("422829"))
		_rod(prev+UP*.29,point+UP*.29,.28*fade,heat)
		_streak(prev+UP*.36,point+UP*.36,1.12+1.91*flare,heat,fade*.82)
		if i%2:
			var spur := point+lip*(1.07 if i%4==1 else -1.07)+(point-prev)*.21
			_rod(point+UP*.1,spur,.13*fade,Color("472b27"))
			_rod(spur,spur+lip*.66-(point-prev)*.19,.13*fade,Color("472b27"),Shape.CONE)
			if detailed:
				_draw_part(Shape.BLOCK,prev+lip*.47,Vector3(.34,.32,.49)*fade,Color("815039"),Basis(side,.31*i))
		if flare > 0.0:
			# Slabs of broken rock heave outward on the second beat.
			var h := flare*(2.03+1.74*cos(i*2.19))
			var tip := point+UP*h+lip*.62*flare
			_rod(point,tip,1.06*flare,SUNSET if i%2 else GOLD,Shape.CONE)
			_streak(point,tip+UP*.56,1.81*flare,GOLD,flare)
			if i%2:
				var ledge := point+lip*(.85 if i%4==1 else -.85)
				var block := Vector3(.78,1.33+.47*sin(i*4.7),.73)*flare
				var tilt := Basis(side.cross(UP),(-.57 if i%4==1 else .57)*flare)
				_draw_part(Shape.BLOCK,ledge+UP*block.y*.31,block,Color("503837"),tilt)
				_rod(ledge+UP*block.y*.56,ledge+UP*block.y*1.63+lip*.54,.64*flare,Color("802d1f"),Shape.GEM)
				_wave(point+UP*.23,1.72*flare,EMBER,.81*flare)
			if detailed:
				var rock := point+lip*(1.11+sin(i+age*7)) + UP*(2.45+1.37*sin(i*2.7))*flare
				_draw_part(Shape.BLOCK,rock,ONE*(.45+.16*cos(i*4.21))*flare,Color("815039"),Basis(side,h))
				_mist(rock+UP*.24,1.6*flare,Color("743b39"),.52*flare)
				var ember := prev.lerp(point,.57)+UP*h*.48
				_streak(ember,ember+UP*1.55-lip*.74,.42*flare,GOLD,flare)
				if i%5==2:
					_arc(tip+UP*1.84,point,.13*flare,ICE,age)
		prev = point

func _kraken(root: Vector3,end: Vector3,d: Vector3,side: Vector3,warm: float,age: float,radius: float) -> void:
	var fade := 1.0-smoothstep(.14,.49,age)
	var rise := smoothstep(.03,.61,warm)
	var slap := smoothstep(.63,1.0,warm)
	var k := (1.0-smoothstep(.43,.74,age))*rise
	var a := root-UP*.24
	var b := (root+UP*7.9-d*1.34).lerp(root.lerp(end,.34)+UP*.36,slap)
	var c := (root+UP*8.6+d*8.74).lerp(root.lerp(end,.71)+UP*.41,slap)
	var dst := (root+d*4.54+UP*3.15).lerp(end+UP*.27,slap)
	_draw_part(Shape.POOL,root,Vector3(4.5,.26,4.5)*k,Color("12453fd4"))
	_wave(root+UP*.07,2.1*k,SEA,.88*k)
	_ring(root+UP*.09,2.1*k,Color(VENOM,.73))
	if not crowded:
		# Two foaming spiral wakes trail the rising arm, subsiding on impact.
		for j in 2:
			var last := root
			for i in range(1,13):
				var u := i/12.0
				var axis := _dir(u*6.2-warm*4.5-2.0*maxf(0,age)+j*PI)
				var crest := root+axis*u*2.06*k+UP*(.26+sin(u*PI)*.71*fade)*k
				_rod(last,crest,.38*k,Color(SEA,.66),Shape.FAINT)
				_streak(last,crest,.49*k,PEARL,.67*k)
				if i%2:
					var spray := crest+UP*(.42+.4*cos(18*u+11*age))*k*fade+axis*.35
					_rod(crest,spray,.25*k,SEA,Shape.CONE)
				last = crest
	if fade*rise > .001:
		# A single curled limb. Twist the illuminated ventral stripe around
		# it so the suckers follow the curve, including during the slap.
		var n := 17 if crowded else 30
		var prev := a
		var ventral := a
		for i in range(1,n+1):
			var u := float(i)/n
			var point := a.bezier_interpolate(b,c,dst,u*rise)
			var size := lerpf(2.16,.22,u)*rise*fade
			var glint := Color("104368").lerp(Color("22d1a3"),u)
			_rod(prev,point,size,glint)
			_orb(point,size,glint)
			var tangent := prev.direction_to(point)
			if tangent.is_zero_approx(): tangent = UP
			var facing := view.z.slide(tangent).normalized()
			var curl := sin(4.2*u+.68*warm)*.78
			var cup := point+facing.rotated(tangent,curl)*size*.47
			if i > 1:
				_rod(ventral,cup,size*.37,Color("58d8a4"))
				_streak(ventral,cup,size*.91,SEA,.48)
			if i%2:
				_orb(cup,size*.51,Color("ceffaf"))
				_orb(cup+view.z*size*.14,size*.3,Color("243e56"))
			if not crowded and i%3 == 0:
				var fall := fmod((age+.58)*2.1+.47*i,1.0)
				var drop := point+facing*size*.49-UP*fall*fall*1.35
				_streak(drop,drop+UP*fall*1.23,.29,SEA,.73*fade)
				_orb(drop,.15*fade,VENOM)
			prev = point
			ventral = cup
	if age >= 0:
		# The crests reach the widened aftershock radius on the second hit.
		var aftershock := radius*1.7
		_begin_blast(aftershock)
		var spread := smoothstep(0,.48,age)*aftershock
		var n := 11 if crowded else 18
		for s: int in [-1,1]:
			var last := root+side*spread*s
			for i in n:
				var surge := sin(i*.92+age*7+s)
				var p := root.lerp(end,float(i)/(n-1))+side*(spread+.24*surge)*s
				var crash := sin(PI*clampf(age/.67,0,1))
				var h := (.91+.51*surge)*k*(1.0+.61*crash)
				var crest := p+side*s*h*.38+UP*h
				_draw_part(Shape.POOL,p+UP*h*.37,Vector3(2.2,h,2.2),Color("138474",.58*k))
				_rod(last,crest,h*.42,Color(SEA,.66*k),Shape.FAINT)
				if i%2:
					_streak(last,crest,.93*k,PEARL,.84*k)
					var breaker := crest+side*s*(.37-.52*crash)+UP*h*.48
					_rod(crest,breaker,h*.48,SEA,Shape.CONE)
					_streak(crest,breaker,.56*k,VENOM,k)
				if not crowded and i%3:
					if i%3==1:
						var spout := crest+side*s*crash+UP*crash*(1.3+surge)
						_draw_part(Shape.DROPLET,spout,ONE*.46*crash,ICE)
						_streak(crest,spout,.42*crash,PEARL,k)
					var spray := crest+side*s*.52+UP*(.86+.68*cos(i*4.76-age*11))
					_streak(crest,spray,.27*k,VENOM,.84*k)
					_orb(spray,.13*k,VENOM)
				last = crest

func _eclipsed_sun(sun: Vector3,muzzle: Vector3,warm: float,sec: float,k: float) -> void:
	if k < .001: return
	# Offset the corona behind the dark disk so the centre stays black.
	_halo(sun,7.53*k,SUNSET,.92)
	_orb(sun,2.62*k,GOLD)
	_orb(sun+(view.z*.57+view.x*.09)*k,2.39*k*warm,Color("170f29"))
	_wave(sun,1.38*k,EMBER,k,view.z)
	_ring(sun,1.38*k,Color(GOLD,k),view.z,3.86)
	# Serrated solar corona. During the eclipse the plasma curls around
	# the black disk instead of crossing over its face.
	var corona := sun+view.z*.11
	var last := corona+(view.x*cos(sec*.48)+view.y*sin(sec*.48))*1.36*k
	var n := 10 if crowded else 20
	for i in n:
		var theta := TAU*i/n+sec*.48
		var axis := view.x*cos(theta)+view.y*sin(theta)
		var tangent := view.z.cross(axis)
		var length := 1.74+.31*sin(i*2.13+sec*6)+.33*(i%2)
		var edge := corona+axis*1.36*k
		var point := corona+(axis*length+tangent*.35)*k
		_rod(edge,point,.46*k,SUNSET if i%2 else GOLD,Shape.CONE)
		_streak(edge,point+axis*.43*k,.53*k,GOLD,k)
		if not crowded:
			_streak(last,point,.36*k,EMBER,k*.67)
			if i%2: _orb(point+axis*(.43+.22*sin(sec*8+i)),.113*k,GOLD)
		last = edge
	for i in 5:
		var u := fmod(sec*2+.2*i,1.0)
		var spark := sun.lerp(muzzle,u)+view.x*sin(u*PI)*sin(u*6+i)*.37
		_streak(spark,spark+UP*.42,.23,GOLD,k)
		_orb(spark,.14*k,EMBER)

func _solar_ray(a: Vector3,b: Vector3,d: Vector3,side: Vector3,age: float) -> void:
	var k := 1.0-smoothstep(.43,.81,age)
	if k < .001: return
	var target := a.lerp(b,smoothstep(-.13,.046,age))
	var pulse := 1.0-smoothstep(0,.18,absf(age-.48))
	var core := k*(1.0+.45*pulse)
	_ribbon(a,target,4.4*core,SUNSET,.64)
	_streak(a,target,5.1*core,SUNSET,.91)
	_streak(a,target,2.1*core,GOLD,.86)
	_rod(a,target,1.04*core,SUNSET)
	_rod(a+view.z*.32*core,target+view.z*.32*core,.64*core,Color("fff2ba"))
	if not crowded:
		# Hot plasma vents alternate sides of the second pulse.
		for i in 6:
			var knot := a.lerp(target,(i+.5)/6.)
			var bend := side*(1 if i%2 else -1)*(.73+pulse)
			var peak := knot+(UP*1.6+bend)*core
			_rod(knot,peak,.47*core,EMBER,Shape.FLAME_JET)
			_streak(knot,peak,.49*core,GOLD,k)
	# Paired flares propagate from the jaws on the two damage beats.
	for time: float in [age,age-.48]:
		if time<0 or time>.4: continue
		var u := time/.4
		var p := a.lerp(target,u)
		var r := (.65+1.16*sin(u*PI))*k
		_wave(p,r,GOLD,1.0-u,d)
		_ring(p,r,Color(PEARL,(1.0-u)*k),d,4.2)
		_halo(p,4.6*core,EMBER,k*.81)
	if not crowded:
		for j: int in [-1,1]:
			var last := a
			for i in range(1,15):
				var u := i/14.0
				var offset := side.rotated(d,u*11-age*14)*(.84+.53*u)*j*core
				var p := a.lerp(target,u)+offset
				_streak(last,p,.61*core,GOLD,.84*k)
				_rod(last,p,.14*k,EMBER,Shape.CONE)
				last = p
	_halo(a,3.8*core,GOLD,.74)
	_illuminate(LightSlot.SPELL,a.lerp(target,.32),SUNSET,2.84*core,6.6)
	_halo(target,3.9*core,EMBER,.88)
	for i in 5:
		var u := fmod(age*1.62+i*.2,1.0)
		var center := a.lerp(target,u)
		var r := (.81+u*.52)*core
		_ring(center,r,Color(GOLD,k*.71),d,1.34)
		for j: int in [-1,1]:
			var p := center+side.rotated(d,u*8+age*11)*r*j
			_streak(p-d*1.44,p,.28*core,GOLD,k)
	for i in 13:
		var p := a.lerp(target,i/12.0)+side*sin(i*1.62)*.69
		var h := (.72+.42*sin(i+age*19))*core
		p = _ground(p)
		_rod(p,p+UP*h,.49*k,EMBER if i%2 else GOLD,Shape.CONE)
		if not crowded:
			_streak(p,p+UP*h*1.86,.74,EMBER,k)
			for j: int in [-1,1]:
				var flank := p+side*(1.24+.32*sin(i*2.97))*j
				_rod(flank,flank+UP*h*.64+d*.37,.38*k,SUNSET,Shape.CONE)

func line_attack(s: Dictionary) -> void:
	if not visible_fx: return
	var kind := str(s.draw)
	# The path or warning owns these strokes for their whole lifetime.
	if kind == "snowball":
		_cue(Layer.DEBRIS,_snow,.48,{"p":_at(s.aim,.63)})
		return
	if kind in ["horn","kraken","eclipse","aftershock","wheel","cyclone","ship","toxic_wave"]: return
	var a := _at(s.origin,.12)
	var b := _at(s.aim,.12)
	if a.is_equal_approx(b): return
	var life := 2.4 if kind == "jet" else .89 if kind == "ridge" else .37
	var muzzle: Vector3 = s.get("muzzle",a+UP*.62)
	var index := int(s.get("head_index",1))
	if kind == "hydra":
		muzzle += a.direction_to(muzzle).cross(UP).normalized()*.51*(index-1)-UP*.41*absi(index-1)
	_cue(Layer.AREA,_line,life,{"a":a,"b":b,"muzzle":muzzle,"kind":kind,
		"tone":s.tone,"radius":s.radius,"id":s.id,"head":index,"arc":s.get("mill_arc",0.0)})

func _snow(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var k := 1.0-t
	var n := 10 if crowded else 20
	for i in n:
		var ray := _dir(i*2.39)
		var point := p+ray*(1.51+(i%3)*.72)*t+UP*(sin(t*PI)*(1.2+i%4*.59)-.5*t)
		_draw_part(Shape.METAL,point,ONE*k*(.37+.1*(i%3)),ICE if i%2 else PEARL)
		var tail := point-(ray+UP*cos(t*PI)*1.94)*.78
		_streak(tail,point,.48*k,ICE,k)
		if i%2 and not crowded:
			_mist(point,2.1,PEARL,k*.6)
			_rod(point,point+ray*.52*k,.24*k,ICE,Shape.CRYSTAL)
	if not crowded:
		for i in 6:
			var axis := view.y.rotated(view.z,i*TAU/6+t*.69)
			var tip := p+axis*(.38+1.42*t)
			_streak(p,tip,.28*k,PEARL,k)
			for j: int in [-1,1]:
				_rod(p.lerp(tip,.57),tip+axis.cross(view.z)*.33*j,.1*k,ICE,Shape.CRYSTAL)
	_wave(p-UP*.43,.49+2*t,ICE,.93*k)
	_halo(p,4.7,ICE,.76*k)
	_wave(p+UP*.44,(.76+1.94*t)*k,PEARL,k,view.z)

func _line(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var muzzle: Vector3 = c.muzzle
	var dir := a.direction_to(b)
	var side := dir.cross(UP).normalized()
	var fade := 1.0-smoothstep(.55,1,t)
	match c.kind:
		"jet":
			_pitch(a,b,dir,side,muzzle,c.radius,fade,sec)
		"dragon","hydra":
			_breath(c,a,b,muzzle,sec,fade)
		"mill":
			_crescent(muzzle.lerp(b+UP*.61,t)+UP*(4.0*t*(1.0-t)*c.arc),dir,side,fade,sec)
		"ridge":
			_ridge(a,b,dir,side,t,fade)
		"rift":
			_rift(a+UP*.86,b+UP*.86,dir,t,fade)
		"pierce":
			var p := muzzle.lerp(b+UP*.85,t)
			_bolt(p,dir,side,ICE,1.78,false)
			if not crowded:
				for j: int in [-1,1]:
					var barb := p-dir*1.37+side*j*.75
					_rod(barb,p,.32*fade,PEARL,Shape.CONE)
					_arc(barb,p-dir*2.5,.084*fade,ICE,sec)
			_ribbon(muzzle,p,2.05*fade,ARC_BLUE,.65*fade)
			_arc(muzzle,b+UP*.85,.15*fade,ICE,sec)
			_streak(muzzle,p,1.63,ARC_BLUE,fade)
			_halo(p,3.8,ICE,fade*.74)
			for i in 3:
				var u := fmod(.33*i+t*2.19,1.0)
				var ring := p-dir*minf(muzzle.distance_to(p),.38+4.4*u)
				var radius := (.36+u*.89)*fade
				_ring(ring,radius,Color(ICE,fade*(1.0-u)),dir,1.96)
				for s: int in [-1,1]:
					var spark := ring+side.rotated(dir,u*9.1+t*TAU)*s*radius
					_streak(p,spark,.29,PEARL,(1.0-u)*fade)
		_: # Storm eye links its two moving cyclones.
			var start := a+UP*.84
			var end := b+UP*.84
			_arc(start,end,.21*fade,c.tone,sec)
			_streak(start,end,2.6*fade,ARC_BLUE,.91*fade)
			for p: Vector3 in [start,end]:
				_halo(p,3.55,ICE,.75*fade)
				var fork := p+UP*5.2+side*sin(sec*21)
				_streak(fork,p,1.46,ARC_BLUE,fade)
				_arc(p,fork,.15*fade,ICE,sec)
				_wave(p-UP*.63,(.51+1.9*t),ICE,fade)
				if c.id==46 and not crowded:
					for i in 4:
						var spoke := _dir(i*PI*.5+sec*11.)
						var tip := p+spoke*(1.41+.73*t)
						_arc(fork,tip,.095*fade,ICE,sec)
						_streak(tip,tip+spoke.cross(UP),.39*fade,ARC_BLUE,fade)

# Tar keeps burning after the brief initial jet. Its glowing banks stay put
# when the barrel starts tracking another target.
func _pitch(a: Vector3,b: Vector3,dir: Vector3,side: Vector3,muzzle: Vector3,r: float,k: float,sec: float) -> void:
	var spray := 1.0-smoothstep(.18,.37,sec)
	_illuminate(LightSlot.SPELL,a.lerp(b,.48)+UP*1.1,EMBER,(1.8+spray)*k,5.7)
	if spray > 0:
		_streak(muzzle,b+UP*.15,3.27*spray,EMBER,.92*spray)
		_rod(muzzle,b+UP*.15,.48*spray,GOLD)
		for j: int in [-1,1]:
			var p := muzzle
			for i in range(1,8):
				var u := i/7.0
				var next := muzzle.lerp(b,u)+side*u*r*.68*j+UP*sin(u*PI)*.83
				_streak(p,next,1.25*spray,EMBER,.8*spray)
				_rod(p,next,.27*spray,SUNSET)
				p = next
	# A lone jet lives for 2.4 s. Overlapping tar fields can fill the cone
	# buffer before the global crowd threshold is reached.
	var n := 7 if crowded or clips[Layer.AREA].size() > 15 else 11
	var length := a.distance_to(b)/n
	for i in n:
		var spot := a.lerp(b,(i+.5)/n)
		var width := r*(.82+.13*sin(i*4.31))*k
		_draw_part(Shape.POOL,spot,Vector3(width*2,.15,width*2),Color("361926ba"))
		for j: int in [-1,1]:
			var edge := spot+side*width*.74*j+UP*.083
			var wave := sin(i*4.11+sec*11+j*1.61)
			var tip := edge+UP*(.89+.61*wave)*k+dir*.31
			_streak(edge-dir*length*.61,edge+dir*length*.61,.35*k,EMBER,k)
			_rod(edge,tip,.55*k,SUNSET,Shape.CONE)
			if not crowded:
				_rod(edge+view.z*.14,edge.lerp(tip,.64)+view.z*.16,.28*k,GOLD,Shape.CONE)
				if i%3==1:
					var spit := fposmod(sec*1.27+i*.71+j*.29,1.)
					var drop := edge-side*j*spit*.58+UP*(.22+1.35*sin(PI*spit))
					_draw_part(Shape.METAL,drop,ONE*(.16+.28*sin(PI*spit))*k,Color("3b1726"))
					_streak(drop,drop-UP*(.53-spit),.27,EMBER,k)
				var rise := fmod(sec*1.91+.25*j+.27*i+1.0,1.0)
				_orb(tip+UP*rise*.93,.19*(1.0-rise)*k,GOLD)
				_streak(edge,tip+UP*.29,1.38*k,EMBER,.81*k)
				if i%2: _mist(tip+UP*rise,1.69*k,INK,.56*(1.0-rise))

func _breath(c: Dictionary,a: Vector3,b: Vector3,muzzle: Vector3,sec: float,k: float) -> void:
	# Join the dragon's seven discrete contact rays into one moving plume.
	# Hydra heads fire independently, including when focused on a champion.
	var sweeping: bool = c.kind == "dragon"
	var clock := sec+.18*float(c.head)
	if sweeping and c.head < 6:
		b = a+(b-a).rotated(UP,-.52/6.0*minf(1,sec/.18))
		k *= 1.0-smoothstep(.18,.27,sec)
	if k < .001: return
	var tip := b+UP*.88
	var dir := muzzle.direction_to(tip)
	var side := dir.cross(UP).normalized()
	var scale := (1.0 if sweeping else .78)*k
	var hot := Color("ffe594") if sweeping else Color("ffc444")
	if not sweeping: hot = [Color("ff935a"),Color("fff8be"),Color("ffd05d")][c.head]
	_streak(muzzle,tip,4.06*scale,SUNSET,.86*k)
	_ribbon(muzzle,tip,3.89*scale,EMBER,.49*k)
	_halo(muzzle,2.52*scale,hot,.79)
	_illuminate(LightSlot.SPELL,muzzle.lerp(tip,.42),EMBER,2.5*scale,5.6)
	var full: bool = not crowded and clips[Layer.AREA].size()<=12
	var n := 14 if full else 8
	var previous := muzzle
	var tongue := muzzle
	for i in range(1,n+1):
		var u := i/float(n)
		var wave := sin(17*u-clock*28)
		var curl := side*sin(u*13-clock*31)+UP*wave
		# Widen the flame with distance but keep the tongues inside the fan.
		var radius := (.34+u*1.55+.33*wave*u)*scale
		var p := muzzle.lerp(tip,u)+curl*radius*.27
		var paint := EMBER.lerp(Color("ee3111"),u) if sweeping else Color("e72510")
		_rod(previous,p,radius,paint)
		_orb(p,radius,paint)
		var core := p+view.z*radius*.49-UP*.11*radius
		_rod(tongue,core,radius*(.61-.36*u),hot)
		_streak(tongue,core,radius*1.94,GOLD,.63*k)
		if full:
			var flare := p+dir*(.78+.49*u)+curl*radius*.52+UP*radius*.74
			_rod(p,flare,radius*.92,paint,Shape.CONE)
			_streak(p,flare,radius*1.44,EMBER,.65*k)
			# Backlit wisps detach from the main flow and drift upward.
			if i%2:
				var smoke := fposmod(clock*2.2+i*.13,1.0)
				var ember := flare+(dir*1.16+UP*radius)*smoke
				_rod(flare,ember,.39*(1.0-smoke)*radius,GOLD,Shape.CONE)
				_streak(ember,ember+dir*.46,.38*scale,PEARL,k*(1.0-smoke))
			if i%3==1:
				var twist := side.rotated(dir,clock*13.-u*8.)*radius*.56
				var plume := p+dir*.8+twist+UP*.41
				_rod(p,plume,radius*.72,hot,Shape.FLAME_JET)
				_streak(plume,plume+UP*.6,.25,hot,k)
			var spark := p+curl*radius*.89
			_streak(spark-dir*.59,spark,.23*scale,GOLD,k)
			if i%3 == 0: _mist(p+UP*radius,2.35*radius,Color("703239"),.49*k)
		previous = p
		tongue = core

func _crescent(center: Vector3,dir: Vector3,side: Vector3,k: float,sec: float) -> void:
	var blade := side.rotated(dir,.63*sin(sec*15))
	var n := 8 if crowded else 12
	var last := center-dir*.88-blade*1.72
	for i in range(1,n+1):
		var u := 2.0*i/n-1.0
		var point := center+blade*u*1.72-dir*.88*u*u
		var taper := (1.0-absf(u-1.0/n)*.82)*k
		_rod(last,point,.54*taper,SUNSET)
		_rod(last+UP*.21,point+UP*.21,.24*taper,GOLD)
		_streak(last,point,.97*taper,EMBER,k)
		var tail := point-dir*taper*(2.13+.88*sin(i*2.91+sec*15))
		_streak(point,tail,1.14*taper,EMBER,.86*k)
		_rod(point-UP*.18,tail-UP*.14,.38*taper,Color(EMBER,.47*k),Shape.FAINT)
		if not crowded and i%2:
			_rod(point,tail,.29*taper,EMBER,Shape.CONE)
			var fang := point+dir*.69*taper+blade*u*.62
			_rod(point,fang,.31*taper,PEARL,Shape.CONE)
			_streak(point,fang,.4*taper,GOLD,k)
			_orb(tail-dir*.22,.12*k,GOLD)
		last = point

func _ridge(a: Vector3,b: Vector3,dir: Vector3,side: Vector3,t: float,fade: float) -> void:
	var k := smoothstep(0,.16,t)*fade
	var foot := a.lerp(b,.53)
	_wave(foot,1.42*smoothstep(0,.39,t),ICE,1.0-smoothstep(.21,.56,t))
	_halo(foot+UP*.54,4.88*k,ICE,.63*fade)
	_draw_part(Shape.POOL,foot,Vector3(2.94,.18,2.94)*k,Color("75d1edaa"))
	# Splinters fly outward as each section breaks through the ground.
	if not crowded:
		for j in 6:
			var ray := _dir(j*2.4)
			var point := foot+ray*(.38+t*.98)+UP*(sin(t*PI)*(1.8+j%3*1.24))
			var tail := point-(ray*.1+UP*cos(t*PI)*.52)*k
			_rod(tail,point,.17*k,ICE,Shape.CRYSTAL)
			_streak(tail,point,.34*k,PEARL,k)
	for i in 3:
		var ground := a.lerp(b,.24+i*.29)
		var h := k*(4.03 if i == 1 else 1.64+i*.39)
		var tip := ground+UP*h+dir*.59*k+side*(i-1)*.69*k
		_rod(ground,tip,.44*h,Color("41a2ff"),Shape.CRYSTAL)
		_rod(ground+view.z*.19*h,tip,.21*k,PEARL,Shape.CONE)
		_streak(ground+view.z*.21*h,tip,.91*k,ICE,k)
		if not crowded:
			for j: int in [-1,1]:
				var piece := ground+side*j*.45+UP*.05
				_rod(piece,piece+UP*h*.51+side*j*.82*k,.47*k,ICE,Shape.CRYSTAL)
				var chip := piece+UP*h*.69+side*j*t
				_streak(chip,chip+UP*.37,.16*k,PEARL,k)

# The shot emerges behind the formation. A dark iris and spinning amber
# notches make the exit legible even when the ring is seen almost edge-on.
func _rift(a: Vector3,b: Vector3,dir: Vector3,t: float,k: float) -> void:
	var radius := (1.14+.43*sin(t*PI))*k
	a += UP*.63
	var normal := (dir+view.z*(.44 if dir.dot(view.z)>=0 else -.44)).normalized()
	_rod(a-normal*.11,a+normal*.11,1.74*radius,Color("311d51"))
	_ring(a,radius,Color(MAGIC,k),normal,2.53)
	_ring(a,radius*.76,Color(PEARL,k),normal)
	_halo(a,3.39*radius,MAGIC,k*.69)
	_wave(a,radius*(1.69-.61*t),MAGIC,k*.93,normal)
	var radial := normal.cross(UP).normalized()
	for i in 8:
		var axis := radial.rotated(normal,i*TAU/8+t*1.7)
		_rod(a+axis*radius*.88,a+axis*radius*1.21,.21*k,GOLD,Shape.CONE)
		var wake := axis.rotated(normal,-.46)
		_streak(a+axis*radius,a+wake*radius*1.34,.53*k,MAGIC,k)
		if not crowded and i%2:
			var shard := a+axis*radius*(1.21+.61*t)-normal*t
			_rod(shard,shard+wake*.58,.32*k,MAGIC,Shape.GEM)
			_streak(shard,shard+normal,.29*k,GOLD,k)
	var p := a.lerp(b,t)
	_streak(a,p,2.41,MAGIC,k)
	_rod(a,p,.56,Color(MAGIC,k*.62),Shape.FAINT)
	_rod(p-dir*1.48,p,.72,PEARL,Shape.CONE)
	for i in 2:
		var offset := dir.cross(UP).normalized().rotated(dir,t*TAU*1.6+i*PI)*.37*k
		_streak(p-dir*1.72+offset,p+offset,.32,MAGIC,k)
