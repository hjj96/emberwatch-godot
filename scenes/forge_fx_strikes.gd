extends "res://scenes/forge_fx_lines.gd"
## Shared accents for the live rigs. No private clocks, point lights or
## per-particle nodes. Pausing the siege holds a complete frame in place.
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
		_contact(p,1,tone,.42 if covered else radius,false)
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
		var d := p.direction_to(shot.goal)
		var k := 1.3 if shot.branch == "power" else 1.0
		_rod(p-d*.36*k,p,.21*k,PEARL,Shape.CONE)
		_streak(p-d*minf(2.85,.54+shot.life*shot.speed),p,.38*k,shot.tone,.88)
		if not crowded:
			var side := d.cross(UP).normalized()
			for i in [-1,1]:
				_rod(p-d*.82*k,p-d*1.14*k+side*i*.14,.12,shot.tone,Shape.CONE)
			_halo(p,1.08,shot.tone,.55)
	for shot: Dictionary in heavy.in_flight:
		var p: Vector3 = shot.last
		var stone: bool = shot.type == "catapult"
		var tone := _standard_tone(shot.type,shot.branch)
		var k := 1.3 if shot.branch == "power" else 1.0
		var u := clampf((last_frame-shot.start)/shot.duration,0,1)
		var arc := float(heavy.CONFIG[shot.type].arc)
		var axis := Vector3(shot.src).direction_to(shot.dst).cross(UP).normalized()
		if axis.is_zero_approx(): axis = Vector3.RIGHT
		if stone:
			_rock(p,axis,-TAU*u,.32*k,tone,false,false)
		else:
			_draw_part(Shape.METAL,p,ONE*.52*k,INK)
			_ring(p,.27*k,tone,axis,1.7)
			_orb(p+view.z*.21*k,.27*k,tone)
			_halo(p,1.86*k,tone,.82)
		var prev := p
		for i in (3 if crowded else 6):
			var t := maxf(0,u-(i+1)*(.055 if stone else .09))
			var back: Vector3 = shot.src.lerp(shot.dst,t)+UP*sin(t*PI)*arc
			var fade := 1.0-i/6.0
			_streak(back,prev,fade*k*(.36 if stone else .68),tone,fade*(.54 if stone else .94))
			if not crowded:
				var crumb := back+axis*.22*sin(i*2.7)+UP*.16*cos(i*4.3)
				if stone: _mist(crumb,.92*fade,DUST,.64*fade)
				else: _orb(crumb,.13*fade,GOLD)
			if t <= 0.0: break
			prev = back
	return true

func _release(p: Vector3,target: Vector3,id: int,tone: Color) -> void:
	var direction := p.direction_to(target)
	if id in [2,8,9,10,11,21,22,23,25,28,35,36,37,38,45,50,52,55,57,61]:
		direction = (direction+UP*1.4).normalized()
	if direction.is_zero_approx(): direction = UP
	_cue(Layer.DEBRIS,_flash,.32 if id in BELLS else .26,
		{"p":p,"d":direction,"tone":tone,"id":id,"target":target})

func _flash(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var d: Vector3 = c.d
	var tone: Color = c.tone
	var bell: bool = c.id in BELLS
	var k := 1.0-t
	var hot := k*k
	var axis := view.x if absf(d.y)>.98 else UP
	var across := d.cross(axis).normalized()
	_halo(p,3.2*k,tone,.88*k)
	_streak(p-view.x*k,p+view.x*k,.35*hot,PEARL,.88*k)
	if c.id in [19,48]:
		_arc(p,c.target,.098*k,tone,sec)
	if c.id == 30:
		_wave(p,.79*sin(PI*t),MAGIC,1.0,d)
		_ring(p,.6*sin(PI*t),Color(PEARL,k),d,1.5)
	if bell:
		_rod(p,p+d*1.23*hot,.58*k,tone,Shape.CONE)
		_rod(p+view.z*.16,p+d*.85*hot+view.z*.16,.34*k,PEARL,Shape.CONE)
		_wave(p+d*t*.75,.34+.52*t,tone,.91*k,d)
		_mist(p+d*t*.83+UP*t*.54,.76+1.23*t,INK,.63*sin(PI*t))
	for i in (3 if crowded else 7):
		var ray := across.rotated(d,2.4*i)
		var v := d*(.55+.24*(i%3))+ray*(.27+.11*(i%4))
		var head := p+v*(.18+(1.0-hot)*(.97 if bell else .7))
		_streak(head-v*(.12+.37*hot),head,.15*k,tone if i%2 else PEARL,k)
		if not crowded: _orb(head,.094*k,tone)

func _contact(p: Vector3,id: int,tone: Color,radius: float,major: bool,stamp := false) -> void:
	_cue(Layer.DEBRIS,_burst,.62 if major else .38,{"p":p,"r":radius,"tone":tone,
		"major":major,"id":id,"stamp":stamp})

func _burst(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var tone: Color = c.tone
	var r := float(c.r)
	var id: int = c.id
	var fade := 1.0-smoothstep(.35,1,t)
	var front := r*(1.0-.84*(1.0-t)*(1.0-t))
	var small := r <= .82
	var core := p if small else p+UP*.44
	_halo(core,(1.8 if small else minf(r,3.8)*1.45)*(1.0-.25*t),tone,.8*(1-t))
	if id == 50:
		_firework(core,r,tone,t)
		return
	if not small:
		_wave(p,front,tone,.83*fade)
		if c.major or id in [21,25,37]:
			_wave(p+UP*.06,front*.71,PEARL,.56*fade)
	if id == 37 and c.stamp:
		_draw_part(Shape.POOL,p,Vector3(front*1.52,.13,front*1.52),Color(INK,.45*fade))
		_ring(p+UP*.13,front*.59,Color(INK,fade),UP,4.0)
		return
	if id in ARCANE:
		_sigil(core,front*.75,tone,sec,fade)
	if id in STORM and not small:
		for j in (2 if crowded else 4):
			var end := p+_dir(j*1.57+.32)*front
			_arc(core,end,.065*fade,tone,sec)
			_streak(core,end,.39,tone,.54*fade)
	if id in FLAME or id == 3:
		_mist(core+UP*t*1.62,front*1.12,Color("552831"),.94*fade)
		_orb(core,.72*minf(1.7,r)*(1-t)*(1-t),Color("fff2a1"))
	if id == 2 or id == 21:
		_mist(core,front*1.8,DUST,.85*fade)
	var n := 4 if crowded else 14 if c.major else 6 if small else 9
	if id == 57: n = 12 if crowded else 22
	for i in n:
		var ray := _dir(TAU*i/n+.19+.14*sin(i*1.57))
		var dist := front*(1.0 if id == 57 else .45+.24*(i%3))
		var h := 4.0*t*(1.0-t)*(.56+.36*(i%4))*(.4 if small else 1.0)
		var point := p+ray*dist+UP*h
		var ink := tone if i%2 else PEARL
		if id == 57:
			var surface := p+ray*dist
			var splash := point+ray*(.32+.25*sin(i*1.83))
			_rod(surface,splash,.42*fade,EMBER if i%2 else GOLD,Shape.CONE)
			_orb(splash+ray*.15,.15*fade,GOLD)
			_draw_part(Shape.POOL,surface,Vector3(1.73,.19,1.73)*fade,Color("ff5216ab"))
			if i%2 and not crowded: _halo(surface,1.96,EMBER,.52*fade)
		elif id in [2,21,25,37]:
			_draw_part(Shape.BLOCK,point,Vector3(.24,.34,.23)*fade,Color("734a39"),Basis(ray,t*TAU+i))
			_mist(point,.96*fade,DUST,.51*fade)
			_streak(point,point-(ray+UP*(1-t))*.67,.21,ink,fade)
		elif id in TOXIC:
			var size := (.19 if small else .32)*fade
			_orb(point,size,Color("79c532"))
			_orb(point+(view.z+UP)*size*.31,size*.35,PEARL)
			_rod(point,point-ray*size*1.36,size*.91,VENOM,Shape.CONE)
			if not small and i%2: _mist(point,1.26,tone,.54*fade)
		elif id in FROST:
			var v := (ray*.51+UP).normalized()
			var length := (.36 if small else .97)*fade*(.77+.22*(i%3))
			var foot := p+ray*dist+UP*(.24*h)
			var tip := foot+v*length
			_rod(foot,tip,length*.43,Color("46a5ef"),Shape.CONE)
			_rod(foot+view.z*length*.12,tip,length*.23,Color("c4ffff"),Shape.CONE)
			_streak(tip-view.x*.21,tip+view.x*.21,.18,PEARL,fade)
		elif id == 49:
			var knot := p+ray*front*.62+UP*.45
			_rod(p,knot,.31*fade,Color("7c4825"))
			_rod(knot,p+ray*front+UP*.13,.26*fade,Color("b0803a"),Shape.CONE)
			_rod(knot,knot+UP*.47,.21*fade,VENOM,Shape.CONE)
		elif id in FLAME or id == 3:
			var tongue := ray*.38+UP*(.38+.14*(i%3))
			_rod(point-tongue*.47,point+tongue*.48,(.13 if small else .33)*fade,EMBER,Shape.CONE)
			_rod(point-tongue*.43+view.z*.08,point+tongue*.17+view.z*.08,.17*fade,GOLD,Shape.CONE)
			_streak(point-tongue*.57,point+UP*.29,.49,EMBER,.88*fade)
			if not crowded: _orb(point+tongue*.78,.13*fade,GOLD)
		else:
			var tail := point-(ray+UP*(1-t*2))*(.57 if c.major else .3)
			_streak(point,tail,.31,ink,fade)
			_rod(point,tail,.13*fade,ink,Shape.CONE)

# Two-stage sparks: a coloured crown opens in 3D, then the gold tips droop.
func _firework(p: Vector3,r: float,tone: Color,t: float) -> void:
	var fade := 1.0-smoothstep(.48,1,t)
	var u := 1.0-(1-t)*(1-t)*(1-t)
	_wave(p,r*u,tone,fade*.57,view.z)
	_streak(p-view.x*r*1.5,p+view.x*r*1.5,.74,tone,1.0-smoothstep(0,.37,t))
	var n := 10 if crowded else 24
	for i in n:
		var angle := TAU*i/n
		var ray := (view.x*cos(angle)+view.y*sin(angle)+view.z*.74*sin(i*1.91)).normalized()
		var v := ray*r*(.61 if i%2 else 1.05)+UP*r*.27
		var tip := p+v*u-UP*1.92*t*t
		var end := maxf(0,t-.16)
		var tail := p+v*(1.0-pow(1-end,3))-UP*1.92*end*end
		var tint := tone if i%2 == 0 else tone.lerp(GOLD,.61)
		_streak(tail,tip,.31,tint,fade)
		_orb(tip,.14*fade,PEARL if i%3 else GOLD)
		if not crowded:
			_rod(tip,tip.lerp(tail,.65),.082*fade,tint,Shape.CONE)
			if t>.31: _orb(tip.lerp(tail,.74)+view.x*sin(i*5.2)*.14,.095*fade,GOLD)

func _sigil(p: Vector3,r: float,tone: Color,sec: float,fade: float) -> void:
	_ring(p,r,Color(tone,fade),view.z,1.6)
	var prev := p+view.x.rotated(view.z,sec*3.1)*r
	for i in range(1,7):
		var next := p+view.x.rotated(view.z,sec*3.1+TAU*i/6.0)*r
		_streak(prev,next,.21,PEARL,fade)
		_rod(next,next+(next-p)*.29,.125*fade,tone,Shape.CONE)
		prev = next
