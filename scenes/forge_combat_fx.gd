extends "res://scenes/forge_fx_resonance.gd"
## Public VFX entry points for the forge. The siege owns every collision, HP
## and expiry decision. Effects read strike records without modifying them.

func reaction(point: Vector3, kind: StringName) -> void:
	if not visible_fx or clips[Layer.DEBRIS].size() >= BUDGET[Layer.DEBRIS]: return
	_cue(Layer.DEBRIS,_reaction,.62 if kind == &"steam" else .42,{"p":point,"kind":kind})

func _reaction(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var fade := 1.0-t
	var u := 1.0-fade*fade
	if c.kind == &"steam":
		p += UP*.84+view.z*.32
		_halo(p,2.1,EMBER,.46*fade)
		for i in 4:
			var puff := p+_dir(i*2.39+t)*(.28+.45*u)+UP*(t*1.52+i*.17)
			_mist(puff,1.08+u,PEARL,.98*fade)
			_draw_part(Shape.POOL,puff,ONE*(.26+.54*u),Color(PEARL,.7*fade))
			var drop := p+view.x*(-1 if i%2 else 1)*(.35+u*(1.12-.13*i))+UP*(u*1.48-t*t*2.35-i*.2)
			_rod(drop,drop+UP*.23*fade,.14*fade,Color("53cafa"),Shape.CONE)
			_orb(drop,.14*fade,ICE)
	elif c.kind == &"shatter":
		p += UP*.44
		_wave(p,.32+u*1.51,ICE,.94*fade,view.z)
		var count_shards := 5 if crowded else 9
		for i in count_shards:
			var dir := _dir(i*TAU/count_shards)+UP*(.24+.39*(i%3))
			var tip := p+dir*(.48+u*1.46)-UP*t*t*1.8
			var base := tip-dir*.56*fade
			_rod(base,tip,.26*fade,Color("29adf8"),Shape.GEM)
			_rod(base+view.z*.065,tip,.21*fade,ICE if i%2 else PEARL,Shape.CRYSTAL)
	else:
		_halo(p,2.3,ICE,.72*fade)
		_wave(p,.27+u,PEARL,fade)
		_wave(p,.22+.61*u,ICE,fade,view.z)

func cast(s: Dictionary,muzzle: Vector3) -> void:
	if not visible_fx: return
	var tone := _tint(s.id,s.tone)
	_release(muzzle,combat.battle.arcade_volley.aim_point(s.target,.91),s.id,tone)
	if s.id in [19,26,39,40,58]:
		var span := 1.15 if s.id == 19 else 1.45 if s.id == 58 else .83
		_cue(Layer.AREA,_charge,span,{"p":muzzle,"tone":tone,"id":s.id,"shot":s})
	if s.id == 18:
		for clip: Dictionary in clips[Layer.AREA]:
			if clip.get("trap",false) and clip.id == 18 and clip.shot.source == s.source:
				clip.life = 0.0

func _charge(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var s: Dictionary = c.shot
	var fade := 1.0-smoothstep(.72,1.0,t)
	if c.id == 19:
		var strength := .44+.56*smoothstep(0,.15,sec)
		_halo(p,3.64,ICE,.43+.45*strength)
		_illuminate(LightSlot.SPELL,p,ARC_BLUE,2.41*strength,4.9)
		for i in 3:
			var axis := _dir(i*TAU/3+.88*sec)
			var ray := UP.rotated(axis,sec*6.7+2.7*i)
			_ring(p,(.64+.16*i)*strength,ICE,axis,1.77)
			var tip := p+ray*(.64+.16*i)*strength
			_orb(tip,.23*strength,PEARL)
			if not crowded: _arc(p,tip,.074,ICE,sec)
	elif c.id == 58:
		_runes(p,1.41,GOLD,fade,sec*1.7)
		for i in 3:
			if sec > .41*i:
				_ring(p+UP*i*.24,.54+.23*i,Color(GOLD,fade))
	else:
		var towards := p.direction_to(combat.battle.arcade_volley.aim_point(s.target,.8))
		if towards.is_zero_approx(): return
		var heat := int(s.get("heat",0))
		var rounds: int = combat.MOTION.BURSTS[c.id]
		var step: float = s.burst_step
		var color := VENOM if c.id == 40 else ICE if c.id == 39 else GOLD.lerp(EMBER,heat/3.0)
		var side := towards.cross(UP).normalized()
		if c.id == 26: _ring(p,.35,Color(color,fade),towards,2.3+heat)
		for i in rounds:
			if sec < i*step: continue
			var hot := p+side.rotated(towards,i*TAU/rounds)*.29
			_orb(hot,.12*fade,color)
			var kick := 1.0-smoothstep(.008,.113,sec-i*step)
			if kick>0:
				_halo(hot,2.36*kick,color,.81)
				_wave(hot+towards*(1.0-kick),.31+.46*(1.0-kick),color,kick,towards)
				_rod(hot,hot+towards*1.32*kick,.35*kick,PEARL,Shape.CONE)

func hit(s: Dictionary,aim: Vector2,victims: Array[Dictionary]) -> void:
	if not visible_fx: return
	var mode := str(s.get("mode",""))
	if mode == "trap":
		# A triggered charge consumes its marker immediately.
		for clip: Dictionary in clips[Layer.AREA]:
			if not clip.get("trap",false) or clip.id != s.id: continue
			if clip.shot.source != s.source or clip.shot.cycle != s.cycle: continue
			if s.id == 28 or clip.p.distance_to(_at(aim,.1)) < .1: clip.life = 0.0
	if victims.is_empty(): return
	if mode == "direct" or (mode == "line" and s.id in [18,31,54]):
		var foe := victims[0]
		var point: Vector3 = combat.battle.arcade_volley.aim_point(foe,.87)
		_contact(point,s.id,_tint(s.id,s.tone),.57,false)
	elif mode=="line" and marks:
		var point:Vector3=combat.battle.arcade_volley.aim_point(victims[0],.87)
		marks.deposit(point,imprint(s.id),minf(1.7,s.radius),false)
	# These travelling lanes have no blast at their terminus. Mark only
	# real contacts along the path, including impacts on flying enemies.
	if mode == "line" and s.id in [24,32,42,62] and clips[Layer.DEBRIS].size() < 8:
		var points := PackedVector3Array()
		for i in mini(victims.size(),4):
			points.append(combat.battle.arcade_volley.aim_point(victims[i],.7))
		_cue(Layer.DEBRIS,_lane_spray,.44,{"points":points,"id":s.id,"d":Vector3(s.direction.x,0,s.direction.y)})
	if s.id == 61 and mode == "hammer":
		for i in mini(victims.size(),4):
			var a: Vector3 = combat.battle.arcade_volley.aim_point(victims[i],1.04)
			var b: Vector3 = s.get("muzzle",_at(s.origin,1.92))
			_cue(Layer.DEBRIS,_axe,.61*s.salvo_scale,{"a":a,"b":b,"i":i,"duration":s.return_time})
	if s.id == 48:
		var contact: Vector3 = s.get("air_contact",_at(aim,.74))
		for i in mini(victims.size(),5):
			beam(combat.battle.arcade_volley.aim_point(victims[i],1.4),contact,VENOM,.087,.33)

func _lane_spray(c: Dictionary,t: float,_sec: float) -> void:
	var reach := 1.0-pow(1.0-t,3)
	var k := 1.0-t*t
	var d: Vector3 = c.d
	var side := d.cross(UP)
	for p: Vector3 in c.points:
		if c.id==24:
			# Detached wisps wrap upward after the funnel has passed.
			var last := p
			for i in range(1,9):
				var f := i/8.0
				var axis := _dir(TAU*(f*.84-t*1.5))
				var tip := p+axis*(.53+.71*reach)*f+UP*(1.65*reach-.36)*f
				_streak(last,tip,.29*k,PEARL,k)
				last = tip
		else:
			for j: int in [-1,1]:
				var ray := d*.78+side*j*.87
				var tip := p+ray*reach+UP*(4*t*(1.-t)*(1.34+.42*j)-.53*t)
				var tail := tip-(ray*.59+UP*(.88-1.76*t))*k
				match c.id:
					32:
						_rod(tail,tip,.38*k,EMBER,Shape.FLAME_JET)
						_streak(p,tip,.4*k,GOLD,k)
					42:
						_draw_part(Shape.DROPLET,tip,ONE*.47*k,VENOM)
						_streak(tail,tip,.51*k,VENOM,k)
					62:
						_rod(tail,tip,.36*k,ICE,Shape.CRYSTAL)
						_streak(p,tip,.5*k,PEARL,k)
		if crowded: break

func _axe(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var offset := _dir(c.i*2.39)*.58
	var p := a.lerp(b,minf(1,sec/c.duration))+offset+UP*(sin(t*PI)*.93)
	p = p.lerp(_ground(b+offset,.15),smoothstep(.77,1,t))
	var axis := UP.rotated(view.z,t*TAU+c.i*.71)
	var edge := axis.cross(view.z)
	if not crowded:
		var wake := b.direction_to(a)
		_streak(p,p+wake*1.25,.33,ICE,1.-t)
		_streak(p+axis*.35+edge*.37,p+axis*.35+edge*.37+wake*.79,.22,PEARL,1.-t)
	_rod(p-axis*.38,p+axis*.3,.093,Color("824322"))
	_rod(p+axis*.15,p+axis*.15+edge*.37,.26,Color("78839d"))
	_rod(p+axis*.35+edge*.37,p-axis*.05+edge*.37,.074,PEARL)

func beam(a: Vector3,b: Vector3,tone: Color,width: float,age: float,s: Dictionary={}) -> void:
	if not visible_fx or a.distance_squared_to(b)<.001: return
	if s.get("id",0) == 19:
		for clip: Dictionary in clips[Layer.AREA]:
			if clip.get("id",0) == 19 and clip.shot.source == s.source: clip.life = 0.0
	if s.get("id",0) == 61:
		# A packed hammer impact may select hundreds of victims. Four
		# distinct lightning columns plus the full shockwave are sufficient.
		var matches := 0
		for clip: Dictionary in clips[Layer.AREA]:
			if clip.get("id",0) == 61 and is_same(clip.get("shot",{}),s):
				matches += 1
				if matches >= 4: return
	if marks and s.get("id",0) in [6,10,14,19,31,39,58,61]:
		marks.deposit(b,imprint(s.id),1.55 if s.id in [19,58,61] else .93,false)
	_cue(Layer.AREA,_beam,age,{"a":a,"b":b,"tone":tone,"width":width*float(s.get("projectile_scale",1.0)),"id":s.get("id",0),
		"alternate":s.get("alternate",false),"shot":s,"trap":str(s.get("mode","")) == "trap"})

func _beam(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var w := float(c.width)*(1.0-smoothstep(.57,1.0,t))
	var tone: Color = c.tone
	if c.id == 43:
		var offset := UP*(1.12-.45*smoothstep(.08,.13,float(c.width)))
		a += offset
		b += offset
		var prev := a
		for i in range(1,12):
			var u := i/11.0
			var p := a.lerp(b,u)+UP*(sin(PI*u)*.27*sin(u*6+last_frame*7))
			_rod(prev,p,.36,Color("27715a"))
			_rod(prev+view.z*.17,p+view.z*.17,.14,VENOM)
			if not crowded and i%2: _orb(p+UP*.14,.18,GOLD)
			prev = p
		if not crowded:
			# A loop rises around both ends, tightening as the snake bites.
			for anchor: Vector3 in [a,b]:
				var foot := anchor-offset
				var knee := foot
				for i in range(1,11):
					var u := i/10.
					var radial := _dir(u*TAU*1.38+last_frame*3.)
					var scale_point := foot+radial*sin(u*PI)*(.92-.31*t)+offset*u
					_rod(knee,scale_point,.31,Color("157358"))
					_streak(knee+UP*.1,scale_point+UP*.1,.24,VENOM,.83)
					knee = scale_point
		for p: Vector3 in [a,b]:
			_ring(p,.52,VENOM,UP,1.96)
			_rod(p,p-offset,.136,Color("27715a"))
		_orb(b,.67,Color("27715a"))
		for i: int in [-1,1]:
			_orb(b+view.x*.15*i+UP*.12+view.z*.28,.14,GOLD)
			var fang := b+view.x*.17*i+view.z*.24
			_rod(fang,fang-UP*.49,.16,PEARL,Shape.CONE)
	elif c.id == 28 and c.alternate:
		_rod(a,b,maxf(.056,w),VENOM)
		for p: Vector3 in [a,b]: _vial(p+UP*.19,UP,.24)
	elif c.id == 58:
		_allfather(c,t,sec)
	elif c.id in [19,61]:
		_thunder(c,t,sec)
	else:
		var fade := 1.0-smoothstep(.57,1.0,t)
		if tone == VENOM: _arc(a,b,w*1.67,tone,sec)
		else: _fork(a,b,minf(.21,w*1.67),sec,fade)
		_rod(a,b,w*3.1,Color(tone,.23),Shape.FAINT)
		_streak(a,b,w*9.5,tone,.97*(1.0-t))
		_halo(b,2.38,tone,.68*(1.0-t))

func circle(at: Vector2,radius: float,tone: Color,life: float,s: Dictionary={}) -> void:
	if not visible_fx: return
	var id := int(s.get("id",0))
	if id == 60: tone = GOLD
	if id == 36:
		tone = VENOM
		for clip: Dictionary in clips[Layer.AREA]:
			if clip.get("id",0) == 36 and is_same(clip.get("shot",{}),s): return
	if id in [22,35]: tone = EMBER
	_cue(Layer.AREA,_field,life,{"p":_at(at,.1),"r":radius,"tone":tone,"id":id,
		"shot":s,"trap":str(s.get("mode","")) == "trap"})

func _field(c: Dictionary,t: float,sec: float) -> void:
	if c.id == 18 and c.trap:
		var row: Dictionary = combat.g.build.records.get(c.shot.source,{})
		if row.get("hp",0) <= 0 or row.get("forge_id",0) != 18 or combat.fields.blades.get(c.shot.source,-1) != c.shot.cycle:
			c.life = 0.0
			return
	var p: Vector3 = c.p
	var radius := float(c.shot.get("radius",c.r)) if c.id == 36 else float(c.r)
	var tone: Color = c.tone
	var k := 1.0-smoothstep(.96,1.0,t)
	_ring(p,radius,Color(tone,.79*k))
	var fill := Color(tone,.18*k)
	if c.trap:
		if c.id == 18:
			_knife(p+UP*.41,Vector3(.32,-.94,0),Vector3.BACK,VENOM)
		elif c.id == 22: _rock(p+UP*.21,Vector3.RIGHT,0,.32,EMBER,true,false)
		else: _vial(p+UP*.26,UP,.23)
		return
	match c.id:
		60:
			fill = Color("43307b70")
			_runes(p+UP*.11,radius*.79,GOLD,k,-sec*.38)
			_illuminate(LightSlot.SPELL,p+UP*1.16,MAGIC,1.34*k,radius)
			if not crowded:
				for i in 8:
					var v := fmod(.24*i+sec*.77,1.0)
					var tip := p+_dir(TAU*i/8)*radius*.97
					_streak(tip,tip+UP*(1.0+1.94*v),.34,MAGIC,sin(v*PI)*k)
					_orb(tip+UP*(1.0+1.94*v),.13*sin(v*PI)*k,GOLD)
			_wave(p+UP*.06,radius*(1.0-.17*fmod(sec/.6,1)),GOLD,.77*k)
			_ring(p+UP*.06,radius*.85,Color(GOLD,k))
			for i in 12:
				var ray := _dir(TAU*i/12)
				_rod(p+ray*radius*.86,p+ray*radius*.97,.087,GOLD)
			if not crowded:
				# The pendulum loses a little more of its arc with each beat.
				var pivot := p+UP*2.85+view.z*.32
				var bob := pivot+(view.x*sin(sec*5.2)*.83*(1.-t)-UP*1.25)
				_rod(pivot,bob,.086*k,GOLD)
				_orb(bob,.36*k,GOLD)
				_wave(bob,.34+.57*fmod(sec/.6,1.),GOLD,.69*k,view.z)
			var hand := p+_dir(sec*1.1)*radius*.76
			_streak(p,hand,.47,GOLD,.93*k)
			_rod(p,hand,.084,PEARL)
			_orb(p,.22,GOLD)
			_rod(p,p+_dir(sec*.2+2.35)*radius*.47,.11,GOLD)
		52:
			fill = Color(ICE,.36*k)
			_wave(p,radius,ICE,.56*k)
			for i in 7:
				var v := _dir(2.4*i)*radius*(.21+.18*(i%4))
				_rod(p+v+UP*.07,p+v+Vector3(.54,.07,-.24),.081,PEARL)
				if not crowded:
					var outward:=_dir(i*TAU/7)
					var spike:=p+outward*radius*.88
					var grow:=smoothstep(.0,.29,sec-.034*(i%3))*k
					var tip:=spike+(outward*.34+UP*(1.12+.31*cos(i*1.75)))*grow
					_rod(spike,tip,.51*grow,ICE,Shape.CRYSTAL)
					_streak(spike,tip,.34,ICE,.6*grow)
					var branch:=spike+(outward.cross(UP)*.4+UP*.68)*grow
					_rod(spike,branch,.31*grow,PEARL,Shape.CRYSTAL)
		36,22,35:
			if c.id != 36: fill = Color("5b2b26",.65*k)
			# A meteor battery can leave three burning areas per catapult.
			# Keep every boundary. Thin only the flames inside dense fields.
			for i in (4 if crowded else 9):
				var point := p+_dir(i*2.4)*radius*(.37+(i%3)*.26)
				if c.id == 36:
					var v := fmod(.24*i+sec*.92,1.0)
					if not crowded:
						var swell := sin(v*PI)
						var foam := point+UP*.18
						_ring(foam,.21+.46*v,Color(VENOM,(1.-v)*k))
						_draw_part(Shape.DROPLET,foam,ONE*.74*swell,Color("54be38"))
					_draw_part(Shape.DROPLET,point+UP*(.13+v*1.39),ONE*.48*(1-v),VENOM)
					_mist(point+UP*v*.92,1.63,VENOM,.81*k*(1-v))
				else:
					_fire(point,UP,1.03+.41*sin(i+sec*8),sec)
					if not crowded:
						_mist(point+UP*.89,1.41,INK,.47*k)
						_halo(point+UP*.23,1.51,EMBER,.52*k)
	_draw_part(Shape.POOL,p,Vector3(2*radius,.11,2*radius),fill)

func burst(at: Vector2,radius: float,tone: Color,major: bool,s: Dictionary={}) -> void:
	if not visible_fx: return
	var id := int(s.get("id",0))
	if id == 19: return
	if id == 6: radius = .61
	if id == 44:
		_cue(Layer.AREA,_gate,.64,{"p":_at(at,1.45)})
	if id == 46:
		var dst: Vector2 = s.target.at
		_cue(Layer.AREA,_vortex,.79,{"p":_at(at,.1),"b":_at(dst,.1)})
	var p := _at(at,.18)
	if s.has("air_contact"): p = s.air_contact
	elif id == 50: p += UP*1.38
	elif radius <= .82 or s.get("mode","") == "swarm":
		var foe: Dictionary = s.get("target",{})
		if foe.has("at"): p = combat.battle.arcade_volley.aim_point(foe,.84)
		radius = .61
	_contact(p,id,_tint(id,tone),maxf(.61,radius),major,s.has("stun"))

func _gate(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var grow := 1.0-pow(2.0*t-1.0,4)
	p += UP*.63*grow
	_runes(p,2.48*grow,PEARL,grow,sec*1.35,view.z)
	_illuminate(LightSlot.SPELL,p,MAGIC,3.8*grow,5.6)
	_mist(p,4.7*grow,INK,.89)
	for i in (4 if crowded else 12):
		var ray := view.x.rotated(view.z,i*TAU/12+sec*3.6)
		var tail := p+ray*grow*1.98
		var point := p+ray*grow*.54+view.z*1.27
		_streak(tail,point,.44,Color.from_hsv(i/12.0,.62,1),grow)
		_orb(tail,.14*grow,GOLD)
	for i in 5:
		var tone := Color.from_hsv(.03+i*.15,.71,1,.84)
		_ring(p,(1.34+.16*i)*grow,tone,view.z,2.3)
	if not crowded:
		# Fold the seven ribbons back through the centre of the gate.
		for i in 7:
			var hue := Color.from_hsv(i*.116,.78,1.)
			var start := p+view.x*((i-3)*.38)*grow-view.y*1.5*grow
			var prev := start
			for j in range(1,6):
				var u := j/5.
				var bend := view.z*(u*2.5)+UP*(1.69*u*u-1.34*u)
				var foot := start+bend*grow+view.x*(i-3)*.26*u
				_streak(prev,foot,.39*grow,hue,.88*grow)
				prev=foot
	_halo(p,4.35*grow,MAGIC,.68)

func _vortex(c: Dictionary,t: float,sec: float) -> void:
	_cyclone(Vector3(c.p).lerp(c.b,smoothstep(.11,1,t)),.89,sec)

func gravity(at: Vector2,radius: float,tone: Color,s: Dictionary={}) -> void:
	if not visible_fx: return
	_cue(Layer.AREA,_gravity,1.0 if s.get("id",59) == 45 else .75,{"p":_at(at,.86),"r":radius,"tone":tone,"id":s.get("id",59)})

func stone(at: Vector2,tone: Color,s: Dictionary={}) -> void:
	if not visible_fx: return
	_cue(Layer.AREA,_stone,3.32,{"p":_at(at,.04),"tone":tone,"stone":s.get("stone",{})})

func _stone(c: Dictionary,_t: float,sec: float) -> void:
	if c.stone.get("hp",1) <= 0 and not c.has("broken"):
		c.broken = sec
		c.life = sec+.32
	var axis := Basis(Vector3.BACK,smoothstep(float(c.get("broken",3.0)),c.life,sec)*1.46)
	var k := smoothstep(-.1,.19,sec)
	_monolith(c.p+axis.y*1.18*k,axis,k)
	_ring(c.p+UP*.08,.92,c.tone)
	if not crowded:
		var punch := 1.-smoothstep(.07,.66,sec)
		for i in 7:
			var ray := _dir(i*TAU/7)
			var base: Vector3 = c.p+ray*.68
			var tip := base+UP*punch*(.96+.49*(i%3))+ray*(1.-punch)
			_draw_part(Shape.BLOCK,tip,ONE*.37*punch,Color("696575"),Basis(ray,sec*5.))
			_streak(base,tip,.37*punch,MAGIC,punch)
		_runes(c.p+UP*.07,1.13+.31*punch,MAGIC,k*(1.-smoothstep(3.,3.32,sec)),sec*.48)

func mushroom(at: Vector2,radius: float,tone: Color,s: Dictionary={}) -> void:
	if not visible_fx: return
	burst(at,radius,MAGIC,true,s)
	var p := _at(at,.18)
	_cue(Layer.AREA,_mushroom,1.52,{"p":p,"r":radius,"b":s.get("muzzle",p+UP*2.41)})
