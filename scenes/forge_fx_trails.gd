extends "res://scenes/forge_fx_canvas.gd"
## Every stroke is reconstructed from siege time. Delayed launches, ricochets
## and the returning hammer each start a new trail at the start of their leg.

enum Wake { BRASS, DUST, TOXIN, RUNE, STORM, FIRE, ICE, RAINBOW, SAND }

func _wake_kind(id: int) -> Wake:
	match id:
		4,8,12,18,23,28,33,36,40,71,81,88: return Wake.TOXIN
		5,9,13,20,34,38,45,59,72,82,89: return Wake.RUNE
		6,10,14,31,39,48,61,74,84,87,90,94: return Wake.STORM
		7,11,15,22,25,29,35,37,50,62,70,73,79,83,91,95: return Wake.FIRE
		51,52,53,54,55,75,85,92: return Wake.ICE
		44: return Wake.RAINBOW
		60: return Wake.SAND
		21,49,69: return Wake.DUST
		_: return Wake.BRASS

func _flight_trail(c: Dictionary,b: Vector3,p: Vector3,side: Vector3,t: float,sec: float) -> void:
	var id := int(c.id)
	var a: Vector3 = c.a
	var arc := float(c.arc)
	if id == 61 and c.has("duration") and sec > float(c.duration):
		a = b
		b = c.a
		arc = .9
		t = (sec-float(c.duration))/float(c.shot.return_time)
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
	var heavy := id in [21,22,35,36,38,45,55,61,87,90,94,95]
	# Moving light competes for the same spell slot as beams and vortices.
	# Stronger casts take priority while the projectile keeps its own trail.
	if kind not in [Wake.BRASS,Wake.DUST] and not c.get("ghost",false):
		var flare:float=(1.61 if heavy else .92)*(.42+.58*sin(PI*t))
		_illuminate(LightSlot.SPELL,p,tone,flare,6.6 if heavy else 4.2)
	# Keep the bright centre narrow at horde density. The tinted outer wake
	# expands in clear air and carries the element across long sight lines.
	var width := 1.85 if heavy else .73 if id in [16,18,23,26,39,40] else 1.17
	if crowded: width *= .71
	if c.get("ghost",false): width *= .65
	_halo(p,1.23+width*1.22,tone,.27 if crowded else .47)
	# Cap both the flight fraction and the world length. Vertical meteors
	# still have a valid trail even when there is no horizontal motion.
	var length := 7.4 if heavy else 6.7 if id in [29,44,50] else 5.15
	# The swept portal and gravity seed need negative space behind the
	# payload. Keep its rim readable as it crosses the coloured wake.
	if id in [44,59,60]: width *= .78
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
	var n := 10 if kind in [Wake.RUNE,Wake.STORM] or heavy else 7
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
		var alpha := k*(.4 if kind == Wake.DUST else .94)
		if core_only or kind != Wake.RAINBOW:
			_streak(prev,at,width*(.38+.75*k),ink,alpha)
		if not core_only:
			var dir := at.direction_to(prev)
			var up := side.cross(dir).normalized()
			var signum := 1 if i%2 else -1
			var spin := sec*11.0+u*TAU
			if id==59: spin = sec*17.-u*TAU
			var offset := side*sin(spin)+up*cos(spin)
			match kind:
				Wake.TOXIN:
					if id==33:
						# A lateral weave follows the knife-carrying snake.
						var coil := at+side*sin(u*TAU*1.68+t*TAU)*.48
						_streak(edge,coil,.39*k,VENOM,.8)
						if not crowded and i%2: _orb(coil,.17*k,GOLD)
						edge=coil
						prev=at
						continue
					# Droplets swell, then pull away under gravity.
					var drop := at+offset*.48*width-UP*.84*u*u
					var r := width*(.10+.18*k)
					_draw_part(Shape.DROPLET,drop,ONE*r,VENOM if i%2 else Color("69bb54"))
					_rod(drop,drop+(prev-drop)*.68,r*.88,VENOM,Shape.CONE)
					if not crowded and i%2:
						_mist(at,1.95*width,Color("489d35"),.61*k)
						_ring(drop,r*.64,Color("dbffa4",k),view.z,1.7*k)
				Wake.RUNE:
					var spiral := offset*width*.62*sin(u*PI)
					if id==59: spiral = offset*width*u*.85
					_streak(edge,at+spiral,.43,MAGIC,.46+.52*k)
					_streak(tail,at-spiral,.43,Color("86a4ff"),.46+.52*k)
					if not crowded and i%4 == 2:
						var jewel := at+spiral*1.32
						_draw_part(Shape.BLOCK,jewel,Vector3(.18,.18,.08)*width,Color("ac59e3"),view*Basis(Vector3.BACK,PI*.25))
						_streak(jewel-view.y*.43,jewel+view.y*.43,.24,PEARL,k)
					edge = at+spiral
					tail = at-spiral
				Wake.STORM:
					var flicker := floorf(sec*24.0)+i*4.7
					var point := at+(up*signum+side*sin(flicker))*width*(.11+.17*absf(cos(flicker)))
					_streak(edge,point,1.12*k,tone)
					_rod(edge,point,(.18 if id == 61 else .105)*k,PEARL)
					if i%3 == 1:
						var fork := point+(point-edge)*.74+side*signum*.34
						_rod(point,fork,.088*k,tone,Shape.CONE)
						if not crowded:
							var tip := fork-dir*.39+side*signum*.26
							_streak(point,fork,.55*k,ICE)
							_streak(fork,tip,.36*k,PEARL)
					edge = point
				Wake.FIRE:
					var spark := at+offset*width*(.25+.41*u)+UP*u*.24
					if id==50 and not crowded:
						# Falling stars retain the colour of the rocket rail.
						var star := spark-UP*u*u*1.6
						_rod(star,star+UP*.43,.11,tone,Shape.CONE)
						_orb(star,.18*k,PEARL)
					_rod(spark,spark-dir*1.24*k,.26*k,ink,Shape.CONE)
					if not crowded and id in [22,35,50]:
						_halo(spark,1.65*k,ink,.72)
						_mist(at,1.33*width,INK,.52*sin(PI*u))
					if id in [22,35]:
						_rod(prev,at+offset*.18,1.32*k,Color(EMBER,.78*k),Shape.FAINT)
						if not crowded:
							var flare := at+offset*width*.39+UP*(u+.47)
							_rod(prev,flare,.54*k,EMBER if i%2 else GOLD,Shape.CONE)
							_streak(spark,spark-dir*.91,.42*k,GOLD)
							if i%2: _draw_part(Shape.BLOCK,spark,ONE*.33*k,Color("743337"),Basis(side,spin))
						_streak(prev,at,1.25*k,GOLD,k)
					else:
						_streak(spark,prev,.76*k,ink,k)
				Wake.ICE:
					var speck := at+offset*.55*width
					_rod(speck,speck+(dir+offset*.56)*.84*k,.32*k,ICE,Shape.CRYSTAL)
					_streak(speck,speck+dir*.68*k,.39,PEARL)
					if not crowded and i%2:
						_mist(at,width*1.68,Color("a7faff"),.54*k)
						_streak(at-offset*.51,at-dir*.68-offset*.78,.51*k,ICE)
				Wake.RAINBOW:
					# The prismatic strands share one curved centreline.
					# Join consecutive edges to prevent gaps at the apex.
					var spread := up*(.54+.27*u)
					_streak(edge,at+spread,.78,Color("ff4940"),.41+.51*k)
					_streak(prev,at,.78,Color("70ff4b"),.41+.51*k)
					_streak(tail,at-spread,.78,Color("4697ff"),.41+.51*k)
					if not crowded:
						_streak(at-spread,at+spread,.17,PEARL,.7*k)
						_orb(at+spread*signum,.19*k,GOLD)
					edge=at+spread
					tail=at-spread
				Wake.SAND:
					var grain := at+offset*(.18+.65*absf(2.*u-1.))-UP*.92*u*u
					_draw_part(Shape.BLOCK,grain,ONE*.23*k,GOLD,Basis(side,spin))
					_streak(grain,grain-UP*.59*k,.35,GOLD)
					if not crowded and i%2: _ring(at,.36+.34*u,Color(GOLD,.74*k),dir,1.8)
				Wake.DUST:
					var chip := at+offset*.38*width-UP*.52*u*u
					if id==49:
						var needle := chip+offset*.84-dir*.48
						_rod(chip,needle,.15*k,Color("26644c"),Shape.CONE)
						_streak(chip,needle,.18,GOLD,k)
						_draw_part(Shape.DROPLET,chip,ONE*.26*k,Color("ffb13d"))
					else:
						_mist(chip,1.51*width,Color("ffe2b7"),.82*k)
						_draw_part(Shape.BLOCK,chip,ONE*.27*k,Color("886359"),Basis(side,spin))
				Wake.BRASS:
					if i%2: _streak(at+offset*.33,prev+offset*.26,.31,GOLD,k)
		prev = at

# Rolling weapons follow terrain rather than an airborne ballistic curve.
func _rut(p: Vector3,dir: Vector3,side: Vector3,travel: float,size: float,ice: bool) -> void:
	var tone := ICE if ice else GOLD
	var length := minf(4.9,travel)
	if length < .01: return
	var n := 3 if crowded else 7
	for i in n:
		var u := (i+.5)/n
		var k := 1.0-u
		var at := _ground(p-dir*u*length,.1)
		var spread := size*(.63+.29*u)
		var point := at+side*spread*(1 if i%2 else -1)+UP*(.26+.2*cos(i*2.7+travel))*(1.0-u*u)
		var ink := Color("b0eeff") if ice else Color("75291b")
		_draw_part(Shape.POOL,at,Vector3(1.47,.15,1.47)*spread,Color(ink,.7*k))
		_streak(point,point-dir*1.04*k,.67*k,tone)
		if not crowded:
			var spray := point+UP*spread*(.91+.64*cos(i*4.12))*k-dir*.51
			_rod(point,spray,.36*k,tone,Shape.CRYSTAL if ice else Shape.CONE)
			_mist(point,1.87*spread,tone,.62*k)
			_orb(point,.21*k,PEARL if ice else EMBER)
