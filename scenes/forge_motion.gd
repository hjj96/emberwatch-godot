extends RefCounted
## Traverse, release and reload are sampled on the siege clock. No wall-clock
## tweens or combat timers here. A placed model owns the pose, the shared
## geometry is immutable. A fusion carries over only the weapon bearing.

const PARTS = preload("res://scenes/forge_parts.gd")
const TRIM = preload("res://scenes/forge_trim.gd")
const KEY := &"forge_motion"
const STANDARD := {"turret":1,"catapult":2,"cannon":3}
const TURN_RATE := PI # radians per second
const TURN_ACCEL := TURN_RATE * 8.0
const AIM_EPSILON := .000002 # only absorb the Node3D float round trip
const ROTATING := [17,19,32,34,44,57]
const HOLD_BEARING := {29:.4,50:1.45,61:1.06,63:.58,64:.58,65:1.58}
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
	60:Vector3(0,1.37,-1.06), 63:Vector3(.08,2.47,-1.21), 65:Vector3(.87,1.91,-.685)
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
	if id < 1 or id > 65: return {}
	var rig := PARTS.install(model,id)
	if rig.is_empty(): return rig
	if id in [2,3]: row.head = rig.head
	rig.shot = -100.0
	rig.step = .12
	rig.cycle = 1.0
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
		58,63,65: axis = PORTS[id]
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
		return Vector3(row.get("x",0.0),float(row.get("mount_y",0.0))+1.49,row.get("z",0.0))
	var model: Node3D = row.node
	return model.to_global(Basis(Vector3.UP,_yaw(model,rig,heading)) * rig.port)

static func fire(row: Dictionary, heading: Vector2, now: float, cooldown: float) -> Vector3:
	if not aligned(row,heading): return Vector3.INF
	var rig := fit(row)
	var source: Vector3 = row.node.to_global(Basis(Vector3.UP,rig.head.rotation.y) * rig.port)
	rig.shot = now
	rig.turn_rate = 0.0
	rig.step = .16 if rig.id == 40 else .12 - .02*int(row.get("forge_heat",0))
	rig.cycle = maxf(.2,cooldown)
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
	r.volley = age<float(HOLD_BEARING.get(id,0.0)) or (BURSTS.has(id) and age<(BURSTS[id]-1)*r.step)
	r.loaded = loaded
	r.done = u >= 1.0
	TRIM.charge(r,age,u)
	if id in PARTS.BOWS:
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
		draw -= .35*(_pulse(age-.12,.1)+_pulse(age-.24,.1))
	var hinge := Vector3(0,1.52-height,-.36*dims.y)
	var tip := Vector3(1.35*dims.x,1.65-height,.23*dims.y)
	var nock := Vector3(0,1.55-height,.55*dims.y)
	_limb(r.Left,r.CordL,-1,hinge,tip,nock,draw)
	_limb(r.Right,r.CordR,1,hinge,tip,nock,draw)
	r.Stock.position.z = .056*_pulse(age,.21)
	if id==33:
		for j in 3:
			var snake: Node3D = r[["SnakeR","Snake","SnakeL"][j]]
			snake.transform = _pivot(Vector3(0,1.7,.48),Vector3.RIGHT,-.21*_pulse(age-j*.23,.43))
		return
	if id == 16:
		for j in 3:
			var bolt: Node3D = r[["RoundL","Round","RoundR"][j]]
			var load_at := .51+.1*j
			bolt.visible = age<.12*j or (u>load_at and r.loaded)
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
			recoil += _pulse(age-i*r.step,r.step*1.25)
	var shift := Vector3.BACK*(.23*recoil)
	if id == 28: shift = Vector3(0,-.17,.052)*recoil
	if id == 29:
		shift = Vector3(0,-.085,.08)*(recoil+_pulse(age-.4,.31))
		r.RoundL.visible = age<.4 or (r.loaded and u>.74)
		r.RoundL.position = shift
		if u>.74: r.RoundL.position += Vector3(.06,-.41,.46)*(1.0-smoothstep(.74,.97,u))
	if id == 50:
		# Stagger the five rockets with the barrage, then feed them from
		# their own tubes in the same order during the cooldown.
		var kick := 0.0
		for i in 5:
			var rocket: Node3D = r["Rocket%d" % i]
			var launch := .01+.36*i
			var rearm := .63+.047*i
			kick += _pulse(age-launch,.29)
			rocket.visible = age<launch or (r.loaded and u>rearm)
			var rail := Vector3(.768-.385*i,1,.66-.432*i).normalized()
			rocket.position = -rail*(.39*(1.0-smoothstep(rearm,rearm+.13,u))) if u>rearm else Vector3.ZERO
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
			var phase := smoothstep(0,BURSTS[id]*r.step+.13,age)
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
	var lift := _pulse(age,.7)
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
			var return_time := 1.06 if r.id==61 else minf(1.31,r.cycle*.71)
			r.Round.visible = r.loaded and age>=return_time
			r.Round.transform = r.rest
			if r.Round.visible:
				if r.id!=61:
					var grow := smoothstep(return_time,return_time+.39,age)
					r.Round.scale *= maxf(.01,grow)
					r.Round.position.y -= (1.0-grow)*1.12
				var bounce := _pulse(age-return_time,.29)
				r.Round.position.y -= .13*bounce
				r.Cradle.position.y -= .085*bounce
		65:
			r.Wolf.transform = _pivot(Vector3(0,1.3,0),Vector3(-r.port.z,0,r.port.x),.20*lift)
