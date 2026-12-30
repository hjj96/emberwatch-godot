extends "res://scenes/forge_fx_magic.gd"
## Draw on the siege clock. Except for the two detachable figures all the
## ammunition, tethers and contact sparks use the existing shared batches.
const MYTHIC = preload("res://scenes/forge_motion.gd")
const RESONANT = preload("res://scenes/forge_resonance.gd")

func projectile(a: Vector3,b: Vector3,age: float,delay: float,tone: Color,radius: float,arc: float,s: Dictionary={}) -> void:
	if s.get("id",0)<66:
		super.projectile(a,b,age,delay,tone,radius,arc,s)
		return
	if not visible_fx: return
	var clip := {"a":a,"b":b,"arc":arc,"r":radius,"tone":tone,"id":s.id,"shot":s,"phase":delay*15.0}
	if s.id>=94: _figure(clip)
	_cue(Layer.FLIGHT,_resonant_flight,age,clip,delay)

func _figure(clip: Dictionary) -> void:
	var row: Dictionary = combat.g.build.records.get(clip.shot.source,{})
	if not is_instance_valid(row.get("node")): return
	var names := ["Whale"] if clip.id==94 else ["Phoenix","Wing","Twin"]
	var model := Node3D.new()
	for part: String in names:
		var original := row.node.find_child(part,true,false) as MeshInstance3D
		if not original:
			model.free()
			return
		var copy := MeshInstance3D.new()
		copy.mesh = original.mesh
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(copy)
	model.hide()
	add_child(model)
	clip.model = model

func _soar(c: Dictionary,p: Vector3,d: Vector3,size: float,bank: float,sec: float) -> void:
	if not c.has("model"):
		_orb(p,size,c.tone)
		return
	var model: Node3D = c.model
	var axes := Basis.looking_at(d if absf(d.dot(UP))<.998 else Vector3.FORWARD,UP)
	var center := Vector3(0,2.59,0) if c.id==94 else Vector3(0,2.5,0)
	axes *= Basis(Vector3.RIGHT,bank)
	if c.id==94:
		axes *= Basis(UP,atan2(.93,.37))
	else:
		var wings := MYTHIC.phoenix_wings(sin(sec*16.)*.68)
		for i in 2: model.get_child(i+1).transform = wings[i]
	axes = axes.scaled_local(ONE*size*_shot_scale)
	model.global_transform = Transform3D(axes,p-axes*center)
	model.show()
	_halo(p,2.6*size,c.tone,.54)

func _saw(p: Vector3,r: float,tone: Color,angle: float,normal := UP,teeth := 8) -> void:
	var radial := normal.cross(view.z).normalized()
	if radial.is_zero_approx(): radial = Vector3.RIGHT
	_ring(p,r*.74,tone,normal,2.2)
	_rod(p-normal*.065,p+normal*.065,r*1.26,INK,Shape.METAL)
	_orb(p,r*.58,PEARL)
	for i in (4 if crowded else teeth):
		var ray := radial.rotated(normal,angle+i*TAU/(4 if crowded else teeth))
		_rod(p+ray*.5*r,p+ray.rotated(normal,.36)*r*1.24,.39*r,tone if i%2 else PEARL,Shape.CONE)

func _resonant_flight(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b := _destination(c)
	var d := a.direction_to(b)
	if d.is_zero_approx(): d = Vector3.FORWARD
	var side := d.cross(UP).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	var bend := 4*t*(1.-t)
	var p := a.lerp(b,t)+UP*float(c.arc)*bend
	var tone: Color = c.tone
	var spin := sec*24.
	_flight_trail(c,b,p,side,t,sec)
	_begin_round(p,c.shot)
	match c.id:
		66,69,75:
			var normal := side if c.id==69 else UP.rotated(d,.38)
			_saw(p,.72 if c.id==69 else .55,tone,spin,normal,5 if c.id==75 else 8)
		67:
			var center := _ground(a,.24)
			var radius := center.distance_to(_ground(b,.24))*t
			_shot_scale=1.0
			_wave(center,radius,tone,.8)
			_begin_round(p,c.shot)
			_wave(p,.32+t*.58,PEARL,.88,d)
			_ring(p,.42+t*.58,tone,d,1.9)
		79,91:
			for i in 2:
				var skin := p+UP*(i-.5)*.51
				_ring(skin,.54,tone,d.rotated(side,sec*8.))
			_orb(p,.72,tone)
			_wave(p,.81,PEARL,.77,d)
		68,87:
			var tip: Vector3 = p+d*.67
			_shot_scale=1.0
			_rod(a,p,.056 if c.id==68 else .11,GOLD,Shape.METAL)
			_begin_round(p,c.shot)
			_rod(p-d*.66,tip,.16,PEARL)
			_ring(p-d*.54,.22,tone,d)
			for signum in [-1,1]:
				var end: Vector3 = p+side*signum*.48
				_rod(tip,end,.22,tone,Shape.CONE)
				if c.id==87: _rod(end,end-d*.36,.22,PEARL,Shape.CONE)
		70,90:
			var r := .68 if c.id==70 else 1.04
			_orb(p,r,INK)
			_ring(p,r*.49,tone,d,2.)
			for i in 8:
				var ray := side.rotated(d,spin+i*TAU/8)
				_rod(p+ray*r*.3,p+ray*r*.87,r*.24,tone,Shape.CONE)
		71,88:
			_orb(p,.54,VENOM)
			_orb(p+view.z*.26,.25,INK)
			for k in [-1,1]:
				var jaw: Vector3 = p+UP*k*(.28+bend*.31)
				_rod(p-d*.49,jaw,.25,tone)
				_rod(jaw,p+d*.57+UP*k*bend*.23,.24,PEARL,Shape.CONE)
		72:
			for i in 9:
				var angle := (i-4.)*.35+spin
				var v := _dir(angle)
				_rod(p+v*.54,p+v.rotated(UP,.36)*.54,.08+.17*sin(i*PI/8.),tone)
		73,81,82,83,85:
			var n := 4 if c.id==85 else 3 if c.id==82 else 5
			for i in n:
				var ray := side.rotated(d,i*TAU/n+spin*.32)
				var head := p+ray*bend*.52
				_rod(head-d*.52,head+d*.21,.33,tone,Shape.GEM)
				_orb(head,.19,PEARL)
		74,76,84,89,92:
			for i in (3 if c.id==89 else 2):
				var offset := i*2.-1. if c.id!=89 else i-1.
				var tip: Vector3 = p+side*offset*bend*(1.16 if c.id==76 else .69)
				if c.id==76: _saw(tip,.43,tone,spin*(1 if i else -1))
				elif c.id in [84,74]:
					_shot_scale=1.0
					_arc(a,tip,.072,tone,sec)
					_begin_round(p,c.shot)
					_orb(tip,.26,PEARL)
				else:
					_rod(tip-d*.69,tip+d*.69,.18,tone,Shape.GEM)
					_rod(tip+d*.4,tip+d*.96,.34,PEARL,Shape.CONE)
		78,80,93:
			var n := 3 if c.id==78 else 6 if c.id==80 else 7
			for i in n:
				var offset := float(i)/(n-1)-.5
				var end: Vector3 = p+side*offset*(.45+t*3.)
				_streak(end-d*1.36,end,.116,tone)
				_orb(end,.19 if c.id==80 else .13,PEARL)
			if c.id!=80: _rod(p-side*t*1.7,p+side*t*1.7,.04,tone)
		94,95: _soar(c,p,d,.88+bend*.76,(.5-t)*1.5,sec)
		_:
			# The bell's pressure front and the smaller trailing harmonics.
			for i in 3:
				var q := p-d*i*.44
				var r := (.42+t*.62)*(1.-i*.22)
				_wave(q,r,tone,.92,d)
				_ring(q,r,tone,d,1.3)
			_orb(p,.4,PEARL)

	if c.id>=87: _herald(c.id,p,d,side,tone,bend,sec)

# Keep the payload centred on the collision path. These small moving details
# use the projectile's own scale and are dropped in a dense volley.
func _herald(id: int,p: Vector3,d: Vector3,side: Vector3,tone: Color,bend: float,sec: float) -> void:
	if crowded: return
	match id:
		87:
			for j in 5:
				_ring(p-d*(.65+j*.28),.18,PEARL,side if j%2 else UP,1.8)
			_arc(p-side*.55,p+side*.55,.075,tone,sec)
		88:
			_iris(p,.72,tone)
		89:
			for i in range(-1,2):
				_star_tip(p+side*i*.69*bend+d*.85,.43,tone,sec*6.)
		90:
			for k in [-1.,1.]:
				_ring(p,.87,tone,d.rotated(side,k*.72+sec*9.),2.4)
				_streak(p+side*k*.53,p-d*2.5+UP*k*.81,.33,tone)
		91:
			for k in [-1.,1.]:
				_rod(p+side*k*.32,p+side*k*.84-d*1.44+UP*.46,.64,EMBER,Shape.FLAME_JET)
		92:
			for k in [-1.,1.]:
				var hilt: Vector3 = p+side*k*.69*bend
				_rod(hilt-d*.42,hilt+d*1.34,.41,tone,Shape.CRYSTAL)
				_rod(hilt-side*.51,hilt+side*.51,.13,GOLD)
		93:
			for i in range(-3,4):
				var root := p+side*i*.42
				_streak(root,root-d*(2.1-.38*absi(i))+UP*absf(i)*.14,.24,tone)
		94,95:
			for k in [-1.,1.]:
				var root: Vector3 = p+side*k*bend*.86
				var tip: Vector3 = root-d*1.72+side*k*bend*.62
				if id==94:
					_streak(root,tip,.44,tone)
					_orb(tip,.24,PEARL)
					_wave(tip,.32,tone,.75,d)
				else:
					_rod(root,tip,.55,EMBER,Shape.FLAME_JET)
					_streak(root,tip-d*.8,.22,GOLD)

func _iris(p: Vector3,size: float,tone: Color) -> void:
	_orb(p,size,INK)
	_ring(p+view.z*size*.36,size*.38,tone,view.z,2.8)
	_rod(p+(view.z-view.y*.69)*size*.5,p+(view.z+view.y*.69)*size*.5,size*.2,tone,Shape.CONE)
	_orb(p+(view.z+view.x*.28+view.y*.24)*size*.5,size*.17,PEARL)

func _star_tip(p: Vector3,size: float,tone: Color,angle: float) -> void:
	_halo(p,size*2.8,tone,.68)
	for j in 4:
		var ray := view.y.rotated(view.z,angle+j*PI*.5)
		_rod(p,p+ray*size*(.7 if j%2 else 1.),size*.26,PEARL,Shape.CONE)

func resonance_contact(s: Dictionary,foe: Dictionary) -> void:
	if clips[Layer.DEBRIS].size()>=BUDGET[Layer.DEBRIS]: return
	_cue(Layer.DEBRIS,_resonant_spark,.27,{"p":combat.battle.arcade_volley.aim_point(foe,.85),
		"tone":s.tone,"id":s.id})

func _resonant_spark(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	SPRAY.flash(self,p,c.tone,sec,.77)
	if not crowded:
		if c.id in [74,84,87,90,94]: SPRAY.discharge(self,p,c.tone,.76,sec)
		if c.id in [71,81,88]: SPRAY.venom(self,p,_ground(p,.11),c.tone,.67,t)
	_halo(p,1.56,c.tone,.87*(1.-t))
	_orb(p,.42*(1.-t),PEARL)
	for i in (2 if crowded else 5):
		var d := _dir(i*2.4)+UP*(.34+.5*(i%2))
		_streak(p+d*t*.41,p+d*(.5+.61*t),.15*(1.-t),c.tone)

func resonance_area(s: Dictionary) -> void:
	if marks and not s.pack.is_empty():
		var point:Vector3=s.get("air_contact",_at(s.aim,.18))
		marks.deposit(point,imprint(s.id),s.radius,s.id>=86)
	var targets: Array[Vector3] = []
	for foe: Dictionary in s.pack:
		targets.append(combat.battle.arcade_volley.aim_point(foe,.78) if foe.hp>0 else _at(foe.at,.78))
	var clip := {"p":_at(s.aim,.18),"tone":s.tone,"r":s.radius,"shot":s,"id":s.id,
		"targets":targets,"step":s.step,"d":Vector3(s.direction.x,0,s.direction.y)}
	var life := .42
	match s.id:
		66,68,74: life = .34 if s.step==0 else .19
		69: life = .29
		70: life = .19 if s.step<3 else .51
		72,75: life = .12
		73: life = .89
		79,81,84,85: life = 1.54
		86: life = 3.
		87: life = 1.4 if s.step==0 else .31
		93: life = 1.6
		94,95:
			life = MYTHIC.WHALE_DIVE if s.id==94 else MYTHIC.PHOENIX_BURST
			if s.id==94 and s.step==0 or s.id==95 and s.step==1: _figure(clip)
	_cue(Layer.AREA,_resonant_area,life,clip)

func _resonant_area(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var d: Vector3 = c.d
	var side := d.cross(UP)
	var r: float = c.r
	var tone: Color = c.tone
	var targets: Array = c.targets
	var q: Vector3 = p+UP*.6 if c.id==95 and c.step==1 else targets[0]
	var s: Dictionary = c.shot
	var fade := 1.-t
	var u := 1.-fade*fade
	var ink := Color(tone,fade)
	var step: int = c.step
	var flash := 1.-smoothstep(.0,.32,sec)
	# Only the wide, explosive impacts. Single-target arcs, tethers and
	# lingering fields also have a targeting radius but no such blast.
	if c.id in [87,88,89,91,94,95]: _begin_blast(r)
	if flash>0.:
		_illuminate(LightSlot.IMPACT,q,tone,flash*(3.1 if c.id>=87 else 1.8),r+1.6)
		_halo(q,2.4,tone,.62*flash)
	match c.id:
		66,68,74:
			if step==0:
				if c.id==74:
					for point: Vector3 in targets:
						_ring(point,.4,tone,d)
						for i in 4:
							var tip: Vector3 = q.lerp(point+_dir(i*1.57)*1.12,sin(PI*t))
							_rod(tip-d*.25,tip+d*.21,.19,tone,Shape.GEM)
							if i==0: _arc(q,tip,.05,ICE,sec)
				else:
					var tip: Vector3 = q.lerp(s.muzzle,t*t)+d*1.32*sin(TAU*t)*fade
					if c.id==68:
						_rod(s.muzzle,tip,.075,GOLD)
						_rod(tip-d*.6,tip+d*.6,.38,tone,Shape.CONE)
					else: _saw(tip,.51,tone,-27.*sec)
					_streak(tip,tip+d*1.35,.27,tone)
			else: _wave(q,.34+u,tone,fade,view.z)
		67:
			var center := _at(s.origin,.24)
			var reach := center.distance_to(p)
			_wave(center,reach+u*.44,tone,fade)
			_wave(q,r*u,PEARL,fade,d)
			if reach>=s.range*.85: _runes(p,r,tone,fade,sec*2.)
		69:
			_saw(p+UP*.34,1.15+.22*step,tone,sec*22.)
			_wave(p,r*u,tone,fade)
		70:
			if step==3:
				_wave(q,r*u,PEARL,fade)
				_mist(q+UP*t,3.*u,tone,fade)
			for i in 8:
				var ray := _dir(i*PI*.25+step+sec*7.)
				_rod(q+ray*u*.44,q+ray*(.49+u*r),.21*fade,tone,Shape.CONE)
		71,88:
			var n := 6 if c.id==71 else 10
			for i in n:
				var ray := _dir(i*TAU/n)
				var reach := r*(fade if step else u)
				var end: Vector3 = p+ray*reach+UP*.18
				if c.id==88 and not crowded:
					var knee := p+ray*reach*.63+ray.cross(UP)*.44+UP*.37
					_rod(p,knee,.27,Color("42852d"))
					_rod(knee,end,.21,tone)
					_rod(knee,knee+(UP-ray)*sin(PI*t)*.88,.28,GOLD,Shape.CONE)
				else: _rod(p,end,.11,tone)
				_rod(end,end+(UP-ray*.38)*sin(PI*t)*1.69,.34,tone,Shape.CONE)
			if c.id==71:
				for point: Vector3 in targets: _orb(q.lerp(point,u),.27*fade,VENOM)
			else:
				var eye := q+UP*(.65+2.*sin(PI*t))
				_iris(eye,1.36*sin(PI*t),tone)
				_streak(eye,q,.38,tone,.9)
				_wave(p,r*(fade if step else u),tone,.76*fade)
		72,75:
			var a: Vector3 = targets[step]
			var b: Vector3 = targets[mini(step+1,targets.size()-1)]
			var edge := a.lerp(b,t)+side*sin(PI*t)*(.83 if step%2==0 else -.83)
			_streak(a,edge,.24,tone)
			if c.id==75: _saw(edge,.62,tone,t*TAU,UP,5)
			else: _wave(edge,.74,tone,fade,view.z)
		73,79,81,83,91:
			var base := p
			if c.id==91 and step<2: base+=side*(-1 if step else 1)*r*.58
			if c.id==91:
				var scale := r if step>=2 else r*.53
				_wave(base,scale*u,tone,fade)
				for i in (4 if crowded else 9):
					var ray := _dir(TAU*i/(4 if crowded else 9))
					var edge := base+ray*scale*u
					var height := (1.7+.48*cos(i*4.2))*sin(PI*t)
					_rod(edge,edge+(UP+ray*.47)*height,.71*fade,GOLD,Shape.FLAME_JET)
					_streak(base,edge,.19,EMBER,fade)
			elif c.id==79:
				_wave(p,r*fmod(t*3.,1.),tone,fade)
				_runes(p,r*.72,tone,fade,sec)
			else:
				for i in (5 if crowded else 10):
					var ray := _dir((i-5)*.24+atan2(d.z,d.x)) if c.id==73 else _dir(i*2.4)
					var tip: Vector3 = base+ray*r*(.2+.22*(i%4))*u
					if c.id==81:
						_mist(tip+UP*t*1.5,1.24,VENOM,fade)
						_orb(tip+UP*t,.26*fade,tone)
					else:
						var head := tip+UP*(fade*2.7 if c.id==83 else (1.+i%3)*sin(PI*t))
						_streak(tip,head,.34,tone,fade)
						_orb(head,.29*fade,GOLD)
		76:
			for k in [-1,1]:
				var blade: Vector3 = q+side*k*(fade*1.58 if step==0 else .7*u)
				_saw(blade,.58,tone,k*sec*29.)
		77:
			if s.wall.is_finite() and step==0:
				var wall := _at(s.wall,1.)
				_wave(q.lerp(wall,t),.82,tone,1.,q.direction_to(wall))
			_wave(p,r*u,tone,fade)
			_wave(q,r*u*.7,PEARL,fade,d)
		78,84,93,95:
			if c.id==84:
				for k in [-1,1]: _arc(q-side*r+d*k*fade,q+side*r+d*k*fade,.095,ICE,sec)
			elif c.id==78:
				var left := q-side*r
				var right := q+side*r
				var knot := q+d*sin(sec*39.)*fade
				_streak(left,knot,.16,tone,fade)
				_streak(knot,right,.16,tone,fade)
			else:
				if c.id==93 or step==0:
					for i in range(1,targets.size(),2):
						var a: Vector3 = targets[i-1]
						var b: Vector3 = targets[i]
						var knot := a.lerp(b,.5)+UP*(1.8+.23*sin(sec*24.))*fade
						for end:Vector3 in [a,b]:
							_streak(end,knot,.19,tone,fade)
							_ring(end,.45,ink)
						_orb(knot,.28*fade,PEARL)
				if c.id==93:
					# A fan of golden strings, plucked from the two outermost
					# notes towards the centre. The links linger after the fan.
					var pulse := 1.-smoothstep(.3,.95,sec)
					var n := 4 if crowded else 9
					for j in n:
						var v := j*2./(n-1)-1.
						var tip := q+d.rotated(UP,v*1.27)*r+UP*(.45+1.32*v*v)
						var start := q-d*r*.65
						_streak(start,tip,.18,tone,pulse)
						var bead := tip.lerp(start,clampf((sec-.1*(1.-absf(v)))*1.61,0.,1.))
						_orb(bead,.28*pulse,GOLD)
					_runes(p,r*u,tone,fade,sec)
				else:
					var feathers := 7 if crowded else 14
					for i in feathers:
						var ray := _dir(i*TAU/feathers+step*t*.65)
						var tip := p+ray*(r*u)+UP*sin(t*PI)*(1.36+.53*(i%2))
						var stem := tip-ray.rotated(UP,-.46)*1.32
						_rod(stem,tip,.37*fade,PEARL if i%2 else tone,Shape.CONE)
						_streak(p,tip,.27,tone,fade)
						if not crowded:
							_rod(stem,tip+UP*.39,.5*fade,GOLD,Shape.FLAME_JET)
							_streak(tip,tip+UP*(.6+.28*sin(i+sec*7.)),.15,GOLD,fade)
					if step:
						_soar(c,q+UP*u*3.,d,2.08*sin(PI*t),.4,sec)
						_wave(p,r*u,GOLD,fade)
						_runes(p,r*.75,tone,fade,sec)
						# Twin plumes rise around the new body on the second beat.
						for signum in [-1.,1.]:
							var root: Vector3 = p+view.x*signum*.44
							var wing: Vector3 = root+(view.x*signum*.85+UP)*(2.9*sin(PI*t))
							_rod(root,wing,1.12*fade,EMBER,Shape.FLAME_JET)
							_ribbon(root,wing,1.37,GOLD,.55*fade)
		80:
			for i in 6:
				var lane := q+side*(i-2.5)*r/3.
				_streak(lane-d*fade*2.,lane+d*u*2.,.15,tone,fade)
				_wave(lane,.36,tone,fade,d)
		82:
			for point: Vector3 in targets:
				var soul := point+UP*2.3*u
				_halo(soul,1.65,tone,fade)
				_orb(soul,.58*fade,tone)
				_streak(point,soul,.24,PEARL,fade)
		85:
			for i in range(s.step,4):
				var point: Vector3 = targets[i%targets.size()]
				var h := 2.8+float(i)*.27 if i>s.step else 2.8*clampf((s.next_drop-combat.battle.elapsed)/.26,0.,1.)
				var tip: Vector3 = point+UP*h
				_rod(tip,tip+UP*.81,.38,tone,Shape.GEM)
				_ring(tip,.26,PEARL)
		86:
			_ring(p,r,tone)
			_wave(p,r*fade,tone,.74)
			for i in targets.size():
				if s.crossed.has(i): continue
				_ring(targets[i]+UP*.74,.31,GOLD)
		87,94:
			if c.id==94:
				_wave(p,r*u,tone,fade)
				_wave(p+UP*.31,r*u*.74,PEARL,fade)
				_tidal_crest(p,r,u,t,tone,step)
				if step==0: _soar(c,q+d*(t*4.)+UP*sin(t*PI)*2.78,d,1.85*(1.-t*t),.75-1.6*t,sec)
				else:
					for point: Vector3 in targets: _arc(p,point+UP*.62,.09,tone,sec)
			for i in (3 if c.id==87 else 6):
				var end: Vector3 = p+d.rotated(UP,-i*TAU/(3 if c.id==87 else 6))*r
				_arc(p,end,(.1 if c.id==87 else .062)*fade,tone,sec)
				if c.id==87:
					var spark := p.lerp(end,fmod(2.*sec,1.))
					_orb(spark,.41*fade,PEARL)
					_wave(end,.74*u,tone,fade)
					if step: _arc(end+UP*4.*fade,end,.13*fade,tone,sec)
				if not crowded and not step:
					for j in 6:
						_ring(p.lerp(end,(j+.5)/6.),.19,Color(GOLD,fade),UP if j%2 else side)
		89:
			var pts := RESONANT.triangle(s)
			for i in 3:
				var a := _at(pts[i],.23)
				var b := _at(pts[(i+1)%3],.23)
				_streak(a,b,.18,tone,fade)
				_streak(a,a+UP*3.2*fade,.25,PEARL,fade)
				if not crowded: _star_tip(a+UP*.54,.91*fade,tone,sec*2.)
				if step==2:
					var crown := q+UP*3.3*fade
					_streak(crown,a,.29,tone,fade)
					_streak(q,a,.33,tone,fade)
					if i==0: _star_tip(crown,1.49*fade,tone,sec*2.)
			_runes(p,r*.5*u,tone,fade,0.)
		90:
			for point: Vector3 in targets:
				for k in [-1,1]:
					var tip: Vector3 = point+side*k*r*u
					_rod(tip-side*k*.96,tip,.39*fade,PEARL,Shape.CONE)
					_streak(point,tip,.28,tone,fade)
					if not crowded:
						_ring(tip,.39*fade,tone,side,2.3)
						_streak(tip,tip-UP*.54,.16,tone,fade)
		92:
			for point: Vector3 in targets:
				var ghost := point+d*(1 if step else -1)*1.36
				_mist(ghost+UP*.4,1.89,tone,fade)
				var ray := UP.rotated(d,PI*t)
				var blade := ghost+UP*.56
				var edge := blade+ray*2.3
				_rod(blade,edge,.41*fade,tone,Shape.CRYSTAL)
				_streak(ghost,point,.23,ICE,fade)
				if not crowded:
					_orb(ghost+UP*1.23,.51*fade,tone)
					_rod(ghost,ghost+UP*1.11,.88*fade,Color(tone,fade*.47),Shape.FAINT)
					_streak(edge,blade+ray.rotated(d,-.61)*2.3,.25,PEARL,fade)
		_: _wave(p,r*u,tone,fade)

# The bow wave reaches the visible damage radius while foam falls back in.
# Azimuthal sampling covers the whole ring even at the reduced crowd budget.
func _tidal_crest(p: Vector3,r: float,u: float,t: float,tone: Color,step: int) -> void:
	var n := 6 if crowded else 16
	var height := sin(PI*t)*(.86 if step==0 else 2.54)
	for i in n:
		var ray := _dir(TAU*i/n+.16*t)
		var foot := p+ray*(r*u*.77)
		var peak := p+ray*(r*u)+UP*height*(.65+.33*cos(4.3*i))
		_streak(foot,peak,.63,tone,1.-t)
		_orb(peak,.32*(1.-t),PEARL)
		if crowded: continue
		_rod(foot,peak,.67*(1.-t),Color(tone,.72*(1.-t)),Shape.FAINT)
		var spray := peak+(UP+ray*.28)*height*.44
		_streak(peak,spray,.18,PEARL,1.-t)
		_orb(spray,.14*(1.-t),tone)
