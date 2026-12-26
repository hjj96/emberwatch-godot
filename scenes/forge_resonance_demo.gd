extends "res://scenes/forge_field.gd"
## One rewindable illustration per attack, independent of the live session.
const MOTION = preload("res://scenes/forge_motion.gd")
const RESONANCE = preload("res://scenes/forge_resonance.gd")
const RELEASE := .43
const HIT := 1.18
var tint: String
var row: Dictionary
var rig: Dictionary
var port: Vector3
var flight: Node3D
var pivot: Vector3

func _grove() -> void:
	super._grove()
	# Leave room for the tall frames and the crest of the whale's flight.
	var camera := get_viewport().get_camera_3d()
	camera.size = 8.6
	camera.position.y += .57

func _mount() -> void:
	row = {"node":tower,"forge_id":kind,"ammo":6}
	rig = MOTION.fit(row)
	rig.cycle = 2.4
	port = tower.to_global(rig.port)
	if kind in [94,95]:
		rig.flight = HIT-RELEASE
		pivot = Vector3(0,2.59 if kind==94 else 2.5,0)
		flight = Node3D.new()
		add_child(flight)
		for key in (["Whale"] if kind == 94 else ["Phoenix","Wing","Twin"]):
			flight.add_child(rig[key].duplicate())

func _flight(t: float) -> void:
	var u := clampf((t-RELEASE)/(HIT-RELEASE),0,1)
	var rise := t-HIT-1.62
	var reborn := kind==95 and rise>0
	flight.visible = (t>=RELEASE and t<HIT) or reborn
	if not flight.visible: return
	var aim := TARGET+UP*.68
	var p := tower.to_global(pivot).lerp(aim,u)+UP*(4.1*u*(1-u))
	var scale_factor := 1.18
	if reborn:
		p += UP*rise*4
		scale_factor *= maxf(.01,smoothstep(0,.35,rise))
	var yaw := lerpf(tower.rotation.y,-PI*.5+float(rig.bias),smoothstep(0,.4,u))
	var basis_flight := Basis(NEAR,.43-u*.87 if not reborn else .46)*Basis(UP,yaw)
	basis_flight = basis_flight.scaled(Vector3.ONE*scale_factor)
	flight.transform = Transform3D(basis_flight,p-basis_flight*pivot)
	if kind==95:
		var spread := MOTION.phoenix_wings(.51*sin((t-RELEASE)*16.0))
		flight.get_child(1).transform = spread[0]
		flight.get_child(2).transform = spread[1]
	_shine(p,2.1,tint)

func setup(id: int) -> void:
	tint = RESONANCE.COLORS[id-66]
	super.setup(id)

func _foe(index: int) -> Vector3:
	return actors[index].root.position

func _strike(index: int, age: float) -> void:
	if age < 0 or age > .55: return
	var actor: Node3D = actors[index].root
	var kick := sin(PI*age/.55)
	actor.rotation.z = -.42*kick
	actor.position.x += .27*kick
	_burst(actor.position,age,tint)

func _wave(p: Vector3, age: float, reach: float) -> void:
	if age < 0 or age > .68: return
	var radius := (.05+age)*reach/.73
	_halo(p,radius,tint)
	_halo(p+UP*.11,radius*.92,SNOW)

func _disc(p: Vector3, angle: float, radius: float, teeth: int) -> void:
	_fx(_ring,p,Vector3(radius,3.8,radius),tint)
	_fx(_ball,p,Vector3(radius*.91,.15,radius*.91),"334866",false)
	_orb(p,.145,GOLD)
	for i in teeth:
		var a := i*TAU/teeth+angle
		_fx(_spire,p+_dir(a)*radius,Vector3(.1,.36,.1),SNOW,true,Vector3(0,-a,-1.23))

func _sweep(start: Vector3, t: float) -> void:
	var age := t-HIT
	var u := clampf((t-RELEASE)/(HIT-RELEASE),0,1)
	var back := smoothstep(.5,1.52,age)
	var end := _foe(3)+FORWARD*.78
	var travel := u-back
	var p := start.lerp(end,travel)
	if kind in [66,68]:
		for i in [0,3]:
			_strike(i,age+.33 if i==0 else age)
			_strike(i,age-1.11 if i==0 else age-.69)
		if back >= 1: return
		if kind == 68:
			_line(start,p,.052,"ffc36f")
			_line(p-FORWARD*.86,p,.14,"653424")
			_fx(_spire,p,Vector3(.21,.67,.21),SNOW,true,Vector3(0,0,-1.57))
		else:
			_disc(p,t*10,.46,9)
	elif kind == 69:
		p = start.lerp(TARGET+UP*.54,u)+UP*(6*u*(1-u))
		if age < 2.26:
			_disc(p,t*5,1.34,12)
			_fx(_ball,p,Vector3(1.23,.56,1.23),"8c7669",false)
		for j in 4:
			_wave(TARGET,age-j*.5,1.3+j*.31)
			_strike(j,age-j*.5)
	elif kind == 76:
		for side in [-1,1]:
			if age<.68:
				_disc(start.lerp(_foe(0),u)+NEAR*float(side)*(2.2*sin(PI*u)-maxf(age,0)*1.6),t*side*15,.54,9)
		_strike(0,age)
		_wave(_foe(0),age,1.8)
	else:
		if kind == 70:
			p = start.lerp(_foe(0),u)
			if age < 1.16: _disc(p,t*9,.52,8)
			for i in 3: _strike(i,age-.38*i)
			_wave(p,age-1.16,2.4)
			_burst(p,age-1.16,tint)
		else:
			if age < .67:
				_orb(p,.48,"233550",false)
				_disc(p,t*14,.52,7)
			for j in 3:
				var progress := clampf((age+.36-.15*j)/.47,0,1)
				if progress > 0 and progress < 1:
					for side in [-1,1]:
						var q := _foe(0)+FORWARD*(j*1.67)+NEAR*float(side)*progress*2.7
						_line(q,q-NEAR*float(side)*.56,.116,tint)
				_strike(j,age+.17-.15*j)

func _leap(start: Vector3,t: float) -> void:
	var points := [0,1,2,3] if kind == 72 else [0,2,1]
	var a := start
	for j in points.size():
		var id: int = points[j]
		var b := _foe(id)
		var time := t-HIT-.4*j
		var u := clampf(1+time/(.75 if j==0 else .4),0,1)
		if u>0 and u<1:
			var p := a.lerp(b,u)+UP*sin(u*PI)*.5
			if kind == 72:
				var r := .33+j*.088
				for l in 7:
					var v := p+_dir(t*11+l*.41)*r
					_line(v,p+_dir(t*11+(l+1)*.41)*r,.143,tint)
			else:
				_disc(p,t*13,.35,5)
		_strike(id,time)
		a = b
	_wave(a,t-HIT-.4*(points.size()-1),2.1)

func _chime(start: Vector3, t: float) -> void:
	var age := t-HIT
	if kind == 86:
		if age<2.34:
			_halo(TARGET,3.16,tint)
			for j in 4:
				_orb(_foe(j)+UP*1.1,.14,tint)
		_wave(TARGET,age-2.34,3.7)
		for j in 4: _strike(j,age-2.34)
		return
	var repeats := 2 if kind in [77,84] else 4 if kind==79 else 1
	for j in repeats:
		var beat := age-.62*j
		if kind==84:
			if beat>-.57 and beat<.22:
				for side in [-1,1]:
					var offset := NEAR*float(side)*(1.26 if j==0 else absf(beat)*2.1)
					_arc(start+offset,_foe(3)+offset,t)
		elif kind==79:
			_wave(TARGET,beat,3.57)
		else:
			var center := Vector3(start.x,.55,start.z) if j==0 else _foe(3)
			_wave(center,beat+.49,7.83 if j==0 else 4.52)
		for i in RESONANCE.LIMIT[kind]: _strike(i,beat-.081*i)

func _strings(t: float) -> void:
	var age := t-HIT
	if kind==78:
		var middle := _foe(0)+FORWARD*(1.9*smoothstep(-.4,.43,age))
		if age<.65:
			_line(middle-NEAR*2.35,middle+NEAR*2.35,.098,tint)
		for j in 3:
			_strike(j,age-j*.145)
			_wave(_foe(j),age-j*.145,1.15)
		return
	for j in 3:
		var a := _foe(j)
		var b := _foe(j+3)
		var pull := smoothstep(-.47,0,age)
		var midpoint := (a+b)*.5+UP*(1.9*(1-pull)+.33*sin(t*34))
		if age<1.6:
			_line(a,midpoint,.056,tint)
			_line(b,midpoint,.056,tint)
		_strike(j,age-.17*j)
		_strike(j+3,age-.17*j-.49)
	if kind==95:
		var flare := age-1.62
		_burst(TARGET,flare,tint)
		_wave(TARGET,flare,4.2)

func _chain(t: float) -> void:
	var age := t-HIT
	var anchor := TARGET+UP*(.24+maxf(-age,0)*7.5)
	if kind == 87 and age<1.84:
		_line(anchor,anchor+UP*1.4,.19,"273e5f")
		_line(anchor-NEAR*.72,anchor+NEAR*.72,.23,GOLD)
	for j in 3:
		var a := TARGET+UP*.25
		var b := a+_dir(j*TAU/3)*3.35*smoothstep(0,.35,age)
		if kind == 94:
			a = Vector3(.3+1.68*j,.25,-2.61)
			b = a+NEAR*5.22*smoothstep(0,.35,age)
		if age>0 and age<1.84:
			_line(a,b,.12,"493621")
			for i in 11: _orb(a.lerp(b,i*.1),.115,GOLD)
			if age>.46 and sin(t*15+j)>-.31: _arc(a,b,t+j)
	if kind == 94:
		var u := smoothstep(.05,1.15,age)
		for j in 3:
			var actor: Node3D = actors[j].root
			var impact := _foe(j+3)
			var spread := smoothstep(1.09,1.51,age)
			actor.position = actor.position.lerp(impact,u)+UP*sin(u*PI)*2.65-FORWARD*spread*.94
			actors[j+3].root.position.x += .74*spread
			actor.rotation.z = u*TAU
			actors[j].shadow.visible = u<.1
		_wave(_foe(3),age-1.14,3.81)
	for j in actors.size(): _strike(j,age-.77-.14*j)

func _salvo(start: Vector3,t: float) -> void:
	var count := 6 if kind == 80 else 3 if kind == 89 else mini(actors.size(),RESONANCE.LIMIT[kind])
	for j in count:
		var p := _foe(j)
		var delay := .11*j
		if kind in [71,74]: delay = .49 if j else 0
		if kind == 91: delay = .44*(j%3)
		var age := t-HIT-delay
		var u := clampf(1+age/.75,0,1)
		var source := start
		if kind==71 and j>0: source = _foe(0)
		if kind==85: source = p+UP*4
		if kind==92 and j>2: source = p+FORWARD*3
		var q := source.lerp(p,u)
		if kind in [73,81,83,89]: q += UP*(u*(1-u)*7)
		if u>0 and u<1:
			var tail := q+(source-q).normalized()*.44
			_line(q,tail,.112,tint)
			_orb(q,.14+j*.008,tint)
		if j < RESONANCE.LIMIT[kind]: _strike(j,age)
		if kind==89:
			if t>HIT+.24 and t<HIT+1.39: _line(p,_foe((j+1)%3),.1,tint)
		elif kind==88:
			var radius := 1.0-smoothstep(.03,1.05,age)
			if radius>0 and age>0:
				_line(TARGET,TARGET.lerp(p,radius),.18,"399141")
				_fx(_spire,TARGET.lerp(p,radius),Vector3(.24,2.42,.24),tint)
		elif kind in [73,81,83,91]: _wave(p,age+.04,1.1)
		elif kind==74 and age>0 and age<.49: _arc(p,_foe(0),t)
		elif kind==92:
			if age<0: _line(q+NEAR*.81,q-NEAR*.81,.12,ICE)
			else: _wave(p,age,1.1)
	if kind==89: _wave(TARGET,t-HIT-.71,2.3)

func _perform(t: float) -> void:
	# Sample the same moving joints as the field model at any seek position.
	rig.shot = RELEASE
	rig.done = false
	MOTION.tick(row,t)
	if flight: _flight(t)
	var start := port
	if t<RELEASE: return
	_shine(start,maxf(0,2.3-10*(t-RELEASE)),tint)
	match kind:
		66,68,69,70,76,90: _sweep(start,t)
		72,75: _leap(start,t)
		67,77,79,84,86: _chime(start,t)
		78,93,95: _strings(t)
		87,94: _chain(t)
		_: _salvo(start,t)
