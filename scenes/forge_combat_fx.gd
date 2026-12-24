extends "res://scenes/forge_fx_lines.gd"
## Public VFX entry points for the forge. The siege owns every collision, HP
## and expiry decision. Effects read strike records without modifying them.

func cast(s: Dictionary,muzzle: Vector3) -> void:
	if not visible_fx: return
	var tone: Color = s.tone
	if s.id in [22,35,57,63,65]: tone = GOLD
	if s.id == 60: tone = Color("ffe585")
	_cue(Layer.DEBRIS,_flash,.23,{"p":muzzle,"tone":tone,"id":s.id,"target":_at(s.aim,.91)})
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

func _flash(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var k := 1.0-t
	_halo(p,2.38*k,c.tone,.65)
	if c.id in [19,48]:
		_arc(p,c.target,.098*k,c.tone,sec)
	if c.id in [12,13,14,15,26,29,39,40,50,53]:
		var dir := p.direction_to(c.target)
		_rod(p,p+dir*.84*k,.48*k,GOLD,Shape.CONE)
		if not dir.is_zero_approx(): _ring(p,.32+.24*t,Color(c.tone,k),dir)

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
	if mode == "direct":
		var foe := victims[0]
		var point := _at(foe.at,.87+float(foe.get("lift",0)))
		_cue(Layer.DEBRIS,_flash,.16,{"p":point,"tone":s.tone,"id":0,"target":point})
	if s.id == 61 and mode == "hammer":
		for i in mini(victims.size(),4):
			var a := _at(victims[i].at,1.04)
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
		_rod(a,b,w*1.72,Color(GOLD,.47),Shape.FAINT)
		_rod(a,b,w*.61,PEARL)
		_ring(a,.82,GOLD,UP,2.3)
		_halo(b,2.6,GOLD,.48)
	else:
		if c.id == 19 and absf(a.y-b.y)<.5:
			a += UP*1.16
			b += UP*1.16
			for p: Vector3 in [a,b]:
				_arc(p,p-UP*1.05,w,ICE,sec)
				_halo(p,1.82,ICE,.57)
		_arc(a,b,minf(w,.17),tone,sec)
		_rod(a,b,w*2.66,Color(tone,.19),Shape.FAINT)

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
			_ring(p+UP*.06,radius*.85,Color(GOLD,k))
			for i in 12:
				var ray := _dir(TAU*i/12)
				_rod(p+ray*radius*.86,p+ray*radius*.97,.087,GOLD)
			_rod(p,p+_dir(sec*1.1)*radius*.76,.084,PEARL)
			_rod(p,p+_dir(sec*.2+2.35)*radius*.47,.11,GOLD)
		52:
			fill = Color("79dfff65")
			for i in 7:
				var v := _dir(2.4*i)*radius*(.21+.18*(i%4))
				_rod(p+v+UP*.07,p+v+Vector3(.54,.07,-.24),.041,PEARL)
		36,22,35:
			if c.id != 36: fill = Color("5b2b26a6")
			for i in 9:
				var point := p+_dir(i*2.4)*radius*(.37+(i%3)*.26)
				if c.id == 36:
					var v := fmod(.24*i+sec*.92,1.0)
					_orb(point+UP*(.13+v*.69),.23*(1-v),VENOM)
				else:
					_fire(point,UP,.54+.23*sin(i+sec*8),sec)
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
	if id in [12,15,21,25,57,62]: tone = GOLD
	if id in [51,52,53,54,55,56,61]: tone = ICE
	_cue(Layer.DEBRIS,_burst,.62 if major else .38,{"p":_at(at,.18),"r":maxf(.61,radius),
		"tone":tone,"major":major,"id":id,"mode":s.get("mode",""),"stamp":s.has("stun")})

func _gate(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var grow := sin(t*PI)
	for i in 5:
		var tone := Color.from_hsv(.03+i*.15,.71,1,.84)
		_ring(p,(1.03+.132*i)*grow,tone,view.z,2.3)
	_halo(p,4.35*grow,MAGIC,.68)

func _vortex(c: Dictionary,t: float,sec: float) -> void:
	_cyclone(Vector3(c.p).lerp(c.b,smoothstep(.11,1,t)),.89,sec)

func _burst(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var tone: Color = c.tone
	var r := float(c.r)
	var major := bool(c.major)
	var fade := 1.0-t*t
	var width := r*(.24+.76*(1-(1-t)*(1-t)))
	_halo(p+UP*.57,minf(r,3.8)*1.21,tone,.62*fade)
	if r > .82: _ring(p,width,Color(tone,.72*fade),UP,1.7)
	if c.id == 37 and c.stamp:
		_draw_part(Shape.POOL,p,Vector3(width*1.52,.13,width*1.52),Color(INK,.45*fade))
		_ring(p+UP*.13,width*.59,Color(INK,fade),UP,4.0)
		return
	var n := 6 if crowded else 18 if major else 8
	if c.id == 57: n = 22
	for i in n:
		var ray := _dir(TAU*i/n+.19)
		var dist := width*(1.0 if c.id == 57 else .45+.24*(i%3))
		var h := sin(t*PI)*(.6+.39*(i%4))+.09
		if c.id == 50: h *= 1.86
		var point := p+ray*dist+UP*h
		var ink := tone if i%2 else PEARL
		if c.id in [21,25,37]:
			_draw_part(Shape.BLOCK,point,Vector3(.21,.31,.22)*fade,Color("604037"),Basis(ray,t*TAU))
		elif c.id == 57:
			var surface := p+ray*dist
			var splash := point+ray*(.32+.25*sin(i*1.83))
			_rod(surface,splash,.42*fade,EMBER if i%2 else GOLD,Shape.CONE)
			_orb(splash+ray*.15,.15*fade,GOLD)
			_draw_part(Shape.POOL,surface,Vector3(1.73,.19,1.73)*fade,Color("ff5216ab"))
			if i%2 and not crowded: _halo(surface,1.96,EMBER,.52*fade)
		elif c.id in [8,28,40]:
			_orb(point,.24*fade,VENOM)
		elif c.id == 49:
			_rod(p,p+ray*width+UP*.37,.22*fade,Color("996735"),Shape.CONE)
		else:
			var tail := point-(ray+UP*(1-t*2))*(.53 if major else .32)
			_rod(point,tail,.176*fade,ink,Shape.CONE)
			if c.id == 50: _orb(point,.21*fade,tone)

func gravity(at: Vector2,radius: float,tone: Color,s: Dictionary={}) -> void:
	if not visible_fx: return
	_cue(Layer.AREA,_gravity,1.0 if s.get("id",59) == 45 else .75,{"p":_at(at,.86),"r":radius,"tone":tone,"id":s.get("id",59)})

func _gravity(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var k := 1.0-smoothstep(.78,1,t)
	_orb(p,1.52*k,Color("181127"))
	_ring(p,1.17*k,MAGIC,UP.rotated(view.x,.58),2.61)
	_ring(p,.87*k,PEARL,view.z,1.61)
	if c.id == 45: _helmet(p+UP*.49,view.x)
	for i in 12:
		var u := fmod(sec*1.9+i*.23,1.0)
		var axis := _dir(sec*8.6+PI*(i%2)+i*.19)
		var v := p+axis*(1-u)*float(c.r)+UP*(u-.56)
		_rod(v,v+axis.cross(UP)*.45,.14*k,MAGIC,Shape.CONE)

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
	_ring(p+UP*1.83*k,1.38*k,PEARL,UP,3.1)
	for i in 10:
		var point := cap+_dir(i*TAU/10)*1.25*k
		_draw_part(Shape.POOL,point,Vector3(1.82,1.42,1.82)*k,Color("d36ffed8"))
	_draw_part(Shape.ORB,cap+UP*k*.55,Vector3(3.2,1.82,3.2)*k,Color("ecabff"))
	_helmet(p.lerp(c.b,t)+UP*6.4*sin(t*PI),view.x)
