extends RefCounted
## The AnimationPlayer is sampled on the siege clock. A normal playback
## crossfade cannot advance when the player is paused and driven with seek().
## Blend only the upper body, leaving the planted feet and cast times intact.
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")

enum { CUT, CRUSH, POUNCE, CAST, LUNGE }
var _style := CUT
var _turn := 1.0
var _mass := 0.0
var _span := 0.0
var _support := 1.0
var _body := -1
var _head := -1
var _second := -1
var _joints := PackedInt32Array()
var _angles: Array[Quaternion] = []
var _points := PackedVector3Array()
var _scales := PackedVector3Array()
var _push := Vector2.ZERO
var _power := 0.0
var _until := -1.0
var _duration := .1

func _init(id: String, rig: Skeleton3D) -> void:
	var stats: Dictionary = ROSTER.UNITS[id]
	_mass = smoothstep(1,6,stats.threat)
	# In these rigs the first child of Motion carries the torso. It never
	# includes the feet on the humanoid models. Other rigs pivot in place.
	_body = rig.get_bone_children(rig.find_bone(&"Motion"))[0]
	_joints.append(_body)
	var torso := rig.get_bone_name(_body)
	# On these rigs the supporting feet, wheels or mantle are children of
	# the torso too. Keep the authored ground contact under the added load.
	if torso==&"Avalanche":
		# All four boots are independent. Blend their last planted pose
		# and the segmented trunk into the first keys of the next action.
		_support=0.
		for joint in [&"Thigh0",&"Thigh1",&"Thigh2",&"Thigh3",&"Mammoth",&"Trunk",&"Trumpet",&"Ear0",&"Ear1"]:
			_joints.append(rig.find_bone(joint))
	elif torso in [&"Thorax",&"Carapace",&"Axles",&"Belly",&"Bastion",&"Brew",&"Carriage",&"Burrow",&"Trebuchet"] or id=="16-snail":
		_support = .08
	if torso in [&"Body",&"Trunk",&"Stem",&"Toad"]:
		_span = clampf(rig.get_bone_rest(_body).origin.y,.36,2.0)
	for name in [&"HeadA",&"Head",&"Helmet",&"CapHinge",&"Neck",&"Skull",&"Hood",&"Chin",&"Sprout"]:
		_head = rig.find_bone(name)
		if _head>=0: break
	for name in [&"HeadB",&"GripL",&"GripR",&"HandL",&"HandR",&"GauntletL",&"GauntletR"]:
		var joint := rig.find_bone(name)
		if joint>=0:
			_joints.append(joint)
			if name==&"HeadB": _second = joint
	if _head>=0: _joints.append(_head)
	# A left-held tool and a right-held tool load opposite shoulders.
	if id in ["01-drummer","02-horn","05-cook","07-ironmaw"]: _turn = -1.0
	if ROSTER.RANGED.PROFILES.has(id) or id in ["B03-lich","B06-eclipse"]:
		_style = CAST
	elif id in ["14-toad","15-cap","26-mimic","52-slime","53-imp"]:
		_style = POUNCE
	elif stats.type=="champion":
		_style = CRUSH
	elif stats.type=="runner" or _span==0.0:
		_style = LUNGE

func capture(rig: Skeleton3D, clip: StringName, now: float) -> void:
	_duration = .047 if clip==&"Hurt" else .082 if clip==&"Attack" else .115
	_until = now+_duration
	_angles.resize(_joints.size())
	_points.resize(_joints.size())
	_scales.resize(_joints.size())
	for i in _joints.size():
		var b := _joints[i]
		_angles[i] = rig.get_bone_pose_rotation(b)
		_points[i] = rig.get_bone_pose_position(b)
		_scales[i] = rig.get_bone_pose_scale(b)

func blending() -> bool:
	return _until>=0.0

func blend(rig: Skeleton3D, now: float, swing := 0.0) -> void:
	# A late first sample (slow frame or interruption) must never soften
	# the contact itself. Use the actual weapon socket by mid-swing.
	if now>=_until or swing>=.55:
		_until = -1.0
		return
	var mix := smoothstep(0.0,1.0,maxf(1.0-(_until-now)/_duration,swing/.55))
	for i in _joints.size():
		var b := _joints[i]
		rig.set_bone_pose_rotation(b,_angles[i].slerp(rig.get_bone_pose_rotation(b),mix))
		rig.set_bone_pose_position(b,_points[i].lerp(rig.get_bone_pose_position(b),mix))
		rig.set_bone_pose_scale(b,_scales[i].lerp(rig.get_bone_pose_scale(b),mix))

func _turn_joint(rig: Skeleton3D, bone: int, rotation: Vector3) -> void:
	rig.set_bone_pose_rotation(bone,Quaternion.from_euler(rotation)*rig.get_bone_pose_rotation(bone))

func _pose(rig: Skeleton3D, offset: Vector3, tilt: Vector3, look: Vector3) -> void:
	if _span>0.0:
		rig.set_bone_pose_position(_body,rig.get_bone_pose_position(_body)+offset*_span)
	_turn_joint(rig,_body,tilt)
	if _head>=0: _turn_joint(rig,_head,look)
	if _second>=0: _turn_joint(rig,_second,Vector3(.62*look.x,look.y*.36,-.8*look.z))

func strike(rig: Skeleton3D, frame: float, contact: float) -> void:
	# The clip supplies weapon motion. Add a held load, a fast release and
	# a smaller follow-through. Both envelopes vanish at the authored hit.
	var t := frame/contact
	var wind := smoothstep(.03,.54,t)*(1.0-smoothstep(.71,1.0,t))
	var u := (frame-contact)/(1.0-contact)
	var follow := smoothstep(0,.23,u)*(1.0-smoothstep(.27,.96,u))
	var weight := wind-.64*follow
	var tilt: Vector3
	var move: Vector3
	match _style:
		CRUSH:
			move = Vector3(.087*_turn*weight,-.13*wind-.094*follow,.105*weight)
			tilt = Vector3(.19*weight,.26*_turn*weight,-.14*_turn*weight)
		POUNCE:
			move = Vector3(0,-.17*wind+.06*follow,.085*weight)
			tilt = Vector3(-.2*wind+.13*follow,.06*weight,.09*weight)
		CAST:
			move = Vector3(.052*wind,.125*weight,.115*weight)
			tilt = Vector3(.145*weight,-.17*weight,-.085*weight)
		LUNGE:
			move = Vector3(0,-.08*wind,.157*weight)
			tilt = Vector3(-.13*wind-.17*follow,.135*weight,-.092*weight)
		_:
			move = Vector3(.09*_turn*weight,-.065*wind,.065*weight)
			tilt = Vector3(.064*weight,.32*_turn*weight,-.15*_turn*weight)
	_pose(rig,move,tilt*_support,tilt*-.67)

func impact(local_push: Vector2, gain: float) -> void:
	_push = local_push.normalized() if local_push.is_finite() else Vector2.ZERO
	_power = clampf(gain,.0,1.0)*lerpf(1.0,.48,_mass)

func recoil(rig: Skeleton3D, age: float) -> void:
	if _power<=0.0: return
	var t := age/.42
	# Chest recoils first, then the head catches up as the body settles.
	var shove := smoothstep(0,.18,t)*(1.0-smoothstep(.2,.60,t))
	var settle := smoothstep(.4,.66,t)*(1.0-smoothstep(.66,1.0,t))
	var lag := smoothstep(.1,.32,t)*(1.0-smoothstep(.32,.84,t))
	var force := _push*((shove-.23*settle)*_power)
	var move := Vector3(.19*force.x,-.075*lag*_power,.13*force.y)
	var tilt := Vector3(.19*force.y,-.21*force.x,-.34*force.x)
	var look := Vector3(.16*_push.y,.24*_push.x,-.18*_push.x)*((lag-.86*shove)*_power)
	_pose(rig,move,tilt,look)
