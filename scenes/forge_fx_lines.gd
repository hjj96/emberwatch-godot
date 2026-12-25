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
	var extra := 1.02 if id == 65 else .74
	var fault := PackedVector3Array()
	if id == 63:
		# Sample the path once. The second part of the fissure can cross
		# most of Frontier, long enough for an interpolated floor to clip.
		var n := clampi(ceili(from.distance_to(to)/1.21),12,30)
		var side := -from.direction_to(to).orthogonal()
		for i in range(1,n+1):
			var offset := side*(sin(i*3.47)*.46+cos(i*1.72)*.23) if i < n else Vector2.ZERO
			fault.append(_at(from.lerp(to,float(i)/n)+offset,.11))
	_cue(Layer.FLIGHT,_legend,age+extra,{"a":a,"b":b,"delay":age,"id":id,"tone":tone,
		"muzzle":s.get("muzzle",a+UP*1.72),"wave_end":_at(s.get("aim",to),.68),"fault":fault,
		"radius":float(s.get("radius",2.0))})

func _legend(c: Dictionary,_t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var warm := clampf(sec/float(c.delay),0,1)
	var age := sec-float(c.delay)
	var dir := a.direction_to(b)
	var side := dir.cross(UP).normalized()
	var muzzle: Vector3 = c.muzzle
	if age < 0:
		var color := VENOM if c.id == 64 else GOLD if c.id == 65 else ICE
		_halo(muzzle,2.1*warm,color,.63)
		# Dashes travel down the outer edges of the primary hit.
		var dst := Vector3(c.wave_end)-UP*.57 if c.id == 63 else b
		for i in 4:
			var u := fmod(.25*i+.62*warm,1.0)
			var p := a.lerp(dst,u)
			for s: int in [-1,1]:
				var edge: Vector3 = p+side*c.radius*s
				_streak(edge,edge+dir*.94,.22,color,sin(u*PI)*.91)
	match c.id:
		63:
			for i in 3:
				var u := clampf((warm-i*.18)/(1.0-i*.085),0,1)
				if u < .001 or age > .12: continue
				var alpha := (.88-u*.42)*(1.0-smoothstep(0,.12,age))
				var p := muzzle.lerp(c.wave_end,u)
				var r := .37+u*1.58
				_ring(p,r,Color(ICE,alpha),dir,1.96)
				_wave(p,r,ICE,alpha,dir if dir.dot(view.z) >= 0 else -dir)
				if not crowded:
					for j in 6:
						var spoke := side.rotated(dir,j*TAU/6+u*2)
						var edge := p+spoke*r
						_streak(edge,edge-dir*.91,.29,ICE,alpha)
			_fault(a,c.fault,side,warm,age)
		64:
			_kraken(a.lerp(b,.13),b,dir,side,warm,age,c.radius)
		65:
			var k := smoothstep(.08,.91,warm)*(1.0-smoothstep(.57,1.02,age))
			night = maxf(night,k)
			_eclipsed_sun(muzzle+UP*2.35+dir*1.18,muzzle,warm,sec,k)
			if age >= 0:
				_solar_ray(muzzle,b+UP*.53,dir,side,age)

func _fault(a: Vector3,path: PackedVector3Array,side: Vector3,warm: float,age: float) -> void:
	var segments := path.size()
	var prev := a
	var fade := 1.0-smoothstep(.54,.74,age)
	# The whole fault flares at the aftershock, including the distant end.
	var flare := smoothstep(.28,.48,age)*fade
	for i in range(1,segments+1):
		var u := float(i)/segments
		if u > warm: break
		var point := path[i-1]
		var lip := side*(.73 if i%2 else -.73)
		var width := .36+.11*sin(i*1.77)
		var heat := EMBER.lerp(GOLD,flare)
		_rod(prev,point,width*fade,Color("422829"))
		_rod(prev+UP*.17,point+UP*.17,.14*fade,heat)
		_streak(prev+UP*.21,point+UP*.21,.65+1.24*flare,heat,fade*.82)
		if i%2:
			var spur := point+lip*.89+(point-prev)*.22
			_rod(point+UP*.1,spur,.13*fade,Color("472b27"))
			_rod(spur,spur+lip*.66-(point-prev)*.19,.13*fade,Color("472b27"),Shape.CONE)
			if not crowded:
				_draw_part(Shape.BLOCK,prev+lip*.47,Vector3(.34,.32,.49)*fade,Color("815039"),Basis(side,.31*i))
		if flare > 0.0:
			var h := flare*(1.46+1.01*cos(i*2.19))
			var tip := point+UP*h+lip*.43*flare
			_rod(point,tip,.65*flare,SUNSET if i%2 else GOLD,Shape.CONE)
			_streak(point,tip+UP*.56,1.34*flare,GOLD,flare)
			if not crowded:
				var rock := point+lip*(1.11+sin(i+age*7)) + UP*(1.4+.67*sin(i*2.7))*flare
				_draw_part(Shape.BLOCK,rock,ONE*.29*flare,Color("815039"),Basis(side,h))
				_mist(rock+UP*.24,1.6*flare,Color("743b39"),.52*flare)
				var ember := prev.lerp(point,.57)+UP*h*.48
				_streak(ember,ember+UP*.86-lip*.74,.28*flare,GOLD,flare)
		prev = point

func _kraken(root: Vector3,end: Vector3,d: Vector3,side: Vector3,warm: float,age: float,radius: float) -> void:
	var fade := 1.0-smoothstep(.14,.49,age)
	var rise := smoothstep(.03,.61,warm)
	var slap := smoothstep(.63,1.0,warm)
	var k := (1.0-smoothstep(.43,.74,age))*rise
	var a := root-UP*.24
	var b := (root+UP*6.46-d*.46).lerp(root.lerp(end,.34)+UP*.36,slap)
	var c := (root+UP*7.58+d*6.71).lerp(root.lerp(end,.71)+UP*.41,slap)
	var dst := (root+d*4.11+UP*3.87).lerp(end+UP*.27,slap)
	_draw_part(Shape.POOL,root,Vector3(4.5,.26,4.5)*k,Color("12453fd4"))
	_wave(root+UP*.07,2.1*k,SEA,.88*k)
	_ring(root+UP*.09,2.1*k,Color(VENOM,.73))
	if fade*rise > .001:
		# A single curled limb. Twist the illuminated ventral stripe around
		# it so the suckers follow the curve, including during the slap.
		var n := 17 if crowded else 30
		var prev := a
		var ventral := a
		for i in range(1,n+1):
			var u := float(i)/n
			var point := a.bezier_interpolate(b,c,dst,u*rise)
			var size := lerpf(1.63,.19,u)*rise*fade
			var glint := Color("135360").lerp(Color("23bda4"),u)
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
				_streak(drop,drop+UP*fall*.54,.16,SEA,.73*fade)
				_orb(drop,.15*fade,VENOM)
			prev = point
			ventral = cup
	if age >= 0:
		# The crests reach the widened aftershock radius on the second hit.
		var spread := smoothstep(0,.48,age)*radius*1.7
		var n := 11 if crowded else 18
		for s: int in [-1,1]:
			var last := root+side*spread*s
			for i in n:
				var surge := sin(i*.92+age*7+s)
				var p := root.lerp(end,float(i)/(n-1))+side*(spread+.24*surge)*s
				var h := (.69+.31*surge)*k
				var crest := p+side*s*h*.38+UP*h
				_draw_part(Shape.POOL,p+UP*h*.37,Vector3(1.96,h,1.96),Color("43c27c",.54*k))
				_rod(last,crest,h*.42,Color(SEA,.66*k),Shape.FAINT)
				if i%2: _streak(last,crest,.54*k,SEA,.84*k)
				if not crowded and i%3:
					var spray := crest+side*s*.52+UP*(.48+.36*cos(i*4.76-age*11))
					_streak(crest,spray,.18*k,VENOM,.84*k)
					_orb(spray,.13*k,VENOM)
				last = crest

func _eclipsed_sun(sun: Vector3,muzzle: Vector3,warm: float,sec: float,k: float) -> void:
	if k < .001: return
	# Offset the corona behind the dark disk so the centre stays black.
	_halo(sun,5.3*k,SUNSET,.84)
	_orb(sun,1.93*k,GOLD)
	_orb(sun+(view.z*.43+view.x*.11)*k,1.67*k*warm,Color("170f29"))
	_wave(sun,1.04*k,EMBER,k,view.z)
	_ring(sun,1.04*k,Color(GOLD,k),view.z,2.64)
	var n := 10 if crowded else 20
	for i in n:
		var theta := TAU*i/n+sec*.48
		var axis := view.x*cos(theta)+view.y*sin(theta)
		var length := 1.44+.25*sin(i*2.13+sec*6)+.17*(i%2)
		_streak(sun+axis*.93*k,sun+axis*length*k,.23*k,GOLD,k)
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
	var core := k*(1.0+.51*pulse)
	_streak(a,target,3.8*core,SUNSET,.87)
	_streak(a,target,1.57*core,GOLD,.86)
	_rod(a,target,.68*core,SUNSET)
	_rod(a+view.z*.21*core,target+view.z*.21*core,.48*core,Color("fff0b0"))
	if not crowded:
		for j: int in [-1,1]:
			var last := a
			for i in range(1,15):
				var u := i/14.0
				var offset := side.rotated(d,u*11-age*14)*(.41+.39*u)*j*core
				var p := a.lerp(target,u)+offset
				_streak(last,p,.49*core,GOLD,.84*k)
				last = p
	_halo(a,3.8*core,GOLD,.74)
	_halo(target,3.9*core,EMBER,.88)
	for i in 5:
		var u := fmod(age*1.62+i*.2,1.0)
		var center := a.lerp(target,u)
		var r := (.52+u*.44)*core
		_ring(center,r,Color(GOLD,k*.71),d,1.34)
		for j: int in [-1,1]:
			var p := center+side.rotated(d,u*8+age*11)*r*j
			_streak(p-d*1.44,p,.28*core,GOLD,k)
	for i in 13:
		var p := a.lerp(target,i/12.0)+side*sin(i*1.62)*.69
		var h := (.47+.22*sin(i+age*19))*core
		p.y = lerpf(a.y-1.6,b.y-.5,i/12.0)
		_rod(p,p+UP*h,.32*k,EMBER if i%2 else GOLD,Shape.CONE)
		if not crowded:
			_streak(p,p+UP*h*1.86,.42,EMBER,k)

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
		"tone":s.tone,"radius":s.radius,"id":s.id,"head":index})

func _snow(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var k := 1.0-t
	var n := 8 if crowded else 15
	for i in n:
		var ray := _dir(i*2.39)
		var point := p+ray*(1.36+(i%3)*.51)*t+UP*(sin(t*PI)*(.6+i%4*.39)-.5*t)
		_draw_part(Shape.METAL,point,ONE*k*(.26+.07*(i%3)),ICE if i%2 else PEARL)
		var tail := point-(ray+UP*cos(t*PI)*1.62)*.52
		_streak(tail,point,.33*k,ICE,k)
		if i%2 and not crowded: _mist(point,1.3,PEARL,k*.6)
	_wave(p-UP*.43,.49+2*t,ICE,.93*k)
	_halo(p,2.7,ICE,.76*k)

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
			_crescent(muzzle.lerp(b+UP*.61,t),dir,side,fade,sec)
		"ridge":
			_ridge(a,b,dir,side,t,fade)
		"rift":
			_rift(a+UP*.86,b+UP*.86,dir,t,fade)
		"pierce":
			var p := muzzle.lerp(b+UP*.85,t)
			_bolt(p,dir,side,ICE,1.32,false)
			_arc(muzzle,b+UP*.85,.09*fade,ICE,sec)
			_streak(muzzle,p,.93,ARC_BLUE,fade)
			_halo(p,1.9,ICE,fade*.57)
			for i in 3:
				var u := fmod(.33*i+t*2.19,1.0)
				var ring := p-dir*(.38+2.6*u)
				_ring(ring,(.19+u*.36)*fade,Color(ICE,fade*(1.0-u)),dir)
		_: # Storm eye links its two moving cyclones.
			var start := a+UP*.84
			var end := b+UP*.84
			_arc(start,end,.14*fade,c.tone,sec)
			_streak(start,end,1.71*fade,ARC_BLUE,.91*fade)
			for p: Vector3 in [start,end]:
				_halo(p,2.5,ICE,.63*fade)
				if not crowded: _arc(p,p+UP*1.78+side*sin(sec*21),.09*fade,ICE,sec)

# Tar keeps burning after the brief initial jet. Its glowing banks stay put
# when the barrel starts tracking another target.
func _pitch(a: Vector3,b: Vector3,dir: Vector3,side: Vector3,muzzle: Vector3,r: float,k: float,sec: float) -> void:
	var spray := 1.0-smoothstep(.18,.37,sec)
	if spray > 0:
		_streak(muzzle,b+UP*.15,1.97*spray,EMBER,.92*spray)
		_rod(muzzle,b+UP*.15,.22*spray,GOLD)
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
			var tip := edge+UP*(.46+.33*wave)*k+dir*.21
			_streak(edge-dir*length*.61,edge+dir*length*.61,.35*k,EMBER,k)
			_rod(edge,tip,.39*k,SUNSET,Shape.CONE)
			if not crowded:
				_rod(edge+view.z*.14,edge.lerp(tip,.64)+view.z*.11,.18*k,GOLD,Shape.CONE)
				var rise := fmod(sec*1.91+.25*j+.27*i+1.0,1.0)
				_orb(tip+UP*rise*.72,.12*(1.0-rise)*k,GOLD)
				_streak(edge,tip+UP*.12,.97*k,EMBER,.81*k)
				if i%2: _mist(tip+UP*rise,.84*k,INK,.45*(1.0-rise))

func _breath(c: Dictionary,a: Vector3,b: Vector3,muzzle: Vector3,sec: float,k: float) -> void:
	# Join the dragon's seven discrete contact rays into one moving plume.
	# Hydra heads fire independently, including when focused on a champion.
	var sweeping: bool = c.kind == "dragon"
	var clock := sec+.18*float(c.head)
	if sweeping and c.head < 6:
		b = a+(b-a).rotated(UP,-.52/6.0*minf(1,sec/.18))
		k *= 1.0-smoothstep(.18,.27,sec)
	if k < .001: return
	var tip := b+UP*.49
	var dir := muzzle.direction_to(tip)
	var side := dir.cross(UP).normalized()
	var scale := (1.0 if sweeping else .64)*k
	var hot := Color("ffdd7a") if sweeping else Color("ff9942")
	_streak(muzzle,tip,2.42*scale,SUNSET,.9*k)
	_halo(muzzle,1.67*scale,hot,.73)
	var n := 7 if crowded else 12
	var previous := muzzle
	var tongue := muzzle
	for i in range(1,n+1):
		var u := i/float(n)
		var wave := sin(17*u-clock*28)
		var curl := side*sin(u*13-clock*31)+UP*wave
		var radius := (.22+u*.88+.22*wave*u)*scale
		var p := muzzle.lerp(tip,u)+curl*radius*.39
		var paint := EMBER.lerp(SUNSET,u) if sweeping else Color("ef3b18")
		_rod(previous,p,radius,paint)
		_orb(p,radius,paint)
		var core := p+view.z*radius*.49-UP*.11*radius
		_rod(tongue,core,radius*(.61-.36*u),hot)
		_streak(tongue,core,radius*1.94,GOLD,.63*k)
		if not crowded:
			var flare := p+dir*(.56+.56*u)+curl*radius*.74+UP*radius*.67
			_rod(p,flare,radius*.92,paint,Shape.CONE)
			_streak(p,flare,radius*1.44,EMBER,.65*k)
			var spark := p+curl*radius*1.23
			_streak(spark-dir*.59,spark,.23*scale,GOLD,k)
			if i%3 == 0: _mist(p+UP*radius,2.41*radius,Color("9d4837"),.43*k)
		previous = p
		tongue = core

func _crescent(center: Vector3,dir: Vector3,side: Vector3,k: float,sec: float) -> void:
	var blade := side.rotated(dir,.34*sin(sec*15))
	var n := 8 if crowded else 12
	var last := center-dir*.88-blade*1.72
	for i in range(1,n+1):
		var u := 2.0*i/n-1.0
		var point := center+blade*u*1.72-dir*.88*u*u
		var taper := (1.0-absf(u-1.0/n)*.82)*k
		_rod(last,point,.39*taper,SUNSET)
		_rod(last+UP*.13,point+UP*.13,.17*taper,GOLD)
		_streak(last,point,.97*taper,EMBER,k)
		var tail := point-dir*taper*(1.31+.46*sin(i*2.91+sec*15))
		_streak(point,tail,.76*taper,EMBER,.86*k)
		if not crowded and i%2:
			_rod(point,tail,.29*taper,EMBER,Shape.CONE)
			_orb(tail-dir*.22,.12*k,GOLD)
		last = point

func _ridge(a: Vector3,b: Vector3,dir: Vector3,side: Vector3,t: float,fade: float) -> void:
	var k := smoothstep(0,.23,t)*fade
	var foot := a.lerp(b,.53)
	_wave(foot,1.42*smoothstep(0,.39,t),ICE,1.0-smoothstep(.21,.56,t))
	_halo(foot+UP*.54,3.8*k,ICE,.58*fade)
	for i in 3:
		var ground := a.lerp(b,.24+i*.29)
		var h := k*(2.61 if i == 1 else 1.1+i*.24)
		var tip := ground+UP*h+dir*.46*k+side*(i-1)*.52*k
		_rod(ground,tip,.51*h,Color("50bfff"),Shape.GEM)
		_rod(ground+view.z*.21*h,tip,.12*k,PEARL,Shape.CONE)
		_streak(ground+view.z*.24*h,tip,.63*k,ICE,k)
		if not crowded:
			for j: int in [-1,1]:
				var piece := ground+side*j*.45+UP*.05
				_rod(piece,piece+UP*h*.38+side*j*.57*k,.28*k,ICE,Shape.GEM)
				var chip := piece+UP*h*.69+side*j*t
				_streak(chip,chip+UP*.37,.16*k,PEARL,k)

# The shot emerges behind the formation. A dark iris and spinning amber
# notches make the exit legible even when the ring is seen almost edge-on.
func _rift(a: Vector3,b: Vector3,dir: Vector3,t: float,k: float) -> void:
	var radius := (.85+.19*sin(t*PI))*k
	var normal := (dir+view.z*(.44 if dir.dot(view.z)>=0 else -.44)).normalized()
	_rod(a-normal*.11,a+normal*.11,1.74*radius,Color("311d51"))
	_ring(a,radius,Color(MAGIC,k),normal,2.53)
	_ring(a,radius*.76,Color(PEARL,k),normal)
	_halo(a,3.28*radius,MAGIC,k*.65)
	var radial := normal.cross(UP).normalized()
	for i in 8:
		var axis := radial.rotated(normal,i*TAU/8+t*1.7)
		_rod(a+axis*radius*.88,a+axis*radius*1.21,.13*k,GOLD,Shape.CONE)
	var p := a.lerp(b,t)
	_streak(a,p,1.18,MAGIC,k)
	_rod(a,p,.24,Color(MAGIC,k*.62),Shape.FAINT)
	_rod(p-dir*1.34,p,.49,PEARL,Shape.CONE)
	for i in 2:
		var offset := dir.cross(UP).normalized().rotated(dir,t*TAU*1.6+i*PI)*.37*k
		_streak(p-dir*1.72+offset,p+offset,.32,MAGIC,k)
