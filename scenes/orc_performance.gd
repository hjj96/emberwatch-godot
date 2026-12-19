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
		current={"load":0.0,"arm":0.0,"yaw":node.rotation.y,"turn":0.0,"accel":0.0,"pow":0.0,"start":time}
		foe.performance=current
	var load: float=grounding.get("load",0.0)
	var rot_delta:=angle_difference(float(current.yaw),node.rotation.y)/maxf(.001,dt)
	var yaw_turn:=clampf(rot_delta*.050,-.22,.22)
	current.yaw=node.rotation.y
	current.turn=lerpf(float(current.turn),yaw_turn,1.0-exp(-12.0*dt))
	var prior:=float(current.load)
	var d:=clampf((load-prior)/maxf(.001,dt)*.055,-.20,.20)
	current.load=lerpf(prior,load,1.0-exp(-dt*(9.0 if tag=="chief" else 13.0)))
	current.accel=lerpf(float(current.accel),d,1.0-exp(-dt*(9.0 if tag=="chief" else 15.0)))
	current.arm=lerpf(float(current.arm),float(grounding.get("arm",0.0)),1.0-exp(-18.0*dt))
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
	var stride: float=current.arm*(1.0-active*.94)*(1.0-impact*.82)
	var weight: float=grounding.get("roll",0.0)
	var style: int=int(attack.get("style",0))
	var breath:=sin((time-float(current.start))*(3.4 if tag=="chief" else 4.1)+float(foe.march_id)*.87)*(1.0-load)*.012
	return {"tune":tune,"tag":tag,"load":current.load,"lean":current.accel,"turn":current.turn,
		"stride":stride,"weight":weight,"wind":other.x,"cut":other.y,"style":style,
		"lift":lift,"thrown":thrown,"throw_pitch":pitch,"hex":hex,"cast":cast_out,"impact":impact,"side":side,"breath":breath}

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
	if name.begins_with("Hand"):
		var hand:=1.0 if name.ends_with("R") else -1.0
		pos.z-=arm*hand*p.z
		rot.x+=arm*hand*p.x*2.35
		rot.z+=hand*(.023+load*.066)+impact*hand*.21
		pos.y+=impact*.072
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
		pos.y+=beat.breath+p.y*.34*absf(weight)-.11*wind+.043*cut-.10*impact
		pos.z+=arm*.028+cut*.13-wind*.057
		rot.x+=.10*load+lean*.67-.21*impact-.065*wind+.19*cut+float(beat.throw_pitch)
		rot.z+=turn*.62+weight*.073+p.y*arm*.24+side*impact*.29
		rot.y+=arm*.21-turn*.65+wind*(-.47 if sweep else -.32)+cut*(.46 if sweep else .29)
	elif name=="HeadPivot":
		# Keep eyes nearer world direction than the shoulders in a turn.
		rot.y+=turn*.82-arm*.12+wind*.20-cut*.19
		rot.z-=turn*.55+side*impact*.17
		rot.x-=load*.042+lean*.21+impact*.14-cast*.11
	else: return
	var alpha:=1.0-exp(-dt*(23.0 if heavy else 30.0))
	joint.position=joint.position.lerp(pos,alpha)
	joint.rotation=joint.rotation.lerp(rot,alpha)
