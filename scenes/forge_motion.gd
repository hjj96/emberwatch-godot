extends RefCounted
## Traverse, release and reload are sampled on the siege clock. No wall-clock
## tweens or combat timers here. A placed model owns the pose, the shared
## geometry is immutable. A level change carries over only the weapon bearing.

const PARTS = preload("res://scenes/forge_parts.gd")
const TRIM = preload("res://scenes/forge_trim.gd")
const KEY := &"forge_motion"
const STANDARD := {"turret":1,"catapult":2,"cannon":3}
const TURN_RATE := PI # radians per second
const TURN_ACCEL := TURN_RATE * 8.0
const MYTHIC_FLIGHT := .62
const WHALE_DIVE := .57
const PHOENIX_BURST := .65
const ECLIPSE_SECONDS := 1.60 # warning, ray and fading aftershock
const AIM_EPSILON := .000002 # only absorb the Node3D float round trip
const ROTATING := [17,19,32,34,44,57]
const SIGNAL_GAP := .4
const FIREWORK_LEAD := .01
const FIREWORK_STEP := .36
const HAMMER_OUT := .58
const HAMMER_BACK := .48
const HOLD_BEARING := {29:SIGNAL_GAP,50:FIREWORK_LEAD+4*FIREWORK_STEP,
	61:HAMMER_OUT+HAMMER_BACK,63:.58,64:.58,65:1.58}
const WHEEL_AXIS := Vector3(.535,.19,-.823)
const MILL_AXIS := Vector3(.54,.15,-.82)
const PORTAL_AXIS := Vector3(.58,.11,-.81)
const BURSTS := {16:3,26:5,39:5,40:3}
# Mouths in unscaled model coordinates. A carried projectile supplies its
# own origin. Default bolts/arms/bells share the same exported chassis.
const PORTS := {
	1:Vector3(0,1.49,-.60), 2:Vector3(0,1.51,-.65), 3:Vector3(0,1.26,-1.05),
	16:Vector3(0,1.81,-.96), 17:Vector3(0,1.77,-.14), 18:Vector3(0,1.81,-.71),
	19:Vector3(0,3.09,0), 20:Vector3(0,1.65,-1.19), 26:Vector3(0,1.43,-1.37),
	27:Vector3(0,1.32,-1.14), 28:Vector3(0,2.25,-.32), 29:Vector3(.34,1.9,-.44),
	30:Vector3(0,1.44,-.95), 31:Vector3(0,1.78,-1.21), 32:Vector3(0,1.94,-.11),
	33:Vector3(0,2.94,-.53), 34:Vector3(0,2.8,0), 39:Vector3(0,1.43,-1.37),
	40:Vector3(0,1.43,-1.4), 41:Vector3(0,1.3,-1.21), 42:Vector3(0,1.53,-1.1),
	43:Vector3(.03,2.24,-.86), 44:Vector3(0,2.15,0), 47:Vector3(0,2.03,-1.12),
	48:Vector3(0,1.39,-1.24), 49:Vector3(0,2.66,0), 50:Vector3(0,2.5,-.4),
	57:Vector3(0,2.03,0), 58:Vector3(.2,2.69,-.14), 59:Vector3(0,2.3,-.28),
	60:Vector3(0,1.37,-1.06), 63:Vector3(.08,2.47,-1.21), 65:Vector3(.87,1.91,-.685),
	66:Vector3(0,2.11,-.23), 67:Vector3(-.09,1.62,-.54), 68:Vector3(.58,2.86,-1.08),
	69:Vector3(0,2.52,-.26), 70:Vector3(0,2.20,-.68), 71:Vector3(.26,2.43,-.51),
	72:Vector3(-.11,2.33,-.12), 73:Vector3(.12,2.23,-1), 74:Vector3(0,2.80,.13),
	75:Vector3(0,2.29,-.36), 76:Vector3(0,2.14,-.27), 77:Vector3(0,2.14,-.35),
	78:Vector3(0,2.08,-.09), 79:Vector3(-.05,2.35,-.19), 80:Vector3(0,2.25,.07),
	81:Vector3(0,2.71,-.10), 82:Vector3(-.14,2.42,-.34), 83:Vector3(0,2.61,-.18),
	84:Vector3(0,2.59,-.11), 85:Vector3(-.02,2.12,-.16), 86:Vector3(0,1.83,-.27),
	87:Vector3(-.08,2.53,-.23), 88:Vector3(-.04,2.54,-.54), 89:Vector3(-.15,2.60,-.89),
	90:Vector3(0,2.46,-.61), 91:Vector3(-.03,1.82,-.57), 92:Vector3(-.04,2.43,-.51),
	93:Vector3(0,2.30,-.10), 94:Vector3(1.37,2.85,-.54), 95:Vector3(-.04,2.95,-.84)
}

static func _id(row: Dictionary) -> int:
	var id := int(row.get("forge_id",0))
	return id if id > 3 else int(STANDARD.get(row.get("type",""),id))

static func fit(row: Dictionary) -> Dictionary:
	var model := row.get("node") as Node3D
	if not is_instance_valid(model): return {}
	if model.has_meta(KEY):
		var existing: Dictionary = model.get_meta(KEY)
		if existing.id in [2,3]: row.head = existing.head
		return existing
	var id := _id(row)
	if id < 1 or id > PARTS.LAST_TOWER: return {}
	var rig := PARTS.install(model,id)
	if rig.is_empty(): return rig
	if id in [2,3]: row.head = rig.head
	rig.shot = -100.0
	rig.step = .12
	rig.cycle = 1.0
	rig.salvo_scale = 1.0
	rig.loaded = true
	rig.done = false
	rig.volley = false
	rig.turn_rate = 0.0
	rig.port = _port(rig)
	rig.bias = _bias(id)
	TRIM.install(model,rig)
	model.set_meta(KEY,rig)
	return rig

static func _port(rig: Dictionary) -> Vector3:
	var id: int = rig.id
	if PORTS.has(id): return PORTS[id]
	if rig.has("Round") and rig.Round.name == &"Payload":
		return rig.rest.origin
	if id in PARTS.SLINGS:
		var mesh: Mesh = rig.Round.mesh
		return mesh.get_aabb().get_center()
	if id in PARTS.BOWS: return Vector3(0,1.57,-1.04)
	return Vector3(0,1.26,-1.11)

static func _bias(id: int) -> float:
	var axis := Vector3.FORWARD
	match id:
		17: axis = MILL_AXIS
		32: axis = WHEEL_AXIS
		44: axis = PORTAL_AXIS
		43: axis = Vector3(.74,0,-.67) # bent neck, eyes offset from the tongue
		58,63,65,68,71,82,89,94: axis = PORTS[id]
	return atan2(axis.x,-axis.z)

static func _yaw(model: Node3D, rig: Dictionary, heading: Vector2) -> float:
	if heading.is_zero_approx(): return rig.head.rotation.y
	return wrapf(atan2(-heading.x,-heading.y) - model.global_rotation.y + rig.bias,-PI,PI)

static func aligned(row: Dictionary, heading: Vector2) -> bool:
	return near_heading(row,heading,0.0)

static func near_heading(row: Dictionary, heading: Vector2, dt: float) -> bool:
	var rig := fit(row)
	if rig.is_empty() or rig.volley or heading.is_zero_approx(): return false
	return absf(angle_difference(rig.head.rotation.y,_yaw(row.node,rig,heading))) <= TURN_RATE*dt+AIM_EPSILON

static func idle(row: Dictionary) -> void:
	var rig := fit(row)
	if not rig.is_empty(): rig.turn_rate=0.0

# Shortest arc, with acceleration at pickup and braking before the stop.
# The frame that reaches the target may fire. A shot never turns the model.
static func track(row: Dictionary, heading: Vector2, dt: float) -> bool:
	var rig := fit(row)
	if rig.is_empty() or rig.volley or heading.is_zero_approx(): return false
	var head: Node3D = rig.head
	var yaw := head.rotation.y
	var gap := angle_difference(yaw,_yaw(row.node,rig,heading))
	if absf(gap)<=AIM_EPSILON:
		rig.turn_rate=0.0
		return true
	if dt<=0.0: return false
	var step := minf(dt,.05)
	var desired := signf(gap)*minf(TURN_RATE,sqrt(2.0*TURN_ACCEL*absf(gap)))
	var speed := move_toward(float(rig.turn_rate),desired,TURN_ACCEL*step)
	var travel := speed * step
	if travel*gap>0.0 and absf(travel)>=absf(gap):
		head.rotation.y = wrapf(yaw+gap,-PI,PI)
		rig.turn_rate = gap/step
		return true
	rig.turn_rate = speed
	head.rotation.y = wrapf(yaw+travel,-PI,PI)
	return false

# Predict a firing line for target selection without rotating any nodes.
static func muzzle(row: Dictionary, heading: Vector2) -> Vector3:
	var rig := fit(row)
	if rig.is_empty():
		const Platform = preload("res://scenes/forge_platform.gd")
		return Vector3(row.get("x",0.0),float(row.get("mount_y",0.0))+Platform.HEIGHT+1.49*Platform.FIELD_SCALE,row.get("z",0.0))
	var model: Node3D = row.node
	return model.to_global(Basis(Vector3.UP,_yaw(model,rig,heading)) * rig.port)

# Preserve the original cadence until a volley would hold the bearing past
# reload. Combat and the rig sample the same clock once, at launch.
static func salvo_scale(id: int, cooldown: float) -> float:
	var hold: float = ECLIPSE_SECONDS if id==65 else HOLD_BEARING.get(id,0.0)
	return minf(1.0,cooldown/hold) if hold>0.0 else 1.0

static func burst_step(id: int, heat: int, cooldown: float) -> float:
	var step := .16 if id==40 else .12-.02*heat
	return minf(step,cooldown/BURSTS[id])

static func fire(row: Dictionary, heading: Vector2, now: float, cooldown: float) -> Vector3:
	if not aligned(row,heading): return Vector3.INF
	var rig := fit(row)
	var source: Vector3 = row.node.to_global(Basis(Vector3.UP,rig.head.rotation.y) * rig.port)
	rig.shot = now
	if rig.id == 94: rig.flight = MYTHIC_FLIGHT + WHALE_DIVE
	if rig.id == 95: rig.flight = MYTHIC_FLIGHT + PHOENIX_BURST*2
	rig.turn_rate = 0.0
	if BURSTS.has(rig.id):
		rig.step = burst_step(rig.id,int(row.get("forge_heat",0)),cooldown)
	rig.salvo_scale = salvo_scale(rig.id,cooldown)
	rig.cycle = cooldown if BURSTS.has(rig.id) or rig.id==43 else maxf(.2,cooldown)
	rig.done = false
	tick(row,now)
	return source

static func tick(row: Dictionary, now: float) -> void:
	var r := fit(row)
	if r.is_empty(): return
	var loaded := int(row.get("ammo",1)) > 0
	var age := now - float(r.shot)
	if age < 0:
		r.shot = -100.0
		age = 100.0
		r.done = false
	var id: int = r.id
	if r.done and not r.volley and r.loaded == loaded and id not in ROTATING: return
	var u := minf(1,age / r.cycle)
	# Delayed shots use the launch bearing captured by the same salvo.
	var hold: float = HOLD_BEARING.get(id,0.0)*r.salvo_scale
	r.volley = age+.000001<hold or (BURSTS.has(id) and age<(BURSTS[id]-1)*r.step)
	r.loaded = loaded
	r.done = u >= 1.0
	TRIM.charge(r,age,u)
	if id >= PARTS.FIRST_JOINTED:
		_jointed(r,age,u)
	elif id in PARTS.BOWS:
		_bow(r,age,u)
	elif id in PARTS.SLINGS:
		_sling(r,age,u)
	elif r.has("Barrel"):
		_cannon(r,age,u)
	else:
		_special(r,age,u,now)

static func _pivot(center: Vector3, axis: Vector3, angle: float) -> Transform3D:
	var b := Basis(axis.normalized(),angle)
	return Transform3D(b,center - b*center)

static func _pulse(age: float, end: float) -> float:
	if age <= 0 or age >= end: return 0
	return smoothstep(0,end*.2,age) * (1.0 - smoothstep(end*.2,end,age))

# The cord is stretched only lengthwise. Its two ends stay attached to
# the rotated limb and the travelling nock even on non-standard bows.
static func _limb(part: Node3D, cord: Node3D, side: float, pivot: Vector3, tip: Vector3, nock: Vector3, draw: float) -> void:
	tip.x *= side
	part.transform = _pivot(pivot,Vector3.UP,side*.21*draw)
	var moving_nock := nock + Vector3.FORWARD*(1.12*nock.z*draw)
	var old := tip-nock
	var span := part.transform*tip-moving_nock
	var stretch := Basis.from_scale(Vector3(span.length()/old.length(),1,1))
	var align := Basis(Quaternion(Vector3.RIGHT,span.normalized())) * stretch * Basis(Quaternion(old.normalized(),Vector3.RIGHT))
	cord.transform = Transform3D(align,moving_nock - align*nock)

static func _bow(r: Dictionary, age: float, u: float) -> void:
	var id: int = r.id
	var height := 1.07 if id == 1 else 0.0
	var dims := Vector2.ONE
	match id:
		18: dims = Vector2(.88,.92)
		20: dims = Vector2(1.04,.94)
		31: dims = Vector2(.88,1.19)
		33: dims = Vector2(.82,.90)
	var peak := minf(.067,r.cycle*.16)
	var draw := smoothstep(0,peak,age)*(1.0-smoothstep(.22,.80,u))
	if id == 16:
		var pulse := minf(.1,r.step)
		draw -= .35*(_pulse(age-r.step,pulse)+_pulse(age-2*r.step,pulse))
	var hinge := Vector3(0,1.52-height,-.36*dims.y)
	var tip := Vector3(1.35*dims.x,1.65-height,.23*dims.y)
	var nock := Vector3(0,1.55-height,.55*dims.y)
	_limb(r.Left,r.CordL,-1,hinge,tip,nock,draw)
	_limb(r.Right,r.CordR,1,hinge,tip,nock,draw)
	r.Stock.position.z = .056*_pulse(age,minf(.21,r.cycle))
	if id==33:
		for j in 3:
			var snake: Node3D = r[["SnakeR","Snake","SnakeL"][j]]
			snake.transform = _pivot(Vector3(0,1.7,.48),Vector3.RIGHT,-.21*_pulse(age-j*.23,.43))
		return
	if id == 16:
		for j in 3:
			var bolt: Node3D = r[["RoundL","Round","RoundR"][j]]
			var load_at := .51+.1*j
			bolt.visible = age<r.step*j or (u>load_at and r.loaded)
			bolt.position.z = .33*(1.0-smoothstep(load_at,load_at+.16,u)) if u>load_at else 0.0
		return
	# Seat a real, full-sized bolt down into the rail as the bow cocks.
	r.Round.visible = r.loaded and u>.58
	var ramp := 1.0-smoothstep(.58,.88,u)
	r.Round.transform = r.rest
	if r.Round.visible: r.Round.position += Vector3(0,.29,.19)*ramp

static func _sling(r: Dictionary, age: float, u: float) -> void:
	var angle := 1.08*smoothstep(0,.123,age)*(1.0-smoothstep(.18,.66,u))
	angle -= .067*_pulse((u-.64),.13)
	if r.id == 2:
		# The original catapult already has an arm joint, including its
		# branch upgrades and the loaded stone as descendants.
		r.Arm.rotation.x = angle + .38 * (1.0-smoothstep(0,.123,age))
	else:
		r.Arm.transform = _pivot(PARTS.AXLE,Vector3.RIGHT,angle)
	r.Round.visible = r.loaded and u>.69
	r.Round.transform = r.rest
	if r.Round.visible:
		r.Round.position.y += .44*(1.0-smoothstep(.69,.85,u)) + .065*_pulse(u-.84,.09)

static func _cannon(r: Dictionary, age: float, u: float) -> void:
	var id: int = r.id
	var recoil := _pulse(age,minf(.38,r.cycle*.52))
	if BURSTS.has(id):
		recoil = 0
		for i in BURSTS[id]:
			recoil += _pulse(age-i*r.step,minf(r.step*1.25,r.cycle-i*r.step))
	var shift := Vector3.BACK*(.23*recoil)
	if id == 28: shift = Vector3(0,-.17,.052)*recoil
	if id == 29:
		var second: float = SIGNAL_GAP*r.salvo_scale
		shift = Vector3(0,-.085,.08)*(recoil+_pulse(age-second,minf(.31,r.cycle-second)))
		r.RoundL.visible = age<second or (r.loaded and u>.74)
		r.RoundL.position = shift
		if u>.74 and age>=second: r.RoundL.position += Vector3(.06,-.41,.46)*(1.0-smoothstep(.74,.97,u))
	if id == 50:
		# Stagger the five rockets with the barrage, then feed them from
		# their own tubes in the same order during the cooldown.
		var kick := 0.0
		for i in 5:
			var rocket: Node3D = r["Rocket%d" % i]
			var launch: float = (FIREWORK_LEAD+FIREWORK_STEP*i)*r.salvo_scale
			var rearm := .63+.047*i
			kick += _pulse(age-launch,minf(.29*r.salvo_scale,r.cycle-launch))
			rocket.visible = age<launch or (r.loaded and u>rearm)
			var rail := Vector3(.768-.385*i,1,.66-.432*i).normalized()
			rocket.position = -rail*(.39*(1.0-smoothstep(rearm,rearm+.13,u))) if u>rearm and age>=launch else Vector3.ZERO
		shift = Vector3(0,-.09,.03)*kick
		for i in 5: r["Rocket%d" % i].position += shift
	if id == 3:
		# The glowing heart, barrel and upgrades share the original bell.
		r.head.position = Vector3.UP*.96 + r.head.basis * shift
	else:
		r.Barrel.position = shift
	if r.has("Charge"):
		r.Charge.visible = r.loaded and u>.64
		if id!=3: r.Charge.position = shift
	if r.has("Round"):
		r.Round.visible = r.loaded and u>.65
		r.Round.transform = r.rest
		if r.Round.visible:
			var feed := 1.0-smoothstep(.65,.89,u)
			var insert := Vector3.BACK*.46
			if id == 28: insert = Vector3(0,-.55,.27)
			if id == 29: insert = Vector3(-.06,-.41,.46)
			r.Round.position += insert * feed
	match id:
		26,39,40:
			var phase := smoothstep(0,minf(r.cycle,BURSTS[id]*r.step+.13),age)
			r.Rotor.transform = _pivot(Vector3(0,1.39,-.63),Vector3(0,.06,-1),TAU*phase)
			r.Rotor.position += shift
		30:
			r.Rotor.transform = _pivot(r.port,Vector3.BACK,TAU*smoothstep(0,.72,u))
			r.Rotor.position += shift
		41:
			r.Jaw.transform = _pivot(Vector3(0,1.2,-.41),Vector3.RIGHT,-.39*_pulse(age,.88))
			r.Jaw.position += shift
		47:
			for j in 3:
				var head: Node3D = r[["HydraR","Hydra","HydraL"][j]]
				head.transform = _pivot(Vector3(0,1.45,.38),Vector3.RIGHT,.15*_pulse(age-.12*j,.45))
				head.position += shift
		59:
			r.Orbit.transform = _pivot(r.port,Vector3(.25,1,-.28),TAU*smoothstep(0,.9,u))
			r.Orbit.position += shift
		60:
			r.Glass.transform = _pivot(Vector3(.03,2.27,.14),Vector3(.58,0,.81),TAU*smoothstep(0,.76,u))
			r.Glass.position += shift

static func _special(r: Dictionary, age: float, u: float, now: float) -> void:
	var lift := _pulse(age,minf(r.cycle,.7*r.salvo_scale))
	match r.id:
		17,32,44:
			var axis := MILL_AXIS if r.id==17 else (WHEEL_AXIS if r.id==32 else PORTAL_AXIS)
			var speed := 1.58 if r.id==17 else .70
			var turn := fposmod(now*speed,TAU)+TAU*smoothstep(0,minf(.92,r.cycle*.8),age)
			r.Rotor.transform = _pivot(r.port,axis,turn)
		19:
			r.Spark.position.y = .06*sin(3*now)+.23*lift
			r.Coil.rotation.y = fposmod(now*.63,TAU)+TAU*smoothstep(0,.73,u)
		34:
			r.Orb.rotation.y = fposmod(now*.88,TAU)+TAU*smoothstep(0,.72,u)
			r.Orb.position.y = .055*sin(now*2.9)+.23*lift
		43:
			r.Snake.transform = _pivot(Vector3(.1,1,-.1),Vector3(.67,0,.74),-.21*lift)
		49:
			r.Crown.transform = _pivot(Vector3(0,1.33,0),Vector3.RIGHT,.15*lift)
		57:
			r.Lava.position.y = .095*sin(now*3.2)+.55*_pulse(age,.65)+.39*_pulse(age-.55,.74)
		58:
			r.Crown.rotation.y = .19*sin(age*15)*(1.0-smoothstep(0,1.33,age))
		61,62,64:
			r.Cradle.position.y = -.086*lift
			r.Spark.position.y = .23*lift
			var return_time: float = HOLD_BEARING[61]*r.salvo_scale if r.id==61 else minf(1.31,r.cycle*.71)
			r.Round.visible = r.loaded and age+.000001>=return_time
			r.Round.transform = r.rest
			if r.Round.visible:
				if r.id!=61:
					var grow := smoothstep(return_time,minf(r.cycle,return_time+.39),age)
					r.Round.scale *= maxf(.01,grow)
					r.Round.position.y -= (1.0-grow)*1.12
				var bounce := _pulse(age-return_time,minf(.29,r.cycle-return_time))
				r.Round.position.y -= .13*bounce
				r.Cradle.position.y -= .085*bounce
		65:
			r.Wolf.transform = _pivot(Vector3(0,1.3,0),Vector3(-r.port.z,0,r.port.x),.20*lift)

# Rigid joints use the handoff coordinates baked into each GLB. The spindle
# always stays on the deck. Apply an absolute pose for pause and replay.
static func _jointed(r: Dictionary, age: float, u: float) -> void:
	var kick := _pulse(age,minf(.43,r.cycle*.76))
	var sway := sin(17.0*age)*(1.0-smoothstep(0,.84,u))*(1.0-smoothstep(.12,1.1,age))
	var spin := TAU*smoothstep(0,.79,u) if u<.79 else 0.0
	match r.id:
		66:
			r.Saw.transform = _pivot(Vector3(0,2.112,0),Vector3(.129,.14,-.982),spin*2.0)
		67:
			r.Bell.transform = _pivot(Vector3(0,2.55,0),Vector3(.978,0,-.208),.42*sway)
		68:
			r.Winch.transform = _pivot(Vector3(0,1.808,.27),Vector3.RIGHT,spin*2.0)
			_feed(r.Hook,r.loaded,u,Vector3.UP*.29)
		69:
			r.Mill.transform = _pivot(Vector3(0,2.29,0),Vector3(-.101,.738,-.667),spin)
		70,90:
			var center := Vector3(0,2.193,0) if r.id==70 else Vector3(.04,2.442,.05)
			r.Mine.transform = _pivot(center,Vector3.UP,spin*2.0)
			r.Mine.position.y += .14*kick
		71:
			var root := Vector3(0,2.266,.32)
			var axle := Vector3(.921,0,.391)
			r.Upper.transform = _pivot(root,axle,-.34*kick)
			r.Lower.transform = _pivot(root,axle,.34*kick)
		72:
			r.Moon.transform = _pivot(Vector3(-.107,2.328,0),Vector3(-.03,.16,-.987),spin)
		73:
			r.Bowl.transform = _pivot(Vector3(0,2.205,0),Vector3.RIGHT,-.31*kick)
		74:
			r.Arc.position.y = .17*kick
			r.Arc.position.z = .09*sway
		75:
			r.Blade.transform = _pivot(Vector3(0,2.245,0),Vector3(-.158,.288,-.945),spin*2.0)
		76:
			r.Saw.transform = _pivot(Vector3(.489,2.033,.088),Vector3(-.148,.223,-.964),spin)
			r.Twin.transform = _pivot(Vector3(-.489,2.246,-.088),Vector3(-.316,.223,-.922),-spin)
		77:
			r.Mallet.transform = _pivot(Vector3(-.68,1.615,-.59),Vector3.RIGHT,.29*kick)
			r.Gong.transform = _pivot(Vector3(0,2.61,-.10),Vector3.RIGHT,.12*sway)
		78:
			r.Strings.position.z = .048*sway
		79:
			r.Stick.transform = _pivot(Vector3(.93,2.14,-.17),Vector3.BACK,.36*kick)
			r.Twin.transform = _pivot(Vector3(-.87,2.14,.36),Vector3.BACK,-.36*_pulse(age-.14,.31)*(1.0-u))
		80:
			r.Pipes.position.y = -.13*kick
		81:
			r.Spores.position.y = .35*kick
		82:
			r.Skull.transform = _pivot(Vector3(0,2.38,0),Vector3.RIGHT,-.26*kick)
			r.Skull.position.y += .16*kick
		83:
			r.Flame.position.y = .22*kick
		84:
			r.Fork.transform = _pivot(Vector3(.32,1.78,-.08),Vector3.BACK,.075*sway)
			r.Twin.transform = _pivot(Vector3(-.32,1.78,.08),Vector3.BACK,-.075*sway)
		85:
			r.Chimes.transform = _pivot(Vector3(0,2.49,-.06),Vector3(.97,0,-.24),.32*sway)
		86:
			r.Bell.transform = _pivot(Vector3(.393,2.21,-.069),Vector3.RIGHT,.38*sway)
			r.Twin.transform = _pivot(Vector3(-.393,2.21,.069),Vector3.RIGHT,-.31*sway)
		87:
			r.Anchor.position.y = .42*kick
		88:
			r.Bloom.transform = _pivot(Vector3(.10,2.345,.05),Vector3(-.262,.326,-.909),.34*sway)
		89:
			r.Head.transform = _pivot(Vector3(0,1.35,0),Vector3.RIGHT,.064*kick)
			_feed(r.Star,r.loaded,u,Vector3(.06,.17,.37))
		91:
			r.Mask.transform = _pivot(Vector3(0,1.57,-.16),Vector3.RIGHT,-.18*sway)
		92:
			r.King.position.y = .27*kick
		93:
			var center := Vector3(.46,1.80,-.04)
			var axis := Vector3(-.21,.28,-.94)
			r.Wing.transform = _pivot(center,axis,.34*sway)
			r.Twin.transform = _pivot(center*Vector3(-1,1,1),axis,-.34*sway)
		94,95:
			# The world and journal projectiles own the creature in flight.
			# Leave the socket in place and bring back the full assembly together.
			var flight := minf(float(r.get("flight",0.0)),r.cycle*.7)
			var active: bool = r.loaded and age>=flight
			var settle := _pulse(age-flight,minf(.40,r.cycle*.29))
			r.Head.position.y = -.072*kick
			if r.id==94:
				r.Whale.visible = active
				r.Whale.transform = _pivot(Vector3(0,2.59,0),Vector3(.37,0,.93),.23*settle)
				r.Whale.position.y += .28*settle
			else:
				var spread := phoenix_wings(.34*settle)
				r.Phoenix.visible = active
				r.Wing.visible = active
				r.Twin.visible = active
				r.Wing.transform = spread[0]
				r.Twin.transform = spread[1]

# Shared with the travelling bird. Each wing has an independent shoulder.
static func phoenix_wings(angle: float) -> Array[Transform3D]:
	var axis := Vector3(-.284,.242,-.928)
	return [_pivot(Vector3(.316,2.224,-.217),axis,angle),
		_pivot(Vector3(-.257,2.224,-.04),axis,-angle)]

static func _feed(part: Node3D, loaded: bool, u: float, offset: Vector3) -> void:
	part.visible = loaded and u>.54
	part.position = offset * (1.0-smoothstep(.54,.91,u))
