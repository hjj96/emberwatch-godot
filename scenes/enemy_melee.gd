extends RefCounted
## Contact-keyed overlays on native gait; no extra per-enemy nodes.
## The GLB wrists face +Z below PoseRoot. A positive local X crosses from
## the equipped right hand towards the outside of the left shoulder.
const NAMES := [&"side", &"overhead", &"rising"]
const SIDE := [
	[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	[.55, Vector3(-.25,.27,-.32), Vector3(-.19,-1.20,.50), Vector3(-.07,-.69,.19)],
	[.77, Vector3(-.20,.24,-.24), Vector3(-.12,-1.07,.42), Vector3(.02,-.44,.14)],
	[1.0, Vector3(.24,.03,.50), Vector3(.27,.58,-.54), Vector3(.17,.36,-.16)],
	[1.28, Vector3(.87,.03,.46), Vector3(.46,1.31,-.67), Vector3(.20,.64,-.25)],
	[2.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
]
const OVERHEAD := [
	[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	[.56, Vector3(.10,1.25,-.13), Vector3(-1.51,.19,-.29), Vector3(-.27,-.16,.13)],
	[.80, Vector3(.18,1.41,-.04), Vector3(-1.72,.13,-.25), Vector3(-.34,-.14,.11)],
	[1.0, Vector3(.27,.48,.48), Vector3(.68,.75,-.08), Vector3(.34,.10,-.08)],
	[1.24, Vector3(.40,-.05,.64), Vector3(1.37,.78,-.13), Vector3(.57,.14,-.11)],
	[2.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
]
const RISING := [
	[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	[.55, Vector3(.38,-.37,.04), Vector3(.92,.74,-.68), Vector3(.30,.39,-.18)],
	[.74, Vector3(.41,-.35,.18), Vector3(.90,.71,-.58), Vector3(.33,.31,-.13)],
	[1.0, Vector3(.33,-.046,.44), Vector3(.25,.58,-.26), Vector3(-.07,-.14,.12)],
	[1.28, Vector3(-.12,.92,.54), Vector3(-1.14,-.43,.57), Vector3(-.31,-.43,.25)],
	[2.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
]
# Poses in the same authored time coordinates as the blade. Load the
# off hand on the opposite side and follow through with the shoulders.
const BRACE := [Vector3(-.20,.20,.28),Vector3(-.23,.54,.35),Vector3(.06,.13,.15)]
const RELEASE := [Vector3(.12,.06,-.31),Vector3(.24,-.17,-.05),Vector3(.24,.27,-.23)]
# The skeleton holds a longer blade at a steeper angle than the orc.
const BONE_GRIP := [Vector3(.20,-.61,0),Vector3(-.06,-.20,0),Vector3(.33,-.04,0)]
const HIPS := [Vector3(-.07,-.041,-.052),Vector3(.026,.05,-.10),Vector3(-.042,-.13,.073)]
const LUNGE := [Vector3(.082,-.043,.146),Vector3(-.071,-.18,.19),Vector3(.045,.111,.105)]
const STANCES := [SIDE, OVERHEAD, RISING]
const STANDARD := [0,2,1]
const CHIEF := [1,0,1,2]
const BONE := [2,0,1]
# Duration / visual apex in metres / launch speed m/s. Casual attacks keep
# a brisk short hop, rising loads a higher arc, overhead gives a heavy stumble.
const SIDE_RECOIL := Vector3(.215,.15,4.52)
const RISING_RECOIL := Vector3(.295,.51,5.25)
const OVERHEAD_RECOIL := Vector3(.245,.10,4.66)

# Fit the detached fist to the handle once on the imported templates,
# before the crowd renderer records its offsets. The blade socket stays put.
static func fit_grip(model:Node3D, key:String) -> void:
	if key not in ["_runner_orc__Moss","_runner_orc__Ash","_runner_orc__CreamCrest",
			"_runner_orc__Slate","_runner_orc__RedAsh","_champion_orc__"]: return
	var hand:=model.find_child("HandR*",true,false) as Node3D
	if not hand: return
	var fist:=hand.find_child("HandMeshR*",true,false) as MeshInstance3D
	if fist:
		var grip:=Vector3(-.043,-.063,.368)
		fist.global_position=hand.to_global(grip)-fist.global_basis*fist.get_aabb().get_center()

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
	# A chief loads the blade early and keeps it poised, while the
	# scout flicks it through a shorter recovery. Contact remains 1.
	var heavy:bool=foe.family=="champion"
	var bone:bool=foe.family=="bone"
	var quick:bool=foe.family=="runner" or bone
	if phase<1.0:
		phase+=sin(PI*phase)*(.094 if heavy else -.038 if quick else 0.0)
	else:
		phase+=sin(PI*(phase-1.0))*(-.065 if heavy else .069 if quick else 0.0)
	var keys: Array=STANCES[style]
	var i:=0
	while i<keys.size()-2 and phase>float(keys[i+1][0]): i+=1
	var before: Array=keys[i]
	var after: Array=keys[i+1]
	# Ease into the held tell and back to guard; drive the actual swing all
	# the way through contact rather than slowing down there.
	var p:=clampf(inverse_lerp(float(before[0]),float(after[0]),phase),0.0,1.0)
	if i<2 or i==keys.size()-2: p=p*p*(3.0-2.0*p)
	var transfer:=smoothstep(.77,1.0,phase)*(1.0-smoothstep(1.0,1.28,phase))
	var power:=lerpf(1.0 if heavy else .84 if bone else .91,1.0,transfer)
	var hand: Vector3=(before[1] as Vector3).lerp(after[1],p)*power
	var wrist: Vector3=(before[2] as Vector3).lerp(after[2],p)*power
	var chest: Vector3=(before[3] as Vector3).lerp(after[3],p)*power
	if foe.get("short_blade",false):
		wrist+=Vector3(.48,.27,.0)*transfer
		hand.z+=.21*transfer
	elif bone:
		wrist+=BONE_GRIP[style]*transfer
		hand.z-=(.49 if style!=2 else .28)*transfer
		if style==1:
			var stop:=smoothstep(1.0,1.20,phase)*(1.0-smoothstep(1.30,1.65,phase))
			wrist.x-=.33*stop
			hand.y+=.045*stop
	var prep:=smoothstep(.02,.53,phase)*(1.0-smoothstep(.70,1.0,phase))
	var cut:=smoothstep(.76,1.10,phase)*(1.0-smoothstep(1.29,1.88,phase))
	var sink:=smoothstep(1.0,1.26,phase)*(1.0-smoothstep(1.29,1.67,phase))
	var mass:=1.19 if heavy else .84 if quick else 1.0
	var load:Vector3=(HIPS[style]*prep+LUNGE[style]*cut)*mass
	var guard:Vector3=BRACE[style]*prep+RELEASE[style]*cut
	var nod:=Vector3(.17*sink-.055*prep,0,chest.z*-.14)
	return {"hand":hand,"wrist":wrist,"chest":chest,"layer":smoothstep(0,.35,phase)*(1.0-smoothstep(1.45,2.0,phase)),
		"style":style,"load":load,"guard":guard,"nod":nod}

static func apply(name: String, rest: Array, pose: Dictionary, banner: bool) -> void:
	var gain: float=pose.layer
	if gain<.001: return
	var part: Node3D=rest[0]
	var pos: Vector3=rest[1]
	var rot: Vector3=rest[2]
	var wrist: Vector3=pose.wrist
	var chest: Vector3=pose.chest
	match name:
		"HandR":
			pos+=pose.hand
			# Compose in rig space, including the skeleton's canted grip.
			var swing:=Basis.from_euler(wrist)*Basis.from_euler(rot)
			part.quaternion=part.quaternion.slerp(swing.get_rotation_quaternion(),gain)
			part.position=part.position.lerp(pos,gain)
			return
		"HandL":
			if banner: return # Carry the standard on its own gait.
			pos+=pose.guard
			rot+=Vector3(-wrist.x*.27,-chest.y*.25,chest.z*-.42)
		"BodyPivot":
			pos+=pose.load
			rot+=chest
		"HeadPivot":
			rot+=Vector3(-chest.x*.70,-chest.y*.76,-chest.z*.55)+pose.nod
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
