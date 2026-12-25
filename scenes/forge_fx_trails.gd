extends "res://scenes/forge_fx_canvas.gd"
## Every stroke is reconstructed from siege time. Delayed launches, ricochets
## and the returning hammer each start a new trail at the start of their leg.

enum Wake { BRASS, DUST, TOXIN, RUNE, STORM, FIRE, ICE, RAINBOW, SAND }

func _wake_kind(id: int) -> Wake:
	match id:
		4,8,12,18,23,28,33,36,40: return Wake.TOXIN
		5,9,13,20,34,38,45,59: return Wake.RUNE
		6,10,14,31,39,48,61: return Wake.STORM
		7,11,15,22,25,29,35,37,50,62: return Wake.FIRE
		51,52,53,54,55: return Wake.ICE
		44: return Wake.RAINBOW
		60: return Wake.SAND
		21,49: return Wake.DUST
		_: return Wake.BRASS

func _flight_trail(c: Dictionary,b: Vector3,p: Vector3,side: Vector3,t: float,sec: float) -> void:
	var id := int(c.id)
	var a: Vector3 = c.a
	var arc := float(c.arc)
	if id == 61 and c.has("duration") and sec > float(c.duration):
		a = b
		b = c.a
		arc = .9
		t = (sec-float(c.duration))/.48
	var kind := _wake_kind(id)
	var tone: Color = c.shot.get("tone",GOLD)
	match kind:
		Wake.STORM: tone = Color("6fc7ff") if id != 48 else VENOM
		Wake.FIRE:
			if id != 50: tone = EMBER
		Wake.ICE: tone = ICE
		Wake.RUNE: tone = MAGIC
		Wake.SAND: tone = GOLD
		Wake.DUST: tone = Color("d9b07f")
	var heavy := id in [21,22,35,36,38,45,55,61]
	var width := 1.24 if heavy else .45 if id in [16,18,23,26,39,40] else .72
	if c.get("ghost",false): width *= .65
	_halo(p,1.05+width,tone,.25 if crowded else .41)
	# Cap both the flight fraction and the world length. Vertical meteors
	# still have a valid trail even when there is no horizontal motion.
	var length := 5.2 if heavy else 4.4 if id in [29,44,50] else 3.35
	var path_length := a.distance_to(b)+2.0*arc
	var turned: bool = c.shot.has("turn_at")
	if turned: path_length = a.distance_to(c.shot.turn_point)+b.distance_to(c.shot.turn_point)
	var span := minf(t,length/maxf(.01,path_length))
	if span < .002: return
	width *= smoothstep(0,.71,t*path_length)
	var drift := side*sin(float(c.phase))*.98 if id == 23 else Vector3.ZERO
	# Keep each signature in ordinary volleys. Only a battery packed with
	# dozens of flights falls back to the tracer core alone.
	var core_only: bool = clips[Layer.FLIGHT].size() > 32
	var n := 8 if kind in [Wake.RUNE,Wake.STORM] else 6
	if crowded: n = 2 if core_only else 3
	var prev := p
	var edge := p
	var tail := p
	for i in range(1,n+1):
		var u := float(i)/n
		var v := t-span*u
		var at := a.lerp(b,v)+UP*(arc*4.0*v*(1.0-v))+drift*sin(v*PI)
		if turned: at = combat.redirected_point(c.shot,a,b,v)
		var k := 1.0-(i-.5)/n
		var ink := tone
		if kind == Wake.FIRE: ink = tone.lerp(GOLD,k*k*.79)
		if kind == Wake.RUNE: ink = tone.lerp(Color("8241fa"),u)
		var alpha := k*(.36 if kind == Wake.DUST else .83)
		if core_only or kind != Wake.RAINBOW:
			_streak(prev,at,width*(.38+.75*k),ink,alpha)
		if not core_only:
			var dir := at.direction_to(prev)
			var up := side.cross(dir)
			var signum := 1 if i%2 else -1
			var spin := sec*11.0+u*TAU
			var offset := side*sin(spin)+up*cos(spin)
			match kind:
				Wake.TOXIN:
					# Droplets swell, then pull away under gravity.
					var drop := at+offset*.32*width-UP*.61*u*u
					var r := width*(.10+.18*k)
					_orb(drop,r,VENOM if i%2 else Color("69bb54"))
					_rod(drop,drop+(prev-drop)*.68,r*.75,VENOM,Shape.CONE)
				Wake.RUNE:
					var spiral := offset*width*.51*sin(u*PI)
					_streak(edge,at+spiral,.22,MAGIC,.46+.52*k)
					_streak(tail,at-spiral,.22,Color("86a4ff"),.46+.52*k)
					edge = at+spiral
					tail = at-spiral
				Wake.STORM:
					var flicker := floorf(sec*24.0)+i*4.7
					var point := at+(up*signum+side*sin(flicker))*width*(.11+.17*absf(cos(flicker)))
					_streak(edge,point,.65*k,tone)
					_rod(edge,point,(.14 if id == 61 else .087)*k,PEARL)
					if i%3 == 1:
						var fork := point+(point-edge)*.74
						_rod(point,fork,.088*k,tone,Shape.CONE)
						if id == 61: _streak(point,fork+side*.35,.46*k,ICE)
					edge = point
				Wake.FIRE:
					var spark := at+offset*width*(.25+.41*u)+UP*u*.24
					_rod(spark,spark-dir*.73*k,.19*k,ink,Shape.CONE)
					if not crowded and id in [22,35,50]:
						_halo(spark,1.27*k,ink,.72)
						_mist(at,1.33*width,INK,.52*sin(PI*u))
					if id in [22,35]:
						_rod(prev,at+offset*.13,.68*k,Color(EMBER,.68*k),Shape.FAINT)
						_streak(prev,at,1.25*k,GOLD,k)
					else:
						_streak(spark,prev,.51*k,ink,k)
				Wake.ICE:
					var speck := at+offset*.46*width
					_rod(speck,speck+(dir+offset*.56)*.57*k,.21*k,ICE,Shape.GEM)
					_streak(speck,speck+dir*.42*k,.23,PEARL)
				Wake.RAINBOW:
					var spread := up*.27
					_streak(prev+spread,at+spread,.63,Color("ff4940"),.41+.51*k)
					_streak(prev,at,.63,Color("70ff4b"),.41+.51*k)
					_streak(prev-spread,at-spread,.63,Color("4697ff"),.41+.51*k)
				Wake.SAND:
					var grain := at+offset*.36-UP*.74*u*u
					_draw_part(Shape.BLOCK,grain,ONE*.14*k,GOLD,Basis(side,spin))
					_streak(grain,grain-UP*.35*k,.19,GOLD)
				Wake.DUST:
					var chip := at+offset*.38*width-UP*.52*u*u
					_mist(chip,1.51*width,Color("ffe2b7"),.82*k)
					_draw_part(Shape.BLOCK,chip,ONE*.27*k,Color("886359"),Basis(side,spin))
				Wake.BRASS:
					if i%2: _streak(at+offset*.18,prev+offset*.18,.18,GOLD,k)
		prev = at

# Rolling weapons follow terrain rather than an airborne ballistic curve.
func _rut(p: Vector3,dir: Vector3,side: Vector3,travel: float,size: float,ice: bool) -> void:
	var tone := ICE if ice else GOLD
	var length := minf(3.2,travel)
	if length < .01: return
	var n := 3 if crowded else 7
	for i in n:
		var u := (i+.5)/n
		var k := 1.0-u
		var at := _ground(p-dir*u*length,.1)
		var spread := size*(.58+.21*u)
		var point := at+side*spread*(1 if i%2 else -1)+UP*(.26+.2*cos(i*2.7+travel))*(1.0-u*u)
		var ink := Color("b0eeff") if ice else Color("75291b")
		_draw_part(Shape.POOL,at,Vector3(1.47,.15,1.47)*spread,Color(ink,.7*k))
		_streak(point,point-dir*.71*k,.43*k,tone)
		if not crowded:
			_mist(point,1.36*spread,tone,.54*k)
			_orb(point,.21*k,PEARL if ice else EMBER)
