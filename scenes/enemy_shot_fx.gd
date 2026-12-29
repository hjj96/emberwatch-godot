extends RefCounted
## Paint enemy attacks in the existing tower batches. The simulation owns
## positions, time, interruption and expiry. No per-shot nodes or timers.
const SPRAY = preload("res://scenes/impact_spray.gd")
const Canvas = preload("res://scenes/forge_fx_canvas.gd")
const Shape = Canvas.Shape
const UP := Vector3.UP
const ONE := Vector3.ONE
const WHITE := Color("fff6df")
const TONES := {
	"venom":Color("a1ef48"), "void":Color("ec62ff"), "shard":Color("ae97ff"),
	"fire":Color("ff742c"), "storm":Color("6af8ff"), "bomb":Color("ffae38"),
	"ice":Color("78caff"), "soul":Color("3fffbc"), "flask":Color("68e142"),
	"time":Color("ffdc6b"), "bolt":Color("eebc74"), "rune":Color("fc84cf"),
	"arrow":Color("ffa550"), "rock":Color("ffc594"), "hex":Color("d287ff"),
	"acid":Color("d3f032"), "hydra":Color("60f17a"), "breath":Color("ff5c23"),
	"balefire":Color("74fcca"), "pulse":Color("7ae5ff"), "brew":Color("c1ed3f"),
}
const STYLES := {
	"08-reaver":"acid", "21-wyvern":"breath", "23-ray":"pulse",
	"34-skull":"balefire", "49-hydra":"hydra", "57-cauldron":"brew",
}
const VENOM := ["venom","acid","hydra","brew","flask"]
const FLAME := ["breath","fire","balefire"]
const GLYPHS := ["shard","void","soul","time","rune","hex"]
var canvas: Canvas

# The short jets at the two planted forefeet are cosmetic. The larger
# plume comes from the belly, exactly on the body's landing sound.
func glacier(siege: Node3D, actor: Node3D, fallen: bool) -> void:
	if not siege.g.battle_forge: return
	canvas=siege.g.battle_forge.combat.fx
	if not canvas.visible_fx: return
	var marks:=PackedVector3Array()
	if fallen:
		marks.append(canvas._ground(actor.global_position))
	else:
		var rig: Skeleton3D=actor.rig
		for boot in [&"Pillar1",&"Pillar3"]:
			var pivot:=rig.get_bone_global_pose(rig.find_bone(boot)).origin
			marks.append(canvas._ground(rig.to_global(pivot)))
	canvas._cue(Canvas.Layer.DEBRIS,_snow,.48 if fallen else .32,{"marks":marks,"size":1.68 if fallen else .61})

func _snow(c: Dictionary, t: float, _sec: float) -> void:
	var fade:=1.-t
	var open:=1.-fade*fade
	var r: float=c.size
	var tint:=Color("8de2ff")
	for p: Vector3 in c.marks:
		canvas._wave(p,r*(.72+.94*open),tint,.54*fade*fade)
		if canvas.crowded: continue
		for i in 8:
			var dir:=canvas._dir(i*TAU/8.+.17)
			var chip:=p+dir*r*(.72+(.63+.23*(i%3))*open)
			var lift:=t*fade*(1.45+.64*(i%3))*r
			var angle:=dir*(.4+.7*t)+UP*(.82-t)
			canvas._rod(chip+UP*lift,chip+UP*lift+angle*(.23*r*fade),.115*r*fade,tint,Shape.CRYSTAL)
			if i%2==0: canvas._mist(chip+UP*.17*r,1.04*r,Color("c8edff"),.64*fade)

func slam(siege: Node3D, at: Vector2, radius: float) -> void:
	if not siege.g.battle_forge: return
	canvas=siege.g.battle_forge.combat.fx
	if not canvas.visible_fx: return
	canvas._cue(Canvas.Layer.AREA,_fracture,.45,{"p":siege._world(at,.105),"radius":radius})

func _fracture(c: Dictionary, t: float, _sec: float) -> void:
	# The whole marked area is struck on the first frame. Only the dust
	# and chips keep moving after contact.
	var p: Vector3=c.p
	var r: float=c.radius
	var fade:=1.-t
	var hot:=Color("ffbe58")
	canvas._wave(p,r,hot,fade*fade)
	canvas._runes(p,r*.68,hot,fade,0.)
	canvas._mist(p+UP*t*.42,r*(.95+t*.75),Color("c49378"),.82*fade)
	if canvas.crowded: return
	for i in 9:
		var dir:=canvas._dir(i*TAU/9.)
		var crack:=p+dir*r*.47
		var end:=p+dir.rotated(UP,.14)*r*(.7+.125*(i%3))
		canvas._streak(crack,end,.082,hot,fade*fade)
		var chip:=end+dir*.53*t+UP*(1.1+.56*(i%3))*t*fade
		canvas._draw_part(Shape.METAL,chip,ONE*(.155*fade),Color("6a5a54"))

func aim(siege: Node3D, shot: Dictionary, kind: String, radius := .52) -> void:
	if not siege.g.battle_forge: return
	canvas = siege.g.battle_forge.combat.fx
	if not canvas.visible_fx: return
	kind = STYLES.get(shot.get("species",""),kind)
	shot.appearance = kind
	var spot := canvas._ground(shot.to,.095)
	# Include the locked target until contact. A frozen boulder can stay
	# airborne indefinitely. stop() is called on every exit path.
	canvas._cue(Canvas.Layer.FLIGHT,_paint,INF,{"shot":shot,"kind":kind,"tone":TONES[kind],"spot":spot,"radius":radius})

func release(shot: Dictionary, kind: String) -> void:
	if not canvas or not canvas.visible_fx: return
	kind = shot.get("appearance",kind)
	var d := Vector3(shot.from).direction_to(shot.to)
	canvas._cue(Canvas.Layer.AREA,_flash,.19,{"p":shot.from,"d":d,"kind":kind,"tone":TONES[kind]})

func stop(shot: Dictionary) -> void:
	shot.stopped_at = true

func hit(shot: Dictionary, kind: String, p: Vector3) -> void:
	shot.last=p
	stop(shot)
	if not canvas or not canvas.visible_fx: return
	kind = shot.get("appearance",kind)
	var dir := Vector3(shot.from).direction_to(shot.to)
	canvas._cue(Canvas.Layer.DEBRIS,_burst,.54 if kind in FLAME or kind in ["bomb","rock","brew","flask"] else .38,
		{"p":p,"d":dir,"kind":kind,"tone":TONES[kind],"floor":canvas._ground(p,.1)})

func _paint(c: Dictionary, _u: float, sec: float) -> void:
	var s: Dictionary = c.shot
	var tone: Color = c.tone
	var k: String = c.kind
	var launched := s.has("launch")
	var now: float = canvas.combat.battle.elapsed
	var charge := 1. if launched else clampf(inverse_lerp(s.start,s.contact,now),0.,1.)
	var u := clampf((now-float(s.launch))/maxf(s.duration,.001),0.,1.) if launched else 0.
	if k!="arrow":
		var spot := Vector3(c.spot.x,c.spot.z,c.radius)
		# A release is not a hit. Keep the last part for the real flight.
		var urgency := .55*charge+.45*u
		canvas.danger_spots[spot]=maxf(canvas.danger_spots.get(spot,0.),urgency)
	if not launched:
		_charge(s.from,s.to,k,tone,charge,sec)
		return
	var p: Vector3 = s.last
	var tangent := Vector3(s.to)-Vector3(s.from)+UP*(PI*cos(PI*u)*float(s.arc))
	var d := tangent.normalized()
	var normal := d.cross(UP).normalized()
	if normal.is_zero_approx(): normal = Vector3.RIGHT
	var side := normal.rotated(d,sec*9.)
	# Sample the same arc and local clock as the projectile. Following a
	# tangent instead cuts through a high lob and through its launch pose.
	var length := 2.26 if k in ["arrow","bolt","rock"] else 1.46
	var prev := maxf(0.,u-minf(.35,length/maxf(.1,tangent.length())))
	var tail := _trail(s,prev)
	var mid := _trail(s,(u+prev)*.5)
	var run := minf(1.,p.distance_to(tail))
	match k:
		"fire","breath","balefire":
			_fire(k,p,d,side,tail,tone,run)
		"venom","acid","hydra","brew":
			canvas._halo(p,.92,tone,.5)
			canvas._rod(p+d*.18,p-d*.41,.49 if k=="brew" else .32,tone,Shape.DROPLET)
			canvas._streak(p,mid,.22,tone,.85)
			canvas._streak(mid,tail,.14,tone,.6)
			if k=="hydra":
				for i in 3:
					var ray:=side.rotated(d,i*TAU/3.)
					canvas._rod(p+ray*.14,mid+ray*.29,.16,tone,Shape.DROPLET)
			elif k=="brew":
				canvas._mist(mid,.77,tone,.7)
				canvas._ring(p,.25,Color(tone,.7),side,.49)
			elif k=="acid":
				canvas._rod(mid,p+d*.28,.115,WHITE,Shape.CRYSTAL)
			for i in (2 if canvas.crowded else 5):
				var t := fposmod(sec*3.8+i*.211,1.)
				var bead := _trail(s,lerpf(u,prev,t))+side.rotated(d,2.4*i)*sin(PI*t)*.175-UP*.17*t*t*run
				canvas._draw_part(Shape.DROPLET,bead,ONE*(.118-.075*t),tone)
		"storm","pulse":
			canvas._arc(tail-d*.56*run,p,.078,tone,sec)
			canvas._halo(p,1.,tone,.69)
			canvas._rod(p-d*.31,p+d*.24,.15,WHITE,Shape.CONE)
			if k=="pulse":
				canvas._wave(mid,.34,tone,.97,d)
				canvas._wave(tail,.47,tone,.57,d)
			if not canvas.crowded:
				canvas._arc(p+side*.37-d*.55,p,.032,tone,sec+.21)
		"ice","shard":
			canvas._ribbon(tail,p,.52,tone,.54)
			canvas._rod(p-d*.44,p+d*.35,.25,tone,Shape.CRYSTAL)
			for i in (2 if canvas.crowded else 4):
				var ray := side.rotated(d,TAU*.25*i)
				canvas._rod(p+ray*.24-d*.45,p+ray*.07,.09,WHITE if i%2 else tone,Shape.GEM)
				canvas._streak(p+ray*.16,tail+ray*.2,.08,tone)
		"bolt","arrow":
			_arrow(p,d,normal,tone,1.23 if k=="bolt" else .82)
			SPRAY.tracer(canvas,p,tail,.39,tone)
		"flask","bomb":
			var axis := normal.rotated(d,sec*12.)
			if k=="bomb":
				canvas._draw_part(Shape.METAL,p,ONE*.41,Color("3e3543"))
				canvas._ring(p,.205,Canvas.GOLD,axis,.9)
				var fuse := p+axis*.34-d*.045
				canvas._rod(p+axis*.16,p+axis*.25,.14,Canvas.GOLD,Shape.METAL)
				canvas._rod(p+axis*.21,fuse,.052,Color("734428"))
				canvas._rod(fuse,fuse+axis*.05-d*.27,.14,tone,Shape.FLAME_JET)
				canvas._halo(fuse,.49,tone,.84)
			else:
				canvas._draw_part(Shape.DROPLET,p,ONE*.33,tone)
				canvas._rod(p,p+axis*.26,.112,Color("c2ffac"))
				canvas._rod(p+axis*.2,p+axis*.29,.139,Color("86442b"))
				canvas._ring(p+axis*.17,.077,Canvas.GOLD,axis,.62)
				canvas._halo(p,.91,tone,.53)
			_lob(s,u,prev,tone,k=="bomb")
		"rock":
			# The actual held stone is also the projectile.
			_lob(s,u,prev,tone,false)
			for i in 3:
				var rim := normal.rotated(d,i*2.1)*.23
				canvas._streak(p+rim,mid+rim,.082,tone,.82)
				if not canvas.crowded: canvas._mist(mid+rim,.31,Color("bda692"),.28)
		_:
			_sigils(k,p,d,side,tail,tone,sec)

func _trail(s: Dictionary,u: float) -> Vector3:
	return Vector3(s.from).lerp(s.to,u)+UP*(float(s.arc)*sin(PI*u))

func _lob(s: Dictionary, u: float, prev: float, tone: Color, smoke: bool) -> void:
	var count := 2 if canvas.crowded else 6
	var last: Vector3=s.last
	for i in count:
		var t := float(i+1)/count
		var spot := _trail(s,lerpf(u,prev,t))
		canvas._streak(last,spot,.18-.11*t,tone,.91-.73*t)
		if smoke and i%2==1:
			canvas._mist(spot+UP*.13*t,.23+.33*t,Color("796570"),.54-.42*t)
		last=spot

func _fire(k: String, p: Vector3, d: Vector3, side: Vector3, tail: Vector3, tone: Color, run: float) -> void:
	var breath := k=="breath"
	var ghost := k=="balefire"
	var radius := .24 if breath else .18
	var tip := p+d*.065
	var end := tail-d*run*(.66 if breath else .08)
	canvas._halo(p,1.51 if breath else 1.17,tone,.84)
	if ghost:
		canvas._draw_part(Shape.CINDERS,tip,ONE*radius*1.92,Color("69ffd8",.27))
		canvas._mist(tail,.78,tone,.74)
		canvas._wave(p,.27,tone,.85,d)
	else:
		canvas._draw_part(Shape.CINDERS,tip,ONE*radius*2.13,Color(tone,.78))
		canvas._rod(p,end,radius*1.94,tone,Shape.FLAME_JET)
	if canvas.crowded: return
	for i in 4:
		var ray := side.rotated(d,i*TAU/4.)
		var a := p+ray*radius*.56
		var b := end+(ray*(.31 if breath else .18)+UP*.13-d*.075*i)*run
		if ghost: canvas._streak(a,b,.21,tone,.92)
		else: canvas._rod(a,b,radius*.97,Color("ff9120"),Shape.FLAME_JET)
		canvas._streak(b,b+(ray*.1-d*.17)*run,.054,WHITE)

func _arrow(p: Vector3, d: Vector3, side: Vector3, tone: Color, scale: float) -> void:
	var tail := p-d*.79*scale
	canvas._rod(tail,p,.062*scale,Color("864831"),Shape.METAL)
	canvas._rod(p-d*.14*scale,p+d*.18*scale,.165*scale,WHITE,Shape.CONE)
	for sign_side in [-1,1]:
		var wing := side*float(sign_side)*scale
		canvas._rod(tail+wing*.079,tail+d*.22*scale,.089*scale,tone,Shape.CONE)
		canvas._rod(p,p-d*.13*scale+wing*.11,.052*scale,tone,Shape.CONE)

func _sigils(k: String, p: Vector3, d: Vector3, side: Vector3, tail: Vector3, tone: Color, sec: float) -> void:
	canvas._halo(p,1.28,tone,.68)
	canvas._streak(tail,p,.27,tone,.93)
	if k in ["rune","time","hex"]:
		canvas._runes(p,.35,tone,.98,sec*(4. if k=="time" else -6.),d)
		canvas._ring(p,.27,Color(tone,.9),d)
		if k=="time":
			canvas._rod(p,p+side*.24,.044,WHITE)
			canvas._rod(p,p+side.rotated(d,sec*2.)*.16,.05,tone)
		else:
			canvas._rod(p-side*.18,p+side*.18,.25,WHITE,Shape.GEM)
	else:
		canvas._orb(p,.285,Color("20112d") if k=="void" else WHITE)
		for sign_side in [-1,1]:
			var rim := side*float(sign_side)
			var end := tail+rim*.24
			canvas._streak(p+rim*.1,end,.18,tone,.95)
			canvas._orb(end,.082,tone)
		if k=="void":
			canvas._ring(p,.24,tone,(d+side*.7).normalized())
			canvas._ring(p,.19,WHITE,(d-side*.47).normalized())
		else:
			canvas._mist(tail,.63,tone,.61)
			canvas._wave(p,.21,tone,.95,d)

func _charge(p: Vector3, to: Vector3, k: String, tone: Color, t: float, sec: float) -> void:
	var d := p.direction_to(to)
	if k=="arrow":
		var side := d.cross(UP).normalized()
		canvas._rod(p,to,.013+.009*t,Color("ff5136",.72),Shape.FAINT)
		if t>.22: _arrow(p+d*.17,d,side,tone,.82*smoothstep(.22,.43,t))
		return
	if k=="rock": return
	var power := smoothstep(.04,.95,t)
	var size := (.58+.11*sin(sec*21.))*power
	canvas._halo(p,size*1.34,tone,.37+.46*power)
	if k!="bolt":
		canvas._orb(p,.05+.105*power,WHITE)
	if canvas.crowded: return
	if k in GLYPHS:
		canvas._runes(p,.55-.21*power,tone,power,sec*3.1,d)
	elif k=="balefire":
		canvas._mist(p+UP*.12,size,tone,.82*power)
	elif k in FLAME:
		canvas._rod(p,p+UP*size*.57,.13*power,tone,Shape.FLAME_JET)
	elif k in ["storm","pulse"]:
		canvas._arc(p+canvas.view.x*size*.53,p-canvas.view.x*size*.53,.021*power,tone,sec)
	if k=="bolt": return
	for i in 4:
		var ray := canvas.view.x.rotated(canvas.view.z,i*PI*.5+sec*4.7)
		var tip := p+ray*(.045+.26*(1.-power))
		canvas._streak(tip,tip+ray*.12,.057,tone,power)

func _flash(c: Dictionary, t: float, _sec: float) -> void:
	var u := 1.-t
	var p: Vector3 = c.p
	var d: Vector3 = c.d
	canvas._halo(p,1.22*u,c.tone,u*.74)
	if c.kind in ["fire","breath"]:
		canvas._rod(p,p+d*(1.12-t*.63),.44*u,c.tone,Shape.FLAME_JET)
	elif c.kind in GLYPHS:
		canvas._runes(p,.35+.37*t,c.tone,u,t*1.2,d)
	elif c.kind in ["arrow","bolt","rock"]:
		canvas._mist(p,.35+t*.69,c.tone,.39*u)
	else:
		canvas._wave(p+d*t*.41,.09+.39*t,c.tone,u,d)

func _burst(c: Dictionary, t: float, sec: float) -> void:
	var p: Vector3 = c.p
	var d: Vector3 = c.d
	var tone: Color = c.tone
	var k: String = c.kind
	var fade := 1.-t
	var throw := 1.-fade*fade
	var heavy := k in ["bomb","rock"]
	var size := 1.38 if heavy else .73
	var count := 4 if canvas.crowded else 9 if heavy else 7
	var wet := k in VENOM
	var fire := k in ["fire","breath","bomb"]
	var ice := k in ["ice","shard"]
	SPRAY.flash(canvas,p,tone,sec,size)
	if k=="rock": SPRAY.stone(canvas,p,c.floor,1.02,t)
	if wet: SPRAY.venom(canvas,p,c.floor,tone,.92,t)
	if k in ["storm","pulse"]: SPRAY.discharge(canvas,p,tone,1.04,sec)
	canvas._halo(p,size*(1.21+throw),tone,.92*fade*fade)
	canvas._wave(p,.09+throw*size*.71,tone,fade*fade,canvas.view.z)
	# A tight flash and a few reflected splinters read on the very first
	# contact frame, even on an oblique view of a thick wall.
	if sec<.13:
		var light:=1.-smoothstep(.018,.13,sec)
		var front:=p-d*(.14+.21*throw)*size
		canvas._ribbon(p,front-d*.49*size,.84*size,tone,.94*light)
		canvas._orb(front,.23*size*light,WHITE)
		if not canvas.crowded:
			var axis:=d.cross(UP).normalized()
			if axis.is_zero_approx(): axis=Vector3.RIGHT
			for i in 5:
				var bounce:=(axis.rotated(d,TAU*i/5.)-d*(.67+.26*(i%2))).normalized()
				var end:=p+bounce*(.62+.52*throw)*size
				canvas._streak(front,end,.074*light,WHITE.lerp(tone,.44),light)
	if fire or k=="rock":
		canvas._mist(p+UP*.42*throw,size*(.56+throw),Color("755144") if fire else tone,.8*fade)
	if fire and t<.69:
		var heat := 1.-smoothstep(.15,.69,t)
		canvas._draw_part(Shape.CINDERS,p+UP*.28*throw,ONE*size*(.54+throw)*heat,Color(tone,.88*heat))
	if k in GLYPHS: canvas._runes(p,size*throw,tone,fade,-t*1.4,d)
	if wet:
		if p.y-c.floor.y<1.65: canvas._wave(c.floor,.16+throw*.47,tone,.86*fade)
		canvas._mist(p+.17*UP,.93*throw,tone,.68*fade)
	if wet or k in ["storm","pulse","rock"]: return
	for i in count:
		var ray := (canvas._dir(2.4*i)+UP*(.27+.38*(i%4))-d*.32).normalized()
		var speck := p+ray*(.28+.6*throw)*size-UP*t*t*size*.92
		if ice:
			canvas._rod(speck-ray*.29*fade,speck,.12*fade,tone,Shape.CRYSTAL)
		elif fire and i%2==0:
			canvas._rod(p+ray*.13,speck+UP*.3,.41*fade,tone,Shape.FLAME_JET)
		else:
			canvas._streak(speck,speck+ray*(.13+fade*.18),.13*fade,WHITE if i%3==0 else tone,fade)
