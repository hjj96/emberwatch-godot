extends RefCounted
## Physical intent remains in Siege; this rig pass can neither move an enemy
## nor deal damage. Timing is sampled from the live attack orders.
const FAMILIES := ["runner","orc","champion","mage"]
const PROFILES := {
	"runner":Vector4(.105,.100,.125,.23),
	"guard":Vector4(.092,.065,.083,.30),
	"chief":Vector4(.080,.038,.071,.42),
	"thrower":Vector4(.052,.031,.064,.34),
	"mage":Vector4(.054,.040,.050,.34),
}

# Forward lean at speed, heel-pressure, shoulder balance, weapon lag.
# Each gait still reads as that role even when the crowd slows or bunches.
const WEIGHT := {
	"runner":Vector4(.27,.076,.114,17.0),
	"guard":Vector4(.19,.084,.093,14.0),
	"chief":Vector4(.135,.119,.066,10.5),
	"thrower":Vector4(.16,.095,.085,12.0),
	"mage":Vector4(.104,.047,.067,15.0),
}
# Different silhouettes on exactly the same route; deterministic and stable
# per rig, never noise applied to the root or feet. Left/right arm, stance,
# and independent glance frequency (1–2 individuals, not the whole rank).
const HABITS := [
	Vector4(1.34,.83,1.05,4.2),
	Vector4(.86,1.23,.90,5.5),
	Vector4(1.42,.97,1.26,6.1),
	Vector4(1.09,.77,.94,4.8),
]

static func orc(foe: Dictionary) -> bool:
	return foe.family in FAMILIES

static func role(foe: Dictionary) -> String:
	if foe.family=="champion": return "chief"
	if foe.get("thrower",false): return "thrower"
	if foe.family=="mage": return "mage"
	return "runner" if foe.family=="runner" or float(foe.get("profile",{}).get("tempo",.52))>.55 else "guard"

static func wind_time(foe: Dictionary) -> float:
	var p: Vector4=PROFILES[role(foe)]
	return p.w

static func state(foe: Dictionary,dt: float,time: float,grounding: Dictionary,node: Node3D,recovery: float) -> Dictionary:
	var tag:=role(foe)
	var tune: Vector4=PROFILES[tag]
	var current: Dictionary=foe.get("performance",{})
	if current.is_empty():
		var rank:=int(foe.march_id)
		var habit:Vector4=HABITS[posmod(rank*29+int(foe.get("profile",{}).get("portal",0)),HABITS.size())]
		var offset:=float(posmod(rank*23,43))/43.0
		current={"load":0.0,"arm":0.0,"tool":0.0,"yaw":node.rotation.y,"turn":0.0,
			"accel":0.0,"start":time,"speed":0.0,"brake":0.0,"rush":0.0,"heel":0.0,
			"weight":0.0,"curl":0.0,"scan":0.0,"yell":0.0,"habit":habit,"offset":offset}
		foe.performance=current
	var load: float=grounding.get("load",0.0)
	var kinetic:Vector4=WEIGHT[tag]
	var habit:Vector4=current.habit
	var speed:float=grounding.get("speed",0.0)
	var full_speed:=maxf(1.25,float(foe.get("stats",{}).get("speed",3.0)))
	var lag:=float(current.speed)
	current.speed=lerpf(lag,speed,1.0-exp(-11.0*dt))
	var stop:=smoothstep(.15,full_speed*.68,lag-speed)*smoothstep(.28,full_speed*.72,lag)
	current.brake=maxf(stop,float(current.brake)*exp(-dt*12.3))
	current.rush=lerpf(float(current.rush),smoothstep(.45,1.02,speed/full_speed),1.0-exp(-dt*9.5))
	var land:Vector3=grounding.get("contact",Vector3.INF)
	var stomp:float=smoothstep(.72,full_speed*.94,speed) if land.is_finite() else 0.0
	current.heel=maxf(stomp,float(current.heel)*exp(-dt*(15.0 if tag=="chief" else 21.0)))
	var rot_delta:=angle_difference(float(current.yaw),node.rotation.y)/maxf(.001,dt)
	var yaw_turn:=clampf(rot_delta*.050,-.22,.22)
	current.yaw=node.rotation.y
	current.turn=lerpf(float(current.turn),yaw_turn*smoothstep(.48,1.85,speed),1.0-exp(-12.0*dt))
	var prior:=float(current.load)
	var d:=clampf((load-prior)/maxf(.001,dt)*.055,-.20,.20)
	current.load=lerpf(prior,load,1.0-exp(-dt*(9.0 if tag=="chief" else 13.0)))
	current.accel=lerpf(float(current.accel),d,1.0-exp(-dt*(9.0 if tag=="chief" else 15.0)))
	var arm:float=grounding.get("arm",0.0)
	current.arm=lerpf(float(current.arm),arm,1.0-exp(-21.0*dt))
	current.tool=lerpf(float(current.tool),arm,1.0-exp(-kinetic.w*dt))
	var planted:float=grounding.get("support",0.0)-float(grounding.get("roll",0.0))*.38
	current.weight=lerpf(float(current.weight),planted,1.0-exp(-dt*12.0))
	current.curl=lerpf(float(current.curl),float(grounding.get("turn",0.0)),1.0-exp(-dt*12.0))
	var other:=Vector3.ZERO
	var attack: Dictionary=foe.get("actor_attack",{})
	if not attack.is_empty():
		var until:=float(attack.contact)
		var prepared:=smoothstep(float(attack.start),until-.023,time)
		var stroke:=smoothstep(until-.088,until+.044,time)
		var ease:=smoothstep(until+.055,float(attack.end),time)
		# Three beats, each continuous across the hit frame: load, strike, settle.
		other=Vector3(prepared*(1.0-stroke),stroke*(1.0-ease),ease)
		if time>float(attack.end): foe.erase("actor_attack")
	var thrown:=0.0
	var lift:=0.0
	var pitch:=0.0
	if foe.has("throw_order"):
		var order: Dictionary=foe.throw_order
		var t:=clampf(inverse_lerp(float(order.start),float(order.end),time),0,1)
		lift=smoothstep(.04,.68,t)
		thrown=smoothstep(.74,1.0,t)
		pitch=.11*sin(t*PI)-.18*lift+.21*thrown
	elif foe.has("throw_released"):
		thrown=1.0-smoothstep(float(foe.throw_released),float(foe.throw_released)+maxf(.08,recovery),time)
		pitch=thrown*.13
	var hex:=0.0
	var cast_out:=0.0
	if foe.has("hex_order"):
		var order: Dictionary=foe.hex_order
		var t:=clampf(inverse_lerp(float(order.start),float(foe.hex_end),time),0,1)
		hex=smoothstep(.08,.72,t)
		cast_out=smoothstep(.78,1.0,t)
	elif tag=="mage" and foe.has("cast_release"):
		cast_out=1.0-smoothstep(float(foe.cast_release),float(foe.cast_release)+.26,time)
	var impact:=0.0
	var side:=0.0
	if foe.has("impact_cue"):
		var cue: Vector3=foe.impact_cue
		var age:=time-cue.x
		impact=(1.0-smoothstep(.05,.34,age))*cue.y
		side=cue.z
	var active:=maxf(maxf(other.x,other.y),maxf(maxf(lift,thrown),maxf(hex,cast_out)))
	var lanes:=maxf(0.0,(1.0-active*.94)*(1.0-impact*.82))
	var style:int=int(attack.get("style",0))
	var breath:=sin((time-float(current.start))*(3.4 if tag=="chief" else 4.1)+float(foe.march_id)*.87)*(1.0-load)*.012
	var clock:=time-float(current.start)
	var phase:=fposmod(clock+float(current.offset)*habit.w,habit.w)
	var look:=smoothstep(.08,.30,phase)*(1.0-smoothstep(.37,.69,phase))
	var sign_side:=-1.0 if posmod(int(foe.march_id),7)%2==0 else 1.0
	var free:=lanes*smoothstep(.27,1.1,speed)*(1.0-float(current.brake)*.82)
	current.scan=lerpf(float(current.scan),sign_side*look*free,1.0-exp(-9.0*dt))
	# A brief rally/readability gesture is rare and displaced in time per
	# individual. It won't fire while winding up, bracing, throwing or hexing.
	var can_yell:=int(foe.march_id)%5==2 and clock>.40 and tag in ["runner","guard","chief"]
	var yell:float=look*free if can_yell and attack.is_empty() else 0.0
	current.yell=lerpf(float(current.yell),yell,1.0-exp(-13.0*dt))
	var back:=0.0
	if foe.has("impact_cue"):
		var age:=time-float((foe.impact_cue as Vector3).x)
		back=smoothstep(.16,.31,age)*(1.0-smoothstep(.32,.54,age))*float((foe.impact_cue as Vector3).y)
	return {"tune":tune,"kinetic":kinetic,"habit":habit,"tag":tag,"load":current.load,
		"lean":current.accel,"turn":current.turn,"stride":float(current.arm)*lanes,
		"tool_stride":float(current.tool)*lanes,"weight":current.weight,"curl":current.curl,
		"rush":float(current.rush)*lanes,"stop":float(current.brake)*lanes,"heel":float(current.heel)*lanes,
		"wind":other.x,"cut":other.y,"style":style,"scan":float(current.scan)*lanes,
		"yell":float(current.yell)*lanes,"lift":lift,"thrown":thrown,"throw_pitch":pitch,
		"hex":hex,"cast":cast_out,"impact":impact,"recover":back,"side":side,"breath":breath}

static func pose(name: String,rest: Array,beat: Dictionary,banner: bool,dt: float) -> void:
	var joint: Node3D=rest[0]
	var pos: Vector3=rest[1]
	var rot: Vector3=rest[2]
	var p: Vector4=beat.tune
	var arm: float=beat.stride
	var load: float=beat.load
	var lean: float=beat.lean
	var weight: float=beat.weight
	var turn: float=beat.turn
	var wind: float=beat.wind
	var cut: float=beat.cut
	var impact: float=beat.impact
	var side: float=beat.side
	var lift: float=beat.lift
	var thrown: float=beat.thrown
	var hex: float=beat.hex
	var cast: float=beat.cast
	var heavy: bool=beat.tag=="chief"
	var chop: bool=int(beat.style)==1
	var sweep: bool=int(beat.style)==2
	var k:Vector4=beat.kinetic
	var habits:Vector4=beat.habit
	var rush:float=beat.rush
	var stop:float=beat.stop
	var heel:float=beat.heel
	var yell:float=beat.yell
	var scan:float=beat.scan
	var recover:float=beat.recover
	var curl:float=beat.curl
	if name.begins_with("Hand"):
		var hand:=1.0 if name.ends_with("R") else -1.0
		var armed:=hand>0
		var carry:float=beat.tool_stride if armed else arm
		var reach:=habits.y if armed else habits.x
		pos.z-=carry*hand*p.z*reach*(1.17+.54*rush)
		pos.y+=impact*.094+absf(carry)*p.y*.63+stop*(.13 if armed else .19)-recover*.049
		rot.x+=carry*hand*p.x*reach*(2.44+.92*rush)+stop*(.21 if armed else -.28)
		rot.z+=hand*(.023+load*.066+stop*.15)+impact*hand*.25-recover*hand*.11
		if not armed and not banner:
			pos.y+=yell*.21
			pos.z+=yell*.13
			rot.x-=yell*.63
		if armed:
			# Weapon-bearing arm stays tucked at high speed, especially for
			# the leader; the reach is committed to the real strike only.
			var tucked:=(.36 if heavy else .15 if beat.tag=="guard" else .09)*rush
			pos.y+=tucked*.55
			rot.x-=tucked
		if banner and hand<0:
			rot.z=clampf(-turn*.34-arm*.055,-.14,.11)
			pos.z*=.86
		if hand>0:
			pos.y+=(.38 if chop else .15)*wind+.10*cut
			pos.z+=-.30*wind+(.41 if sweep else .53)*cut
			rot.x+=(-1.16 if chop else -.68)*wind+(1.23 if heavy else .92)*cut
			rot.y+=(-.31*wind+.89*cut) if sweep else -.23*wind+.24*cut
			rot.z+=.34*wind-.48*cut
		else:
			pos.z+=.18*wind-.20*cut
			rot.x-=.22*wind-.29*cut
		if lift+thrown>.012:
			pos.x=lerpf(pos.x,pos.x*.67,maxf(lift,thrown*.55))
			pos.y+=.49*lift+.13*thrown
			pos.z+=.19*lift+.40*thrown
			rot.x-=.89*lift-1.11*thrown
			rot.z+=hand*.14*lift
		if hex+cast>.012:
			pos.y+=(.30 if hand>0 else .19)*hex+.04*cast
			pos.z+=(.24 if hand>0 else .07)*hex+(.43 if hand>0 else .15)*cast
			rot.x-=.84*hex-.47*cast
			rot.z-=hand*.14*hex
	elif name=="BodyPivot":
		pos.y+=float(beat.breath)-heel*k.y-stop*.095-.11*wind+.043*cut-.115*impact-.055*recover
		pos.x+=weight*.098*habits.z+clampf(-curl*.33,-.065,.065)+side*impact*.081
		pos.z+=arm*.037+cut*.13-wind*.057+rush*.052-stop*.096
		rot.x+=.057*load+rush*k.x+lean*.72-stop*.23-.24*impact+.17*recover-.065*wind+.19*cut-yell*.077+float(beat.throw_pitch)
		rot.z+=-turn*.91*habits.z+weight*k.z+curl*.32+side*(impact*.35+recover*.10)
		rot.y+=arm*.22-turn*.51+scan*.08+wind*(-.47 if sweep else -.32)+cut*(.46 if sweep else .29)
	elif name=="HeadPivot":
		# Keep eyes nearer world direction than the shoulders in a turn.
		rot.y+=turn*.60-arm*.12+scan*.38+wind*.20-cut*.19
		rot.z+=turn*.51*habits.z-weight*.053-side*impact*.17
		rot.x-=load*.045+lean*.25+rush*.094+impact*.16+yell*.16-cast*.11+recover*.05
	else: return
	var alpha:=1.0-exp(-dt*(23.0 if heavy else 30.0))
	joint.position=joint.position.lerp(pos,alpha)
	joint.rotation=joint.rotation.lerp(rot,alpha)
