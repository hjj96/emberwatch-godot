extends RefCounted
## Contact-keyed overlays on native gait; no extra per-enemy nodes.
## The GLB wrists face +Z below PoseRoot. A positive local X crosses from
## the equipped right hand towards the outside of the left shoulder.
const NAMES := [&"side", &"overhead", &"rising"]
const SIDE := [
	[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	[.62, Vector3(-.25,.25,-.26), Vector3(-.19,-1.20,.50), Vector3(-.07,-.53,.14)],
	[.84, Vector3(-.14,.20,-.11), Vector3(-.12,-.83,.41), Vector3(-.04,-.35,.10)],
	[1.0, Vector3(.40,.19,.63), Vector3(.22,.51,-.47), Vector3(.08,.38,-.16)],
	[1.27, Vector3(.81,.13,.51), Vector3(.35,1.18,-.67), Vector3(.13,.56,-.22)],
	[2.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
]
const OVERHEAD := [
	[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	[.57, Vector3(.23,1.22,-.16), Vector3(-1.61,.14,-.27), Vector3(-.26,-.12,.10)],
	[.85, Vector3(.29,1.30,-.06), Vector3(-1.87,.05,-.24), Vector3(-.32,-.06,.08)],
	[1.0, Vector3(.34,.32,.71), Vector3(.72,.04,-.04), Vector3(.32,.08,-.07)],
	[1.23, Vector3(.36,-.14,.69), Vector3(1.48,.06,-.08), Vector3(.45,.06,-.09)],
	[2.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
]
const RISING := [
	[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	[.64, Vector3(.51,-.35,.26), Vector3(.83,.71,-.68), Vector3(.22,.32,-.13)],
	[.84, Vector3(.42,-.33,.30), Vector3(.67,.53,-.57), Vector3(.19,.27,-.11)],
	[1.0, Vector3(.10,.51,.73), Vector3(-.72,-.34,.34), Vector3(-.19,-.25,.15)],
	[1.25, Vector3(-.14,.82,.39), Vector3(-1.32,-.71,.66), Vector3(-.26,-.36,.19)],
	[2.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
]
const STANCES := [SIDE, OVERHEAD, RISING]
const STANDARD := [0,2,1]
const CHIEF := [1,0,1,2]
const BONE := [2,0,1]
# Duration / visual apex in metres / launch speed m/s. Casual attacks keep
# a brisk short hop, rising loads a higher arc, overhead gives a heavy stumble.
const SIDE_RECOIL := Vector3(.215,.15,4.52)
const RISING_RECOIL := Vector3(.295,.51,5.25)
const OVERHEAD_RECOIL := Vector3(.245,.10,4.66)

static func biped(foe: Dictionary) -> bool:
	return foe.family in ["runner","orc","champion","bone","mage"]

static func uses_weapon(foe: Dictionary) -> bool:
	return biped(foe) and foe.family!="mage" and not foe.get("thrower",false) and not foe.get("carries_bow",false)

static func next_style(foe: Dictionary, serial: int) -> int:
	var sequence: Array=CHIEF if foe.family=="champion" else BONE if foe.family=="bone" else STANDARD
	return sequence[posmod(int(foe.march_id)%2+serial,sequence.size())]

static func sample(foe: Dictionary, order: Dictionary, time: float) -> Dictionary:
	if order.is_empty() or time<float(order.start) or time>=float(order.end): return {}
	var contact: float=order.contact
	var phase:=clampf(inverse_lerp(float(order.start),contact,time),0.0,1.0)
	if time>=contact: phase=1.0+clampf(inverse_lerp(contact,float(order.end),time),0.0,1.0)
	var style: int=order.style
	var keys: Array=STANCES[style]
	var i:=0
	while i<keys.size()-2 and phase>float(keys[i+1][0]): i+=1
	var before: Array=keys[i]
	var after: Array=keys[i+1]
	# Ease into the held tell and back to guard; drive the actual swing all
	# the way through contact rather than slowing down there.
	var p:=clampf(inverse_lerp(float(before[0]),float(after[0]),phase),0.0,1.0)
	if i<2 or i==keys.size()-2: p=p*p*(3.0-2.0*p)
	var power:=1.0 if foe.family=="champion" else .85 if foe.family=="bone" else .91
	var hand: Vector3=(before[1] as Vector3).lerp(after[1],p)*power
	var wrist: Vector3=(before[2] as Vector3).lerp(after[2],p)*power
	var chest: Vector3=(before[3] as Vector3).lerp(after[3],p)*power
	return {"hand":hand,"wrist":wrist,"chest":chest,"layer":smoothstep(0,.35,phase)*(1.0-smoothstep(1.45,2.0,phase)),"style":style}

static func apply(name: String, rest: Array, pose: Dictionary, banner: bool) -> void:
	var gain: float=pose.layer
	if gain<.001: return
	var part: Node3D=rest[0]
	var pos: Vector3=rest[1]
	var rot: Vector3=rest[2]
	var hand: Vector3=pose.hand
	var wrist: Vector3=pose.wrist
	var chest: Vector3=pose.chest
	match name:
		"HandR":
			pos+=hand
			rot+=wrist
		"HandL":
			if banner: return # Carry the standard on its own gait.
			pos+=Vector3(absf(chest.y)*.14,chest.x*-.16,-hand.z*.28)
			rot+=Vector3(-wrist.x*.27,-chest.y*.25,chest.z*-.42)
		"BodyPivot":
			pos+=Vector3(chest.z*-.18,-maxf(chest.x,0)*.26,hand.z*.16)
			rot+=chest
		"HeadPivot":
			rot+=Vector3(-chest.x*.58,-chest.y*.61,-chest.z*.42)
		_: return
	part.position=part.position.lerp(pos,gain)
	part.rotation=part.rotation.lerp(rot,gain)

static func recoil(foe: Dictionary, style: StringName, away: Vector2, part: int, now: float) -> Dictionary:
	var spec:=RISING_RECOIL if style==&"rising" else OVERHEAD_RECOIL if style==&"overhead" else SIDE_RECOIL
	var mass:=.58 if foe.family=="champion" else 1.07 if foe.family=="bone" else .85 if foe.get("thrower",false) else 1.0
	var share: float=[1.0,.76,.62][clampi(part,0,2)]
	return {"time":now,"duration":lerpf(.205,spec.x,mass),"height":spec.y*mass*share,
		"speed":spec.z*mass*share,"away":away,"style":style,"bank":-1.0 if int(foe.march_id)%2==0 else 1.0}

static func recoil_pose(order: Dictionary, now: float) -> Vector4:
	var t:=clampf((now-float(order.time))/float(order.duration),0.0,1.0)
	var arc:=4.0*t*(1.0-t)
	var land:=smoothstep(.64,.94,t)*(1.0-smoothstep(.94,1.0,t))
	var rising: bool=order.style==&"rising"
	var overhead: bool=order.style==&"overhead"
	return Vector4(arc*float(order.height),
		arc*(-.46 if rising else -.16)+land*(.46 if overhead else .25),
		arc*float(order.bank)*(.50 if rising else .28),
		arc*.11+land*.13)
