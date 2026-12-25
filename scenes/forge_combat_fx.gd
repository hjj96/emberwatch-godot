extends "res://scenes/forge_fx_strikes.gd"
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
			_rod(base+view.z*.065,tip,.13*fade,ICE if i%2 else PEARL,Shape.CONE)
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
	var towards := p.direction_to(_at(s.aim,.8))
	if c.id == 19:
		_halo(p,2.1,ICE,.41+.38*t)
		_ring(p,.42+.17*t,ICE,UP.rotated(view.x,sec*6),2.1)
		for i in 3:
			_orb(p+_dir(sec*8+TAU*i/3)*.51,.104+.061*t,PEARL)
	elif c.id == 58:
		for i in 3:
			if sec > .41*i:
				_ring(p+UP*i*.14,.38+.1*i,Color(GOLD,fade))
	elif not towards.is_zero_approx():
		var heat := int(s.get("heat",0))
		var rounds := 3 if c.id == 40 else 5
		var step := .16 if c.id == 40 else .12-.02*heat
		var color := VENOM if c.id == 40 else ICE if c.id == 39 else GOLD.lerp(EMBER,heat/3.0)
		var side := towards.cross(UP).normalized()
		if c.id == 26: _ring(p,.35,Color(color,fade),towards,2.3+heat)
		for i in rounds:
			if sec < i*step: continue
			var hot := p+side.rotated(towards,i*TAU/rounds)*.29
			_orb(hot,.12*fade,color)
			if sec-i*step < .07: _halo(hot,1.38,color,.56)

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
	if s.id == 61 and mode == "hammer":
		for i in mini(victims.size(),4):
			var a: Vector3 = combat.battle.arcade_volley.aim_point(victims[i],1.04)
			var b: Vector3 = s.get("muzzle",_at(s.origin,1.92))
			_cue(Layer.AREA,_axe,.61,{"a":a,"b":b,"i":i})
	if s.id == 48:
		for i in mini(victims.size(),5):
			beam(_at(victims[i].at,1.4),_at(aim,.74),VENOM,.087,.33)

func _axe(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var offset := _dir(c.i*2.39)*.58
	var p := a.lerp(b,minf(1,sec/.48))+offset+UP*(sin(t*PI)*.93)
	p = p.lerp(_ground(b+offset,.15),smoothstep(.77,1,t))
	var axis := UP.rotated(view.z,t*TAU+c.i*.71)
	var edge := axis.cross(view.z)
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
	_cue(Layer.AREA,_beam,age,{"a":a,"b":b,"tone":tone,"width":width,"id":s.get("id",0),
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
			_rod(prev,p,.23,Color("27715a"))
			_rod(prev+view.z*.103,p+view.z*.103,.093,VENOM)
			prev = p
		for p: Vector3 in [a,b]:
			_ring(p,.52,VENOM,UP,1.96)
			_rod(p,p-offset,.136,Color("27715a"))
		_orb(b,.35,Color("27715a"))
		for i: int in [-1,1]: _orb(b+view.x*.11*i+UP*.11+view.z*.13,.097,GOLD)
	elif c.id == 28 and c.alternate:
		_rod(a,b,maxf(.056,w),VENOM)
		for p: Vector3 in [a,b]: _vial(p+UP*.19,UP,.24)
	elif c.id == 58:
		w *= 1.0+.31*int(c.shot.get("beam_step",0))
		# Three beats. The two arcs of Odin's eye open around the pupil.
		_rod(a,b,w*1.72,Color(GOLD,.36),Shape.FAINT)
		_rod(a,b,w*.61,PEARL)
		_streak(a,b,1.58+2*w,GOLD,.83*(1.0-t))
		var eye := b+UP*2.7
		var span := 1.08*(1.0-smoothstep(.71,1,t))
		for signum in [-1,1]:
			var edge := eye-view.x*span
			for i in range(1,7):
				var u := i/6.0
				var next: Vector3 = eye+span*(view.x*(2*u-1)+view.y*signum*sin(PI*u)*.53)
				_streak(edge,next,.41,GOLD)
				_rod(edge,next,.086*span,GOLD)
				edge = next
		_ring(eye,.41*span,Color(PEARL,span),view.z,1.48)
		_wave(b-UP*.83,.63+1.35*t,GOLD,.94*(1.0-t))
		_halo(b,2.6,GOLD,.65)
	else:
		if c.id == 19 and absf(a.y-b.y)<.5:
			a += UP*1.16
			b += UP*1.16
			var coil: Vector3 = c.shot.get("muzzle",a)
			_arc(coil,a,.12*(1.0-t),ICE,sec)
			_streak(coil,a,.79,ARC_BLUE,.91*(1.0-t))
			for p: Vector3 in [a,b]:
				_wave(p-UP*1.95,.36+.97*t,ICE,.92*(1.0-t))
				_arc(p,p-UP*1.05,w,ICE,sec)
				_halo(p,1.82,ICE,.57)
		_arc(a,b,minf(w,.17),tone,sec)
		_rod(a,b,w*2.66,Color(tone,.19),Shape.FAINT)
		_streak(a,b,w*7.1,tone,.69*(1.0-t))
		_halo(b,1.49,tone,.68*(1.0-t))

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
			_wave(p+UP*.06,radius*(1.0-.17*fmod(sec/.6,1)),GOLD,.77*k)
			_ring(p+UP*.06,radius*.85,Color(GOLD,k))
			for i in 12:
				var ray := _dir(TAU*i/12)
				_rod(p+ray*radius*.86,p+ray*radius*.97,.087,GOLD)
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
				_rod(p+v+UP*.07,p+v+Vector3(.54,.07,-.24),.041,PEARL)
		36,22,35:
			if c.id != 36: fill = Color("5b2b26",.65*k)
			# A meteor battery can leave three burning areas per catapult.
			# Keep every boundary. Thin only the flames inside dense fields.
			for i in (4 if crowded else 9):
				var point := p+_dir(i*2.4)*radius*(.37+(i%3)*.26)
				if c.id == 36:
					var v := fmod(.24*i+sec*.92,1.0)
					_orb(point+UP*(.13+v*.69),.23*(1-v),VENOM)
					_mist(point+UP*v*.42,.97,VENOM,.64*k*(1-v))
				else:
					_fire(point,UP,.54+.23*sin(i+sec*8),sec)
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

func _gate(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var grow := sin(t*PI)
	for i in 5:
		var tone := Color.from_hsv(.03+i*.15,.71,1,.84)
		_ring(p,(1.03+.132*i)*grow,tone,view.z,2.3)
	_halo(p,4.35*grow,MAGIC,.68)

func _vortex(c: Dictionary,t: float,sec: float) -> void:
	_cyclone(Vector3(c.p).lerp(c.b,smoothstep(.11,1,t)),.89,sec)

func gravity(at: Vector2,radius: float,tone: Color,s: Dictionary={}) -> void:
	if not visible_fx: return
	_cue(Layer.AREA,_gravity,1.0 if s.get("id",59) == 45 else .75,{"p":_at(at,.86),"r":radius,"tone":tone,"id":s.get("id",59)})

func _gravity(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var k := 1.0-smoothstep(.78,1,t)
	var radius := float(c.r)
	var plane := view.z.rotated(view.x,1.24).rotated(view.z,-.31)
	var violet := Color("913bff")
	_mist(p,5.4*k,Color("120934"),.92)
	_orb(p,1.64*k,Color("0c0622"))
	_wave(p,.98*k,MAGIC,.98,view.z)
	_ring(p,.85*k,PEARL,view.z,1.61)
	_ring(p,1.62*k,violet,plane,2.1)
	_wave(p,1.78*k,MAGIC,.93*k,plane)
	if c.id == 45: _helmet(p+UP*.49,view.x)
	# Tangent streaks curl toward the singularity, then disappear behind it.
	var arms := 2 if crowded else 3
	for i in arms:
		var prev := p
		for j in range(1,10):
			var u := j/9.0
			var axis := _dir(sec*7.2+i*TAU/arms-u*3.9)
			var v := p+axis*radius*k*u+UP*(.34*sin(u*4.3)-.45*u)
			_streak(prev,v,.58*(1.0-.66*u),MAGIC if i%2 else violet,k*(1.0-u*.74))
			if j%3 == 2:
				_rod(prev,v,.086*k,PEARL if i%2 else MAGIC,Shape.CONE)
				_draw_part(Shape.BLOCK,v+UP*.34,ONE*.18*k,INK,Basis(axis,sec*6))
			prev = v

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

func mushroom(at: Vector2,radius: float,tone: Color,s: Dictionary={}) -> void:
	if not visible_fx: return
	burst(at,radius,MAGIC,true,s)
	var p := _at(at,.18)
	_cue(Layer.AREA,_mushroom,1.33,{"p":p,"b":s.get("muzzle",p+UP*2.41)})

func _mushroom(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var k := smoothstep(0,.29,t)*(1.0-smoothstep(.57,1,t))
	var cap := p+UP*k*3.71
	_rod(p,cap,1.25*k,Color("b658e5"))
	_streak(p,cap,2.42*k,Color("ff7ec2"),.92)
	_wave(p,4.1*(1.0-pow(1-t,4)),MAGIC,.98*(1.0-t))
	_wave(cap,2.91*k,PEARL,.86*k)
	_halo(cap,5.85*k,Color("ff67ca"),.8*k)
	_ring(p+UP*1.83*k,1.38*k,PEARL,UP,3.1)
	for i in 10:
		var ray := _dir(i*TAU/10)
		var point := cap+ray*(1.25+.17*sin(i*3.11+t*7))*k
		var plume := Vector3(1.64,1.46+.33*sin(i*2.86+t*5),1.64)*k
		_draw_part(Shape.POOL,point,plume,Color("ce56efd8"))
		_mist(point+UP*.39,1.95*k,Color("ffb1e7"),.92*k)
		_streak(p+ray*.39,point,.41*k,PEARL,.7*k)
	_draw_part(Shape.ORB,cap+UP*k*.55,Vector3(3.2,1.82,3.2)*k,Color("ecabff"))
	_helmet(p.lerp(c.b,t)+UP*6.4*sin(t*PI),view.x)
