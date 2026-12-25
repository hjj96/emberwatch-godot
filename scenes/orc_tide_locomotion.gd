extends RefCounted
## Existing floating-limb rig, grounded by alternating world-space footprints.
## Support does not interpolate, so feet cannot skate with the moving root.
const FEET := ["FootL","FootR"]
const STOP_SPEED := .25
const HIT_SETTLE := .16

static func _floor(game: Node3D,p: Vector3,sole: float) -> Vector3:
	p.y=game.ground(Vector2(p.x,p.z))+sole
	return p

static func _vector(v: Vector2) -> Vector3:
	return Vector3(v.x,0,v.y)

static func apply(foe: Dictionary,game: Node3D,dt: float,clock: float) -> Dictionary:
	var root: Node3D=foe.node
	var parts: Dictionary=foe.parts
	if not parts.has(FEET[0]) or not parts.has(FEET[1]): return {}
	var center: Vector2=foe.at
	var skeleton: bool=foe.family=="bone"
	var walk: Dictionary=foe.get("walk",{})
	var heading := Vector2(-sin(root.rotation.y),-cos(root.rotation.y))
	if walk.is_empty() or center.distance_squared_to(walk.root)>2.25 or clock-float(walk.clock)>.09:
		var stamps: Array[Vector3]=[]
		var offsets: Array[float]=[]
		for key in FEET:
			var row: Array=parts[key]
			var limb: Node3D=row[0]
			var neutral: Vector3=limb.get_parent_node_3d().to_global(row[1])
			var sole:=float(row[1].y)*limb.get_parent_node_3d().global_basis.get_scale().y
			# The skeleton's boots are children of its elevated pelvis.
			if skeleton: sole=neutral.y-root.global_position.y
			stamps.append(_floor(game,neutral,sole))
			offsets.append(sole)
		walk={"stamp":stamps,"sole":offsets,"yaw":[root.rotation.y,root.rotation.y],
			"root":center,"clock":clock,"v":Vector2.ZERO,"swing":-1,"next":int(foe.march_id)%2,
			"u":0.0,"span":.8,"height":.16,"dir":heading,"starting":true,"push":0.0,"support":0.0,"roll":0.0,"yaw_amount":0.0}
		foe.walk=walk
	var movement: Vector2=center-walk.root
	var velocity:=movement/maxf(dt,.001)
	var strike_slip: bool=foe.stun>0.0
	# Recover under the actual forced displacement, not the player heading.
	var smoothed: Vector2=(walk.v as Vector2).lerp(velocity,1.0-exp(-dt*(24.0 if strike_slip else 15.0)))
	walk.v=smoothed
	walk.root=center
	walk.clock=clock
	var speed:=velocity.length()
	var hero: bool=foe.get("hero",false)
	var orc: bool=foe.family in ["runner","orc","champion","mage"] and not hero
	var load:=clampf(smoothed.length()/(6.1 if hero else 3.15),0.0,1.0)
	var tempo: float=foe.get("profile",{}).get("tempo",.52)
	var span:=lerpf(.69,.86,load)*lerpf(1.055,.94,tempo)
	if skeleton: span=lerpf(.28,.595,smoothstep(.04,1.35,smoothed.length()))
	if hero: span=lerpf(.46,.94,smoothstep(.35,8.2,smoothed.length()))
	if foe.family=="champion": span*=1.22
	elif orc and foe.get("thrower",false): span*=1.06
	elif orc and foe.family!="mage": span*=.91
	if strike_slip: span=.48
	var swing: int=walk.swing
	var contact := Vector3.INF
	var fresh := false
	if swing>=0:
		# Distance controls swing through normal acceleration; a short final
		# settle plants an airborne foot even when the actor abruptly stops.
		var delta:=maxf(0,movement.dot(walk.dir))
		var settle := speed<STOP_SPEED or strike_slip or (not hero and velocity.dot(walk.dir)<-.15)
		if (hero or orc or skeleton) and not settle:
			# Predict the footfall from where the body will be at touchdown,
			# not from the position at toe-off. A turn must still advance a
			# step across the arc, even when it is orthogonal to its first frame.
			var row: Array=parts[FEET[swing]]
			var foot: Node3D=row[0]
			var neutral: Vector3=foot.get_parent_node_3d().to_global(row[1])
			var dir:=velocity.normalized()
			var remaining:=1.0-float(walk.u)
			var target:=neutral+_vector(dir)*float(walk.span)*(.47+remaining)
			if not hero:
				var previous: Vector3=walk.target
				target=previous.lerp(target,1.0-exp(-15.0*dt))
			walk.target=_floor(game,target,float(walk.sole[swing]))
			delta=movement.length()
			if walk.get("settling",false):
				walk.from=foot.global_position
				walk.u=0.0
				walk.settling=false
			var other: Array=parts[FEET[1-swing]]
			var support: Node3D=other[0]
			var hip: Vector3=support.get_parent_node_3d().to_global(other[1])
			var held: Vector3=walk.stamp[1-swing]
			var reach:=Vector2(hip.x-held.x,hip.z-held.z).length()
			# Finish this swing earlier on a hard cut, releasing the held boot
			# instead of stretching it far behind the body.
			if reach>span*.57: delta*=1.0+(2.8 if hero else 2.45)*clampf((reach/span-.57)*3.2,0.0,1.0)
		if settle and not walk.get("settling",false):
			var row: Array=parts[FEET[swing]]
			var foot: Node3D=row[0]
			walk.from=foot.global_position
			walk.target=_floor(game,foot.get_parent_node_3d().to_global(row[1])+_vector(smoothed.limit_length(1.8))*.12,float(walk.sole[swing]))
			walk.from_yaw=float(walk.yaw[swing])
			walk.u=0.0
			walk.height=.025
			walk.settling=true
		walk.u=minf(1.0,float(walk.u)+(dt/HIT_SETTLE if walk.get("settling",false) else maxf(delta,dt*.63)/float(walk.span)))
		var t: float=walk.u
		var ease := t*t*(3.0-2.0*t)
		var point: Vector3=(walk.from as Vector3).lerp(walk.target,ease)
		point.y+=sin(t*PI)*float(walk.height)
		if t>=1.0:
			walk.stamp[swing]=walk.target
			walk.yaw[swing]=root.rotation.y
			walk.next=1-swing
			walk.swing=-1
			contact=walk.target
			fresh=not walk.get("settling",false) or strike_slip
		else:
			var row: Array=parts[FEET[swing]]
			var foot: Node3D=row[0]
			foot.global_position=point
			var turn:=angle_difference(root.rotation.y,lerp_angle(walk.from_yaw,root.rotation.y,ease))
			var pitch:=-root.rotation.x-(.14*sin(t*TAU) if not settle else 0.0)
			if skeleton:
				foot.basis=Basis.from_euler(Vector3(pitch,turn,-root.rotation.z))*Basis.from_euler(row[2])
			else:
				foot.rotation=(row[2] as Vector3)+Vector3(pitch,turn,-root.rotation.z)
	if int(walk.swing)<0:
		var i: int=walk.next
		var row: Array=parts[FEET[i]]
		var foot: Node3D=row[0]
		var neutral: Vector3=foot.get_parent_node_3d().to_global(row[1])
		var anchor: Vector3=walk.stamp[i]
		var err:=Vector2(neutral.x-anchor.x,neutral.z-anchor.z)
		var direction:=velocity.normalized() if speed>STOP_SPEED else heading
		var go: bool=speed>STOP_SPEED and (err.dot(direction)>span*.31 or walk.starting)
		var recover:=err.length()>(span*.50 if speed<STOP_SPEED else span*.65)
		if go or recover:
			var prediction:=1.47 if hero else 1.10 if orc or skeleton else .57
			var target:=neutral+_vector(direction)*span*(prediction if speed>STOP_SPEED else .0)
			target=_floor(game,target,float(walk.sole[i]))
			walk.swing=i
			walk.from=anchor
			walk.target=target
			walk.from_yaw=walk.yaw[i]
			walk.dir=direction
			walk.u=0.0
			walk.span=span
			walk.height=lerpf(.075,.17,load) if speed>STOP_SPEED else .067
			if hero: walk.height*=1.24
			elif skeleton: walk.height=lerpf(.05,.20,smoothstep(.1,1.35,smoothed.length()))
			elif orc: walk.height*=.73 if foe.family=="champion" else 1.13 if foe.family=="runner" else .93
			if strike_slip: walk.height=.09
			walk.settling=speed<STOP_SPEED
			walk.starting=false
	for i in range(2):
		if int(walk.swing)==i and float(walk.u)>0.0: continue
		var row: Array=parts[FEET[i]]
		var foot: Node3D=row[0]
		foot.global_position=walk.stamp[i]
		var tilt:=Vector3(-root.rotation.x,angle_difference(root.rotation.y,walk.yaw[i]),-root.rotation.z)
		if skeleton: foot.basis=Basis.from_euler(tilt)*Basis.from_euler(row[2])
		else: foot.rotation=(row[2] as Vector3)+tilt
	var side := 1.0 if int(walk.next)==0 else -1.0
	var phase := (float(walk.u) if int(walk.swing)>=0 else 0.0)
	walk.support=lerpf(float(walk.support),side*cos(phase*PI)*load,1.0-exp(-16.0*dt))
	walk.roll=lerpf(float(walk.roll),side*sin(phase*PI*.72)*load,1.0-exp(-14.0*dt))
	walk.yaw_amount=lerpf(float(walk.yaw_amount),clampf(velocity.dot(Vector2(-heading.y,heading.x))*.11,-.22,.22),1.0-exp(-11.0*dt))
	var arm:=0.0
	if orc:
		# Derive wrist counter-swing from the distance between the real boots.
		# On a reversal settle from their current positions instead of changing
		# the phase of a second, unrelated arm cycle.
		var left: Node3D=parts.FootL[0]
		var right: Node3D=parts.FootR[0]
		var axis:=smoothed.normalized() if smoothed.length_squared()>.12 else heading
		var span_between:=Vector2(left.global_position.x-right.global_position.x,left.global_position.z-right.global_position.z)
		arm=clampf(span_between.dot(axis)/maxf(.34,span),-1.0,1.0)*load
	return {"load":load,"support":walk.support,"roll":walk.roll,"turn":walk.yaw_amount,"contact":contact if fresh else Vector3.INF,"speed":speed,"arm":arm}
