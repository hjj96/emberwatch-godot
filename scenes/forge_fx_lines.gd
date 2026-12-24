extends "res://scenes/forge_fx_shots.gd"

func warning(from: Vector2,to: Vector2,tone: Color,age: float,id: int,s: Dictionary={}) -> void:
	if not visible_fx: return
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
		"muzzle":s.get("muzzle",a+UP*1.72),"wave_end":_at(s.get("aim",to),.68),"fault":fault})

func _legend(c: Dictionary,_t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var warm := clampf(sec/float(c.delay),0,1)
	var age := sec-float(c.delay)
	var dir := a.direction_to(b)
	var side := dir.cross(UP).normalized()
	var muzzle: Vector3 = c.muzzle
	if age < 0:
		_rod(a,b,.055,Color(c.tone,.54),Shape.FAINT)
		_halo(muzzle,2.1*warm,c.tone,.63)
	match c.id:
		63:
			for i in 3:
				var u := clampf((warm-i*.18)/(1.0-i*.085),0,1)
				if u < .001 or age > .12: continue
				var alpha := (.88-u*.42)*(1.0-smoothstep(0,.12,age))
				_ring(muzzle.lerp(c.wave_end,u),.37+u*1.58,Color(ICE,alpha),dir,1.96)
			_fault(a,c.fault,side,warm,age)
		64:
			_kraken(a.lerp(b,.13),b,dir,side,warm,age)
		65:
			var k := smoothstep(.08,.91,warm)*(1.0-smoothstep(.57,1.02,age))
			night = maxf(night,k)
			var sun := muzzle+UP*2.35+dir*1.18
			_orb(sun,1.73*k,GOLD)
			_orb(sun+view.z*.33,1.56*k*warm,INK)
			_ring(sun,1.02*k,Color(EMBER,k),view.z,2.64)
			for i in 10:
				var axis := view.x*cos(TAU*i/10+sec)+view.y*sin(TAU*i/10+sec)
				_rod(sun+axis*1.07*k,sun+axis*1.37*k,.09*k,GOLD,Shape.CONE)
			for i in 5:
				_orb(sun.lerp(muzzle,fmod(sec*2+.2*i,1.0)),.15*k,EMBER)
			if age >= 0:
				_solar_ray(muzzle,b+UP*.53,dir,side,age)

func _fault(a: Vector3,path: PackedVector3Array,side: Vector3,warm: float,age: float) -> void:
	var segments := path.size()
	var prev := a
	var fade := 1.0-smoothstep(.54,.74,age)
	var flare := smoothstep(.28,.48,age)*fade
	for i in range(1,segments+1):
		var u := float(i)/segments
		if u > warm: break
		var point := path[i-1]
		var lip := side*(.73 if i%2 else -.73)
		var width := .29+.11*sin(i*1.77)
		_rod(prev,point,width*fade,Color("422829"))
		_rod(prev+UP*.144,point+UP*.144,.13*fade,EMBER.lerp(GOLD,flare))
		if i%2:
			var spur := point+lip*.89+(point-prev)*.22
			_rod(point+UP*.1,spur,.13*fade,Color("472b27"))
			_rod(spur,spur+lip*.66-(point-prev)*.19,.13*fade,Color("472b27"),Shape.CONE)
			if not crowded:
				_draw_part(Shape.BLOCK,prev+lip*.47,Vector3(.34,.32,.49)*fade,Color("815039"),Basis(side,.31*i))
		if flare > 0.0:
			var h := flare*(1.1+.91*cos(i*2.19))
			_rod(point,point+UP*h,.48*flare,EMBER if i%2 else GOLD,Shape.CONE)
			if not crowded:
				_draw_part(Shape.BLOCK,point+lip*.62+UP*h,ONE*.29*flare,Color("815039"),Basis(side,h))
		prev = point

func _kraken(root: Vector3,end: Vector3,d: Vector3,side: Vector3,warm: float,age: float) -> void:
	var fade := 1.0-smoothstep(.14,.49,age)
	var rise := smoothstep(.03,.61,warm)
	var slap := smoothstep(.63,1.0,warm)
	var k := (1.0-smoothstep(.43,.74,age))*rise
	var a := root-UP*.24
	var b := (root+UP*6.46-d*.46).lerp(root.lerp(end,.34)+UP*.36,slap)
	var c := (root+UP*7.58+d*6.71).lerp(root.lerp(end,.71)+UP*.41,slap)
	var dst := (root+d*4.11+UP*3.87).lerp(end+UP*.27,slap)
	_draw_part(Shape.POOL,root,Vector3(4.5,.26,4.5)*k,Color("468b6daa"))
	_ring(root+UP*.09,2.1*k,Color(VENOM,.73))
	if fade*rise > .001:
		var n := 17 if crowded else 30
		var prev := a
		for i in range(1,n+1):
			var u := float(i)/n
			var point := a.bezier_interpolate(b,c,dst,u*rise)
			var size := lerpf(1.63,.19,u)*rise*fade
			var glint := Color("329e8a").lerp(Color("65d9ad"),u)
			_rod(prev,point,size,glint)
			_orb(point,size,glint)
			var ridge := side.cross(point-prev).normalized()
			if ridge.dot(view.z)<0: ridge = -ridge
			_rod(prev+ridge*size*.43,point+ridge*size*.43,size*.21,Color("98e5bd"))
			if i%2:
				var cup := point+(ridge*.41+side*.24)*size
				_orb(cup,size*.53,Color("ceffaf"))
				_orb(cup+view.z*size*.145,size*.31,Color("40485b"))
			prev = point
	if age >= 0:
		var spread := smoothstep(0,.52,age)*3.58
		for i in 11:
			for s: int in [-1,1]:
				var p := root.lerp(end,i/10.0)+side*spread*s
				var h := (.52+.27*sin(i*2.16+age*7))*k
				_draw_part(Shape.POOL,p+UP*h*.37,Vector3(1.78,h,1.78),Color(VENOM,.41*k))
				_orb(p+UP*h,h*.21,Color("f0ffa0"))

func _solar_ray(a: Vector3,b: Vector3,d: Vector3,side: Vector3,age: float) -> void:
	var k := 1.0-smoothstep(.43,.81,age)
	var target := a.lerp(b,smoothstep(-.13,.046,age))
	_ribbon(a,target,2.1*k,EMBER,.83)
	_ribbon(a,target,.98*k,GOLD,.67)
	_rod(a,target,.19*k,Color("fff0b0"))
	for i in 4:
		var start := a.lerp(target,fmod(age*1.47+.25*i,1.0))
		_halo(start,1.71*k,EMBER,.51)
	_halo(a,3.8*k,GOLD,.74)
	_halo(target,2.9*k,EMBER,.53)
	for i in 5:
		var u := fmod(age*1.62+i*.2,1.0)
		_ring(a.lerp(target,u),(.37+u*.44)*k,Color(GOLD,k*.66),d,1.34)
	for i in 13:
		var p := a.lerp(target,i/12.0)+side*sin(i*1.62)*.69
		var h := (.35+.22*sin(i+age*19))*k
		p.y = b.y-.5
		_rod(p,p+UP*h,.29*k,EMBER if i%2 else GOLD,Shape.CONE)

func line_attack(s: Dictionary) -> void:
	if not visible_fx: return
	var kind := str(s.draw)
	# The path or warning owns these strokes for their whole lifetime.
	if kind == "snowball":
		_cue(Layer.DEBRIS,_snow,.48,{"p":_at(s.aim,.63)})
		return
	if kind in ["horn","kraken","eclipse","aftershock","wheel","snowball","cyclone","ship","toxic_wave"]: return
	var a := _at(s.origin,.12)
	var b := _at(s.aim,.12)
	var life := 2.4 if kind == "jet" else .89 if kind == "ridge" else .37
	var muzzle: Vector3 = s.get("muzzle",a+UP*.62)
	if kind == "hydra":
		var index := int(s.get("head_index",1))-1
		muzzle += a.direction_to(muzzle).cross(UP).normalized()*.51*index-UP*.41*absi(index)
	_cue(Layer.AREA,_line,life,{"a":a,"b":b,"muzzle":muzzle,"kind":kind,
		"tone":s.tone,"radius":s.radius,"id":s.id})

func _snow(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	for i in 15:
		var point := p+_dir(i*2.39)*(1.36+(i%3)*.51)*t+UP*(sin(t*PI)*(.6+i%4*.39)-.5*t)
		_draw_part(Shape.METAL,point,ONE*(1.0-t)*(.26+.07*(i%3)),ICE if i%2 else PEARL)
	_halo(p,2.0,ICE,.6*(1.0-t))

func _line(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var muzzle: Vector3 = c.muzzle
	var dir := a.direction_to(b)
	var side := dir.cross(UP).normalized()
	var fade := 1.0-smoothstep(.55,1,t)
	var tone: Color = c.tone
	match c.kind:
		"jet","dragon","hydra":
			if c.kind == "jet":
				for i in 9:
					var spot := a.lerp(b,(i+.5)/9)
					var size := (1.0+.23*sin(i*4.31))*fade
					_draw_part(Shape.POOL,spot,Vector3(1.95,.15,1.95)*size,Color("361926ba"))
					for signum: int in [-1,1]:
						var offset := side*.68*signum*size+UP*.083
						_rod(spot+offset,spot+offset+dir*.82,.095*fade,EMBER,Shape.CONE)
			var stream := 1.0-smoothstep(.18,.37,sec)
			_ribbon(muzzle,b+UP*.31,1.86*stream,EMBER,.84)
			var last := muzzle
			for i in 10:
				var u := fmod(i*.1+sec*1.8,1.0)
				var p := a.lerp(b,u) if c.kind == "jet" else muzzle.lerp(b+UP*.31,u)
				var wave := sin(i*3.71+sec*11)
				var h := (.66+.26*wave)*fade
				var edge := muzzle.lerp(b+UP*.31,(i+1)/10.0)+UP*wave*.14
				_rod(last,edge,(.17+.11*wave)*stream,GOLD)
				_fire(p+side*sin(i*4.6)*.24,(dir+UP).normalized(),h,sec)
				last = edge
		"mill":
			var center := muzzle.lerp(b+UP*.61,t)
			var last := center-dir*.88-side*1.72
			for i in range(1,13):
				var u := i/6.0-1.0
				var point := center+side*u*1.72-dir*.88*u*u
				var taper := 1.0-absf(u-.08)*.78
				_rod(last,point,.32*fade*taper,EMBER)
				_rod(last+UP*.1,point+UP*.1,.14*fade*taper,GOLD)
				if not crowded and i%2:
					_rod(point,point-dir*taper*.87,.17*fade,EMBER,Shape.CONE)
				last = point
		"ridge":
			var k := smoothstep(0,.23,t)*fade
			for i in 3:
				var ground := a.lerp(b,.24+i*.29)
				var h := k*(2.61 if i == 1 else 1.1+i*.24)
				var tip := ground+UP*h+dir*.46*k
				_rod(ground,tip,.45*h,ICE,Shape.GEM)
				_rod(ground+view.z*.21*h,tip,.12*k,PEARL,Shape.CONE)
		"rift":
			for p: Vector3 in [muzzle,a+UP*.86]:
				_ring(p,.86,Color(MAGIC,fade),dir,2.53)
				_ring(p,.67,Color(PEARL,fade),dir)
				_halo(p,2.51,MAGIC,fade*.49)
			var p := a.lerp(b,t)+UP*.86
			_rod(a+UP*.86,p,.24,Color(MAGIC,fade*.62),Shape.FAINT)
			_rod(p-dir*1.34,p,.49,PEARL,Shape.CONE)
		"pierce":
			_bolt(muzzle.lerp(b+UP*.85,t),dir,side,ICE,1.32,false)
			_arc(muzzle,b+UP*.85,.07*fade,ICE,sec)
		_:
			_arc(a+UP*.84,b+UP*.84,.092*fade,tone,sec)
