extends "res://scenes/forge_fx_launch.gd"
## Shared accents for the live rigs. No private clocks or
## per-particle nodes. Pausing the siege holds a complete frame in place.
const SPRAY = preload("res://scenes/impact_spray.gd")
const STANDARD := {"turret":1,"catapult":2,"cannon":3}
const FLAME := [7,11,15,17,22,25,27,32,35,37,41,47,57]
const TOXIC := [4,8,12,18,23,28,33,36,40,42,43,48,64]
const STORM := [6,10,14,19,31,39,46,61]
const FROST := [51,52,53,54,55,56,62]
const ARCANE := [5,9,13,20,30,34,38,44,45,59]
const BELLS := [3,12,13,14,15,26,27,29,39,40,41,42,47,48,53,60]
const DUST := Color("bd9166")

func _tint(id: int, fallback: Color) -> Color:
	if id in FLAME: return EMBER
	if id in STORM: return Color("57caff")
	if id in FROST: return Color("9ffff4")
	if id in TOXIC: return Color("98ee46")
	if id in ARCANE: return MAGIC
	if id in [58,60,63,65]: return GOLD
	return fallback

static func imprint(id: int) -> MARKS.Kind:
	if id in FLAME or id in [50,70,73,83,91,95]: return MARKS.Kind.FIRE
	if id in FROST or id in [75,85,92,93]: return MARKS.Kind.ICE
	if id in STORM or id in [74,84,87,90,94]: return MARKS.Kind.LIGHTNING
	if id in TOXIC or id in [71,81,88]: return MARKS.Kind.ACID
	if id in ARCANE or id in [65,72,76,82,89]: return MARKS.Kind.RIFT
	if id in [24,29,58,60,63,67,77,78,79,80,86]: return MARKS.Kind.RESONANCE
	return MARKS.Kind.STONE

func _standard_tone(kind: String,branch: String) -> Color:
	if branch == "control": return VENOM if kind == "catapult" else ICE
	if kind == "catapult": return Color("ffce91")
	return EMBER if branch == "power" or kind == "cannon" else GOLD

func standard_cast(a: Vector3,b: Vector3,kind: String,branch: String) -> void:
	if visible_fx: _release(a,b,STANDARD[kind],_standard_tone(kind,branch))

func standard_hit(p: Vector3,kind: String,branch: String,radius: float,covered: bool) -> void:
	if not visible_fx: return
	var tone := _standard_tone(kind,branch)
	var id: int = STANDARD[kind]
	if covered or id == 1:
		_contact(p,id if kind=="catapult" else 1,tone,.42 if covered else radius,false)
	else:
		var floor_hit := _ground(p,.14)
		_contact(p if p.y>floor_hit.y+.6 else floor_hit,id,tone,radius,true)

func _standard_rounds() -> bool:
	var volley: Node3D = combat.battle.arcade_volley
	var heavy: Node3D = combat.battle.heavy
	var total: int = volley.bolts.size()+heavy.in_flight.size()
	if total == 0: return false
	crowded = crowded or total >= 8
	for shot: Dictionary in volley.bolts:
		var p: Vector3 = shot.pos
		var d: Vector3 = shot.get("direction",p.direction_to(shot.goal))
		var k := 1.3 if shot.branch == "power" else 1.0
		var side := d.cross(UP).normalized()
		var tail := p-d*minf(4.4,.12+shot.life*shot.speed)
		SPRAY.tracer(self,p,tail,.78*k*float(shot.get("projectile_scale",1.0)),shot.tone)
		_begin_round(p,shot)
		_rod(p-d*.61*k,p,.37*k,PEARL,Shape.CONE)
		if not crowded:
			# Brass arrowhead, fletching and a double pressure wake.
			_rod(p-d*1.65*k,p-d*.45*k,.13*k,Color("824327"))
			_rod(p-d*1.46*k,p-d*.61*k,.058,shot.tone)
			for i in [-1,1]:
				var wing: Vector3 = side*i*k
				_rod(p-d*.29*k,p-d*.74*k+wing*.26,.16,shot.tone,Shape.CONE)
				_rod(p-d*1.32*k,p-d*1.78*k+wing*.28,.20,shot.tone,Shape.CONE)
				_streak(p-d*.29*k,tail+wing*.59,.26,shot.tone,.91)
			_halo(p,1.67*k,shot.tone,.74)
		_shot_scale=1.0
	for shot: Dictionary in heavy.in_flight:
		var p: Vector3 = shot.last
		_begin_round(p,shot)
		var stone: bool = shot.type == "catapult"
		var tone := _standard_tone(shot.type,shot.branch)
		var k := 1.3 if shot.branch == "power" else 1.0
		var u := clampf((last_frame-shot.start)/shot.duration,0,1)
		var arc := float(heavy.CONFIG[shot.type].arc)
		var axis := Vector3(shot.src).direction_to(shot.dst).cross(UP).normalized()
		if axis.is_zero_approx(): axis = Vector3.RIGHT
		var tangent: Vector3 = (shot.dst-shot.src+UP*PI*arc*cos(PI*u)).normalized()
		if stone:
			_rock(p,axis,-TAU*u,.51*k,tone,false,false)
			if not crowded:
				# The pressure front of the tumbling stone tilts with its arc.
				_wave(p-tangent*.18,.69*k,tone,.83,tangent)
				_halo(p,1.87*k,tone,.42)
		else:
			_illuminate(LightSlot.SPELL,p,tone,1.26*k,4.7)
			_draw_part(Shape.METAL,p,ONE*.76*k,INK)
			_ring(p,.39*k,tone,tangent,2.4)
			_orb(p+view.z*.32*k,.37*k,tone)
			_halo(p,2.96*k,tone,.78)
			_rod(p-tangent*.14,p-tangent*1.76*k,.67*k,tone,Shape.CONE)
			if not crowded:
				_wave(p-tangent*.49,.58*k,tone,.96,tangent)
				_rod(p-tangent*.43+view.z*.25,p-tangent*1.39*k+view.z*.19,.28*k,PEARL,Shape.CONE)
		_shot_scale=1.0
		var prev := p
		for i in (3 if crowded else 6):
			var t := maxf(0,u-(i+1)*(.067 if stone else .126))
			var back: Vector3 = shot.src.lerp(shot.dst,t)+UP*sin(t*PI)*arc
			var fade := 1.0-i/6.0
			_streak(back,prev,fade*k*(.68 if stone else 1.12),tone,fade*(.71 if stone else .94))
			if not crowded:
				var crumb := back+axis*.41*sin(i*2.7)+UP*.26*cos(i*4.3)
				if stone:
					_mist(crumb,1.35*fade,DUST,.77*fade)
					_draw_part(Shape.BLOCK,crumb,ONE*(.14+.09*(i%2))*fade,Color("77686b"),Basis(axis,u*6+i))
				else:
					_orb(crumb,.21*fade,GOLD)
					_streak(crumb,crumb-tangent*.57,.21,tone,fade)
					_mist(crumb+UP*.34,1.64*fade,INK,.72*fade)
			if t <= 0.0: break
			prev = back
	return true

func _release(p: Vector3,target: Vector3,id: int,tone: Color) -> void:
	var direction := p.direction_to(target)
	if id in [2,8,9,10,11,21,22,23,25,28,35,36,37,38,45,50,52,55,57,61]:
		direction = (direction+UP*1.4).normalized()
	if direction.is_zero_approx(): direction = UP
	_cue(Layer.DEBRIS,_flash,.41 if id in BELLS else .32,
		{"p":p,"d":direction,"tone":tone,"id":id,"target":target,"tier":_launch_tier(id)})

func _flash(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var d: Vector3 = c.d
	var tone: Color = c.tone
	var bell: bool = c.id in BELLS
	var k := 1.0-t
	var hot := k*k
	var axis := view.x if absf(d.y)>.98 else UP
	var across := d.cross(axis).normalized()
	var flash := 1.0-smoothstep(.04,.50,t)
	var crest: bool = c.tier>=3 and not crowded
	if crest: _launch_crest(c,t,across)
	_illuminate(LightSlot.MUZZLE,p,tone,2.1*hot,4.0)
	_halo(p,(4.7 if bell else 3.8)*k,tone,.94*k)
	if not crowded:
		_streak(p-view.y*flash,p+view.y*flash,.32,tone,flash)
		_streak(p-view.x*2.1*flash,p+view.x*2.1*flash,.74,tone,flash)
		_wave(p+d*(.27+t),.32+.92*(1.0-hot),tone,.84*hot,d)
	_streak(p-view.x*k,p+view.x*k,.35*hot,PEARL,.88*k)
	if c.id in [19,48]:
		_arc(p,c.target,.098*k,tone,sec)
	if c.id == 30:
		_wave(p,.79*sin(PI*t),MAGIC,1.0,d)
		_ring(p,.6*sin(PI*t),Color(PEARL,k),d,1.5)
	if bell:
		# Three expanding tongues surround a shorter white-hot core. Smoke
		# carries on above the muzzle after the flash has died out.
		_rod(p,p+d*2.16*flash,.95*hot,tone,Shape.CONE)
		_rod(p+view.z*.24,p+d*1.49*flash+view.z*.24,.62*hot,PEARL,Shape.CONE)
		_wave(p+d*(1.52*t),.31+.89*t,tone,.94*k,d)
		_mist(p+d*t*1.43+UP*t*.97,1.15+1.54*t,INK,.78*sin(PI*t))
		if not crowded:
			for i in 3:
				var ray := across.rotated(d,TAU*i/3+.26)
				_rod(p+d*.21,p+(d*1.28+ray*.78)*flash,.35*hot,tone,Shape.CONE)
				_mist(p+d*.75+ray*.91*t+UP*t,.68+t,tone,.46*sin(PI*t))
	else:
		_streak(p,p+d*2.45,.82,tone,flash)
		if not crowded and c.id in ARCANE:
			_sigil(p+d*.34,.93*(1.0-hot),tone,sec,k)
	for i in (3 if crowded else 4 if crest else 9):
		var ray := across.rotated(d,2.4*i)
		var v := d*(.86+.44*(i%3))+ray*(.49+.21*(i%4))
		var head := p+v*(.18+(1.0-hot)*(1.12 if bell else .78))-UP*.37*t*t
		_streak(head-v*(.12+.48*hot),head,.28*k,tone if i%2 else PEARL,k)
		if not crowded: _orb(head,.13*k,tone)

func _contact(p: Vector3,id: int,tone: Color,radius: float,major: bool,stamp := false) -> void:
	if marks: marks.deposit(p,imprint(id),radius,major)
	var life := 1.04 if id == 50 else .74 if major and id != 57 else .56 if radius>.82 else .34
	_cue(Layer.DEBRIS,_burst,life,{"p":p,"r":radius,"tone":tone,
		"major":major,"id":id,"stamp":stamp,"floor":_ground(p,.11) if id in TOXIC or id in [2,21] else p})

func _burst(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var tone: Color = c.tone
	var r := float(c.r)
	var id: int = c.id
	var fade := 1.0-smoothstep(.35,1,t)
	var front := r*(1.0-.88*pow(1.0-t,3))
	var small := r <= .82
	var core := p+view.z*.54 if small else p+UP*.44
	_begin_blast(r)
	SPRAY.flash(self,core,tone,sec,.79 if small else 1.21)
	if id in [2,21]:
		SPRAY.stone(self,p,c.floor,.96 if small else clampf(r*.64,.94,1.88),t)
	elif id in TOXIC:
		SPRAY.venom(self,p,c.floor,tone,1.04 if small else clampf(r*.61,1.,1.76),t)
	elif id in STORM and small:
		SPRAY.discharge(self,core,tone,1.18,sec)
	_illuminate(LightSlot.IMPACT,p+UP*.65,tone,(3.2 if c.major else 1.65)*(1.0-t)*(1.0-t),5.2 if c.major else 3.4)
	# Let the shape of a direct hit identify its element. A generic star over
	# a short lightning fork or acid splash would wash it out before landing.
	var material_hit := small and (id in STORM or id in TOXIC or id==2)
	if material_hit:
		_halo(core,1.94,tone,.64*(1.-t))
		if id==2: _mist(p+UP*.21,.73+1.18*t,DUST,.86*fade)
	else:
		_halo(core,(3.1 if small else minf(r,3.8)*1.89)*(1.0-.25*t),tone,.89*(1-t))
	if not crowded:
		match id:
			23,28,33,40,48:
				_venom_break(core,id,front,t,fade)
			37:
				if c.stamp:
					# A serrated seal anticipates the buried second charge.
					var press := smoothstep(0,.21,t)*fade
					for i in 8:
						var ray := _dir(i*TAU/8)
						var foot := p+ray*front*.61+UP*.19
						var tooth := foot+(ray*.51+UP*(1.09 if i%2 else .72))*press
						_rod(foot,tooth,.37*press,GOLD,Shape.CONE)
						_streak(foot,tooth,.65*press,EMBER,press)
			57:
				# Ballistic cinders hang briefly above the moving lava front.
				for i in 7:
					var ray := _dir(i*TAU/7+r)
					var rock := p+ray*front*.9+UP*t*(1.-t)*(9.+i%3*3.)
					var drift := ray+UP*(1.-2.*t)*2.
					_draw_part(Shape.BLOCK,rock,ONE*.47*fade,Color("643024"),Basis(ray,t*8.))
					_rod(rock,rock-drift*.83,.51*fade,SUNSET,Shape.FLAME_JET)
					_streak(rock,rock-drift,.7*fade,GOLD,fade)
	if id == 50:
		_firework(core,r,tone,t)
		return
	if material_hit: return
	if small:
		# Keep the point of contact legible on a dark orc silhouette.
		var size := (.57+.54*sin(t*PI))*fade
		var axis := view.x.rotated(view.z,.52)
		for j in (1 if crowded else 3):
			var ray := axis.rotated(view.z,PI*j/3)*size
			_streak(core-ray,core+ray,.53*fade,tone if j else PEARL,fade)
		p = core
	else:
		_wave(p,front,tone,fade)
		if c.major or id in [21,25,37]:
			_wave(p+UP*.06,front*.71,PEARL,.56*fade)
	if id == 37 and c.stamp:
		_draw_part(Shape.POOL,p,Vector3(front*1.52,.13,front*1.52),Color(INK,.45*fade))
		_ring(p+UP*.13,front*.59,Color(INK,fade),UP,4.0)
		return
	if not small and id in [2,3,11,15,21,22,25,35,37]:
		_upheaval(p,r,id,tone,t,fade)
	if id in ARCANE:
		_sigil(core,front*.75,tone,sec,fade)
	if id in STORM and not small:
		if id == 61:
			# Raise a crown of storm forks after the main sky strike.
			var rise := sin(PI*sqrt(t))*fade
			_runes(p+UP*.04,r*minf(1.0,.38+3*t),ICE,fade,.56*t)
			_wave(core+UP*rise*1.27,front*.87,ICE,.99*fade)
			for i in (3 if crowded else 7):
				var ray := _dir(i*TAU/(3 if crowded else 7))
				var foot := p+ray*front*.57
				var crown := foot+UP*rise*(2.18+.49*(i%3))+ray*rise
				_arc(foot,crown,.1*fade,tone,sec)
				_streak(foot,crown,.86,tone,.87*fade)
		for j in (2 if crowded else 4):
			var end := p+_dir(j*1.57+.32)*front
			_arc(core,end,.065*fade,tone,sec)
			_streak(core,end,.39,tone,.54*fade)
	if id in FLAME or id == 3:
		_mist(core+UP*t*1.62,front*1.12,Color("552831"),.94*fade)
		_orb(core,.72*minf(1.7,r)*(1-t)*(1-t),Color("fff2a1"))
	if id == 2 or id == 21:
		_mist(core,front*1.8,DUST,.85*fade)
	var n := 4 if crowded else 15 if c.major else 7 if small else 11
	if id == 57: n = 12 if crowded else 22
	if id in TOXIC or id in [2,21]: n=2 if crowded else maxi(3,n-5)
	for i in n:
		var ray := _dir(TAU*i/n+.19+.14*sin(i*1.57))
		var dist := front*(1.0 if id == 57 else .45+.24*(i%3))
		var h := 4.0*t*(1.0-t)*(.87+.57*(i%4))*(.33 if small else 1.23 if c.major else .91)
		var point := p+ray*dist*(1.48 if small else 1.0)+UP*h
		var ink := tone if i%2 else PEARL
		if id == 57:
			var surface := p+ray*dist
			var splash := point+ray*(.32+.25*sin(i*1.83))
			_rod(surface,splash,.68*fade,EMBER if i%2 else GOLD,Shape.CONE)
			_orb(splash+ray*.15,.25*fade,GOLD)
			_streak(surface,splash,.88,EMBER,fade)
			if not crowded:
				_rod(surface+view.z*.17,splash.lerp(surface,.27)+view.z*.09,.37*fade,Color("ffea7d"),Shape.CONE)
				_mist(splash+UP*.71*t,1.53,INK,.63*fade)
			_draw_part(Shape.POOL,surface,Vector3(1.73,.19,1.73)*fade,Color("ff5216ab"))
			if i%2 and not crowded: _halo(surface,1.96,EMBER,.52*fade)
		elif id in [2,21,25,37]:
			_draw_part(Shape.BLOCK,point,Vector3(.36,.51,.31)*fade,Color("734a39"),Basis(ray,t*TAU+i))
			_mist(point,1.54*fade,DUST,.68*fade)
			_streak(point,point-(ray+UP*(1-t))*.92,.39,ink,fade)
		elif id in TOXIC:
			var size := (.27 if small else .51)*fade
			_draw_part(Shape.DROPLET,point,ONE*size*1.12,Color("a8ef31"))
			_rod(point,point-(ray+UP*(1-2*t))*size*1.62,size*.91,VENOM,Shape.CONE)
			if not small and i%2: _mist(point,1.78,tone,.69*fade)
			if not crowded: _streak(point,point-(ray+UP*(1-2*t))*.96,.49,VENOM,fade)
		elif id in FROST:
			var v := (ray*.51+UP).normalized()
			var length := (.57 if small else 1.49)*fade*(.71+.28*(i%3))
			var foot := p+ray*dist+UP*(.32*h)
			var tip := foot+v*length
			_rod(foot,tip,length*.47,ICE,Shape.CRYSTAL)
			_streak(tip-view.x*.21,tip+view.x*.21,.18,PEARL,fade)
		elif id == 49:
			var knot := p+ray*front*.62+UP*(.52+h*.3)
			_rod(p,knot,.31*fade,Color("7c4825"))
			_rod(knot,p+ray*front+UP*.13,.26*fade,Color("b0803a"),Shape.CONE)
			_rod(knot,knot+UP*.79,.28*fade,VENOM,Shape.CONE)
			if not crowded and i%2:
				# Paired needles sprout out of every other root.
				var bud := knot+UP*.48
				for signum: int in [-1,1]:
					var leaf := bud+(UP*.54+ray.cross(UP)*signum*.56)*sin(PI*t)
					_rod(bud,leaf,.35*fade,Color("15945a"),Shape.GEM)
					_streak(bud,leaf,.31*fade,VENOM,fade)
				_draw_part(Shape.DROPLET,knot+UP*.83,ONE*.33*fade,GOLD)
		elif id in FLAME or id == 3:
			var tongue := ray*.56+UP*(.65+.24*(i%3))
			_rod(point-tongue*.47,point+tongue*.58,(.26 if small else .63)*fade,EMBER,Shape.FLAME_JET)
			_streak(point-tongue*.57,point+UP*.37,.74,EMBER,.88*fade)
			if not crowded: _orb(point+tongue*.78,.13*fade,GOLD)
		else:
			var tail := point-(ray+UP*(1-t*2))*(.98 if c.major else .59)
			_streak(point,tail,.46,ink,fade)
			_rod(point,tail,.18*fade,ink,Shape.CONE)

# Several weapons apply the same poison. Their distinct fracture shapes
# identify the source even when the tower is outside the camera frame.
func _venom_break(p: Vector3,id: int,r: float,t: float,k: float) -> void:
	var open := sin(PI*t)
	match id:
		23:
			# Honeycomb stamp suspended over the marked victim.
			var hive := p+UP*(1.+.59*t)
			for j in 3:
				var center := hive+view.x*(j-1)*.49+view.y*(j%2)*.29
				var prev := center+view.y*.31
				for i in range(1,7):
					var next := center+view.y.rotated(view.z,i*TAU/6)*.31
					_rod(prev,next,.091*k,GOLD)
					prev=next
				_orb(center,.28*k,Color("e68b25"))
		28:
			for i in 6:
				var ray := _dir(i*TAU/6)
				var tip := p+(ray*r*.76+UP*(2.1+i%2))*open
				_rod(p,tip,.56*k,Color("4eae30"),Shape.CONE)
				_draw_part(Shape.DROPLET,tip,ONE*.55*k,VENOM)
				_streak(p,tip,.44*k,VENOM,k)
		33:
			for j: int in [-1,1]:
				var jaw := p+view.x*j*(.72-.49*open)+UP*.93
				var tip := jaw-UP*1.55*open-view.x*j*.21
				_rod(jaw,tip,.41*k,PEARL,Shape.CONE)
				_streak(jaw,tip,.66*k,VENOM,k)
				_draw_part(Shape.DROPLET,tip-UP*t*.72,ONE*.29*k,VENOM)
		40:
			for i in 4:
				var axis := view.x.rotated(view.z,i*PI*.5+.49)
				var tip := p+axis*(.56+open*.67)
				_rod(tip-axis*.48,tip,.29*k,Color("52ebc1"),Shape.GEM)
				_streak(p,tip,.36*k,VENOM,k)
		48:
			for i in 3:
				var v := _dir(i*TAU/3)
				var top := p+UP*(3.8+i*.48)+v*(.72+.53*open)
				var elbow := p+UP*1.9+v*r*.64
				_arc(p,elbow,.14*k,VENOM,t)
				_arc(elbow,top,.092*k,ICE,t)
				_streak(p,elbow,.64*k,VENOM,k)

# A fast cone of debris above the hit, followed by slower curling dust.
# The pressure wave on the ground is still the actual gameplay radius.
func _upheaval(p: Vector3,r: float,id: int,tone: Color,t: float,fade: float) -> void:
	var meteor := id in [22,35]
	var stone := id in [2,21]
	var size := minf(1.0,r*.54)
	var power := size*(1.53 if meteor else 1.23 if id in [21,37] else 1.0)
	var surge := sin(PI*sqrt(t))*fade
	var high := p+UP*3.1*power*surge
	var ash := DUST if stone else Color("4a3641")
	var fire := Color("ffe898") if not stone else tone
	if not stone:
		_rod(p,high,1.39*surge,tone,Shape.CONE)
		_rod(p+view.z*.39,high.lerp(p,.27)+view.z*.23,.89*surge,fire,Shape.CONE)
		_streak(p,high,2.4,tone,.85*fade)
	else:
		_mist(high*.62+p*.38,3.1*surge,DUST,.96*fade)
	_wave(p+UP*(.21+1.6*t),r*surge*.82,fire,.78*fade)
	var count_arms := 3 if crowded else 7
	for i in count_arms:
		var ray := _dir(TAU*i/count_arms)
		var origin := p+ray*size*.25
		var peak := p+ray*size*surge*(.73+.46*(i%3))+UP*surge*power*(1.26+.54*(i%4))
		_rod(origin,peak,.39*surge,fire if i%2 else tone,Shape.CONE)
		_streak(origin,peak,.81,tone,fade)
		if crowded: continue
		var smoke := peak.lerp(origin,.34)+UP*t*2.7
		_mist(smoke,(1.22+t*1.64)*power,ash,.77*fade)
		if meteor:
			if id==35 and i%2:
				var curl := ray.cross(UP)*surge
				var tip := peak+ray*surge+curl
				_rod(peak,tip,.51*surge,EMBER,Shape.FLAME_JET)
				_streak(peak,tip,.73*surge,GOLD,fade)
			_draw_part(Shape.BLOCK,peak+UP*.34,ONE*.34*fade,Color("642e29"),Basis(ray,t*TAU+i))
			_rod(peak,peak+UP*.62,.37*fade,GOLD,Shape.CONE)
		elif not stone:
			_orb(peak,.19*fade,fire)

# Every rocket has a distinct hue. Its coloured shell opens in the sky,
# trails curve under gravity and the tips break into tiny golden stars.
func _firework(p: Vector3,r: float,tone: Color,t: float) -> void:
	var fade := 1.0-smoothstep(.57,1,t)
	var hue := tone.h
	var tint := Color.from_hsv(hue,.9,1.0)
	var rise := smoothstep(0,.15,t)
	var center := p+UP*(1.45*rise)
	var burst := 1.0-smoothstep(.04,.31,t)
	_wave(_ground(p),r*smoothstep(0,.28,t),tone,fade*.88)
	_streak(p,center,1.41,tone,burst)
	_streak(center-view.x*r*1.52,center+view.x*r*1.52,1.11,tone,burst)
	_halo(center,4.59,tone,.94*burst)
	# Late shells keep falling after all five rockets have left the
	# flight pool. Count their own lane when reducing the number of trails.
	var packed: bool = crowded or clips[Layer.DEBRIS].size() > 5
	var n := 8 if packed else 28
	var steps := 2 if packed else 4
	for i in n:
		var angle := TAU*(float(i)/n+hue)
		var ray := (view.x*cos(angle)+view.y*sin(angle)+view.z*.61*sin(i*1.91)).normalized()
		var v := ray*r*(.88 if i%2 else 1.42)+UP*r*.25
		var ink := tone.lerp(GOLD,.55) if i%2 else tint
		var tip := center+v*(1.0-pow(1-t,4))-UP*2.66*t*t
		var prev := tip
		for j in steps:
			var u := float(j+1)/steps
			var past := maxf(0,t-u*.34)
			var trail := center+v*(1.0-pow(1-past,4))-UP*2.66*past*past
			_streak(trail,prev,.51-u*.22,ink,fade*(1.0-u*.51))
			if not packed: _rod(prev,trail,(.105-.065*u)*fade,ink,Shape.CONE)
			prev = trail
		_orb(tip,.18*fade,PEARL if i%3 else GOLD)
		if packed: continue
		if i%2==0:
			if i%4==0:
				var glint := fade*pow(absf(sin(t*13.+i)),3.)
				for arm in [view.x,view.y]:
					var edge: Vector3 = arm*(.25+.37*glint)
					_streak(tip-edge,tip+edge,.27*glint,PEARL,glint)
			_halo(tip,.85,ink,fade*.86)
			var sparkle := smoothstep(.33,.79,t)
			if sparkle>0:
				for side in [-1,1]:
					var chip := tip+ray.rotated(view.z,side*.91)*.61*sparkle
					_streak(tip,chip,.27,GOLD,fade)
					_orb(chip,.11*fade,GOLD)

func _sigil(p: Vector3,r: float,tone: Color,sec: float,fade: float) -> void:
	_ring(p,r,Color(tone,fade),view.z,1.6)
	var prev := p+view.x.rotated(view.z,sec*3.1)*r
	for i in range(1,7):
		var next := p+view.x.rotated(view.z,sec*3.1+TAU*i/6.0)*r
		_streak(prev,next,.21,PEARL,fade)
		_rod(next,next+(next-p)*.29,.125*fade,tone,Shape.CONE)
		prev = next
