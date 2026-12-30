extends RefCounted
## Existing floating-limb rig, grounded by alternating world-space footprints.
## Support does not interpolate, so feet cannot skate with the moving root.
const FEET := ["FootL","FootR"]
const STOP_SPEED := .25
const HIT_SETTLE := .16
const REST := {"load":0., "support":0., "roll":0., "turn":0., "contact":Vector3.INF, "speed":0., "arm":0.}

static func _floor(game: Node3D,p: Vector3,sole: float) -> Vector3:
	p.y=game.ground(Vector2(p.x,p.z))+sole
	return p

static func _vector(v: Vector2) -> Vector3:
	return Vector3(v.x,0,v.y)

# On a tight bend the foot that just landed can now trail the other one.
# Prefer alternation unless it would leave the loaded boot out of reach.
static func _trailing(parts: Dictionary, walk: Dictionary, dir: Vector2, span: float, yaw: float) -> int:
	var chosen: int=walk.next
	var score:=0.
	for i in 2:
		var row: Array=parts[FEET[i]]
		var foot: Node3D=row[0]
		var gap: Vector3=foot.get_parent_node_3d().to_global(row[1])-walk.stamp[i]
		var offset:=Vector2(gap.x,gap.z)
		var strain:=maxf(offset.dot(dir),offset.length()*.72)
		strain=maxf(strain,span*.30*absf(angle_difference(yaw,walk.yaw[i])))
		if i==int(walk.next): strain+=span*.12
		if strain>score:
			score=strain
			chosen=i
	return chosen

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
			"u":0.0,"span":.8,"height":.16,"starting":true,"push":0.0,"support":0.0,"roll":0.0,"yaw_amount":0.0}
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
	# In a queue, settled boots on a stationary orc need no new solve.
	# Its gaze, weapon and torso still animate in the calling layer.
	var still:=orc and not strike_slip and speed==0. and smoothed.length_squared()<1e-10
	if still and walk.has("rest") and walk.rest==root.global_transform:
		return REST
	if walk.has("rest"): walk.erase("rest")
	var load:=clampf(smoothed.length()/(6.1 if hero else 3.15),0.0,1.0)
	var tempo: float=foe.get("profile",{}).get("tempo",.52)
	var span:=lerpf(.69,.86,load)*lerpf(1.055,.94,tempo)
	if skeleton: span=lerpf(.28,.595,smoothstep(.04,1.35,smoothed.length()))
	if hero: span=lerpf(.46,.94,smoothstep(.35,8.2,smoothed.length()))
	if foe.family=="champion": span*=1.22
	elif orc and foe.get("thrower",false): span*=1.06
	elif orc and foe.family!="mage": span*=.91
	if orc: span*=lerpf(.67,.92,smoothstep(.15,2.25,smoothed.length()))
	if strike_slip: span=.48
	var swing: int=walk.swing
	var contact := Vector3.INF
	var fresh := false
	if swing>=0:
		var row: Array=parts[FEET[swing]]
		var foot: Node3D=row[0]
		var neutral: Vector3=foot.get_parent_node_3d().to_global(row[1])
		var other: Array=parts[FEET[1-swing]]
		var support: Node3D=other[0]
		var hip: Vector3=support.get_parent_node_3d().to_global(other[1])
		var held: Vector3=walk.stamp[1-swing]
		var across:=neutral-hip
		across.y=0.
		var width2:=maxf(.001,across.length_squared())
		var twist:=absf(angle_difference(walk.yaw[1-swing],root.rotation.y)) if not hero else 0.
		var target: Vector3=walk.target
		# Once braking has begun, land before taking another stride.
		var settle: bool=speed<STOP_SPEED or strike_slip or (not hero and walk.settling)
		var advance:=dt/HIT_SETTLE
		if not settle:
			# Predict the landing from the remaining travel. A reversal is
			# still a step, even when it crosses the original heading.
			var dir:=velocity.normalized()
			target=neutral+_vector(dir)*float(walk.span)*(1.47-float(walk.u))
			if not hero:
				var previous: Vector3=walk.target
				target=previous.lerp(target,1.0-exp(-15.0*dt))
			if hero and walk.settling:
				walk.from=foot.global_position
				walk.u=0.0
				walk.settling=false
			var reach:=Vector2(hip.x-held.x,hip.z-held.z).length()
			# Finish earlier if the supporting boot twists or trails too far.
			if hero:
				var delta:=movement.length()
				if reach>span*.57: delta*=1.0+2.8*clampf((reach/span-.57)*3.2,0.0,1.0)
				advance=maxf(delta,dt*.63)/float(walk.span)
			else:
				var strain:=maxf(reach/span,twist*.55)
				var hurry:=smoothstep(.08,.51,strain-.42*float(walk.u))
				var rate:=maxf(speed/float(walk.span),2.85)*(1.+1.45*hurry)
				advance=dt*minf(rate,maxf(6.4,2.1*speed))
		elif not walk.settling:
			# The parent has already moved this tick. Start the catch from
			# the last displayed toe instead of the shifted local transform.
			walk.from=foot.global_position if hero else walk.toe
			target=neutral+_vector(smoothed.limit_length(1.8))*.12
			if hero: walk.from_yaw=float(walk.yaw[swing])
			walk.u=0.0
			walk.height=.025
			walk.settling=true
		if not hero:
			if settle: target=target.lerp(neutral,1.-exp(-12.*dt))
			# A turn in place can demand a transfer even at zero speed.
			var stretch:=absf((held-hip).dot(across))/width2
			var urgency:=smoothstep(.13,.41,maxf(stretch,twist*.38))
			advance=maxf(advance,dt*8.3*urgency)
		var t:=minf(1.0,float(walk.u)+advance)
		walk.u=t
		var bearing:=root.rotation.y
		if not hero:
			# Carry the airborne toe's heading through a cancelled step.
			# A fresh interpolation from the old footprint can flip at PI.
			var correction:=angle_difference(walk.from_yaw,bearing)
			var steer:=minf(1.,dt*12./maxf(.05,1.-t))
			bearing=float(walk.from_yaw)+clampf(correction*steer,-12.*dt,12.*dt)
			walk.from_yaw=bearing
			var limit:=span*(.39+.74*(1.-t))
			var offset:=Vector2(target.x-neutral.x,target.z-neutral.z)
			if offset.length_squared()>limit*limit:
				target=neutral+_vector(offset.limit_length(limit))
		walk.target=_floor(game,target,float(walk.sole[swing]))
		var ease := t*t*(3.0-2.0*t)
		# Flatten the peak of the boot's swing without abrupt toe-off or landing.
		if not hero: ease+=1.55*t*t*(1.-t)*(1.-t)*(1.-2.*t)
		var point: Vector3=(walk.from as Vector3).lerp(walk.target,ease)
		point.y+=sin(t*PI)*float(walk.height)
		if not hero:
			# Use the live hip width to keep the airborne boot out of
			# the planted one. Only the free foot can be redirected.
			var width:=(point-held).dot(across)/width2
			if width<.68:
				point+=across*(.68-width)
				if t>=1.: walk.target=_floor(game,point,float(walk.sole[swing]))
		if t>=1.0:
			walk.stamp[swing]=walk.target
			walk.yaw[swing]=bearing if hero else angle_difference(0.,bearing)
			walk.next=1-swing
			walk.swing=-1
			contact=walk.target
			fresh=not walk.get("settling",false) or strike_slip
		else:
			foot.global_position=point
			if not hero: walk.toe=point
			if hero: bearing=lerp_angle(walk.from_yaw,root.rotation.y,ease)
			var turn:=angle_difference(root.rotation.y,bearing)
			var pitch:=-root.rotation.x-(.14*sin(t*TAU) if not settle else 0.0)
			if skeleton:
				foot.basis=Basis.from_euler(Vector3(pitch,turn,-root.rotation.z))*Basis.from_euler(row[2])
			else:
				foot.rotation=(row[2] as Vector3)+Vector3(pitch,turn,-root.rotation.z)
	if int(walk.swing)<0:
		var direction:=velocity.normalized() if speed>STOP_SPEED else heading
		var i: int=walk.next if hero else _trailing(parts,walk,direction,span,root.rotation.y)
		var row: Array=parts[FEET[i]]
		var foot: Node3D=row[0]
		var neutral: Vector3=foot.get_parent_node_3d().to_global(row[1])
		var anchor: Vector3=walk.stamp[i]
		var err:=Vector2(neutral.x-anchor.x,neutral.z-anchor.z)
		var go: bool=speed>STOP_SPEED and (err.dot(direction)>span*.31 or walk.starting)
		var recover:=err.length()>span*.48 or absf(angle_difference(root.rotation.y,walk.yaw[i]))>.48
		if hero: recover=err.length()>(span*.50 if speed<STOP_SPEED else span*.65)
		if go or recover:
			var prediction:=1.47 if hero else 1.10
			var target:=neutral+_vector(direction)*span*(prediction if speed>STOP_SPEED else .0)
			target=_floor(game,target,float(walk.sole[i]))
			walk.swing=i
			if not hero:
				walk.toe=anchor
				walk.next=i
			walk.from=anchor
			walk.target=target
			walk.from_yaw=walk.yaw[i]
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
	if still and walk.swing<0 and absf(walk.support)+absf(walk.roll)+absf(walk.yaw_amount)<.00001:
		walk.rest=root.global_transform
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
