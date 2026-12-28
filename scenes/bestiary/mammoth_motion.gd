extends RefCounted
## The glacier carries its four boots on the same root as its body. Reuse
## the closed thigh islands as rounded caps above the studded cuffs. The
## skin, its inverse binds, LODs and materials remain shared with the GLB.
const ID := "B09-glacier"
const LAND := 26
const BODY_Y := 4.2
const SOLE := 1.145
const CAP := Vector3(.95,.31,.95)
const BOOT := Vector3(1.,.8,1.)
const THIGHS := [&"Thigh0",&"Thigh1",&"Thigh2",&"Thigh3"]
const SHIFTS := [.375,.125,.875,.625]
const EARS := [&"Ear0",&"Ear1"]
const UP := Vector3.UP
var _clip: Animation
var _path: String
var _time: float
var _tracks := {}
var _neck: Vector3
var _eyes: Array[StringName]=[]

static func _pad(i: int) -> Vector3:
	return Vector3(1.46 if i<2 else -1.46,SOLE,2.24 if i%2==0 else -1.65)

static func _cap(i: int) -> Vector3:
	return Vector3(-.09 if i<2 else .09,.385,-.21 if i%2==0 else .21)

static func bind(rig: Skeleton3D) -> float:
	var root:=rig.find_bone(&"Motion")
	var torso:=rig.find_bone(&"Avalanche")
	# Preserve the head and eye sockets' global bind transforms. Only
	# animation keys raise the trunk and crystals above the new boots.
	var rest:=rig.get_bone_global_rest(torso)
	rig.set_bone_rest(root,Transform3D.IDENTITY)
	rig.set_bone_rest(torso,rest)
	for i in 4:
		var thigh:=rig.find_bone(THIGHS[i])
		var boot:=rig.find_bone("Pillar"+str(i))
		rig.set_bone_parent(thigh,root)
		rig.set_bone_rest(thigh,Transform3D(Basis.from_scale(CAP),_pad(i)+_cap(i)))
		rig.set_bone_rest(boot,Transform3D(Basis.from_scale(BOOT/CAP),-_cap(i)/CAP))
	rig.reset_bone_poses()
	return BODY_Y-rest.origin.y

# Bake the five actions only once, including the exact hit and landing
# frames. No inverse kinematics or additional draw calls during a siege.
func build(rig: Skeleton3D, source: Animation) -> AnimationLibrary:
	_path=String(source.track_get_path(0)).get_slice(":",0)+":"
	_neck=rig.get_bone_rest(rig.find_bone(&"Mammoth")).origin
	for eye in [&"FrontierEye0",&"FrontierEye1"]:
		if rig.find_bone(eye)>=0: _eyes.append(eye)
	var library:=AnimationLibrary.new()
	for action in [&"Move",&"Attack",&"Hurt",&"Skill",&"Death"]:
		_clip=Animation.new()
		_tracks.clear()
		_clip.length={&"Move":.8,&"Attack":1.,&"Hurt":.42,&"Skill":2.,&"Death":1.5}[action]
		if action==&"Move": _clip.loop_mode=Animation.LOOP_LINEAR
		for k in ceili(_clip.length*30.)+1:
			_time=minf(k/30.,_clip.length)
			match action:
				&"Move": _walk(_time/_clip.length)
				&"Attack": _strike(_time)
				&"Hurt": _flinch(_time)
				&"Skill": _rally(_time)
				&"Death": _fall(_time)
		library.add_animation(action,_clip)
	return library

func _track(joint: StringName, type: Animation.TrackType) -> int:
	var key:=String(joint)+str(type)
	if not _tracks.has(key):
		var slot:=_clip.add_track(type)
		_clip.track_set_path(slot,NodePath(_path+String(joint)))
		_tracks[key]=slot
	return _tracks[key]

func _place(joint: StringName, point: Vector3) -> void:
	_clip.position_track_insert_key(_track(joint,Animation.TYPE_POSITION_3D),_time,point)

func _turn(joint: StringName, degrees: Vector3) -> void:
	var rotation:=Quaternion.from_euler(degrees*PI/180.)
	_clip.rotation_track_insert_key(_track(joint,Animation.TYPE_ROTATION_3D),_time,rotation)

func _body(center: Vector3, tilt: Vector3, nod: Vector3, sink := 0.) -> void:
	_place(&"Avalanche",center)
	_turn(&"Avalanche",tilt)
	_place(&"Mammoth",_neck-UP*sink)
	_turn(&"Mammoth",nod)

func _trunk(base: Vector3, tip: Vector3, flare: float, flutter: float) -> void:
	_turn(&"Trunk",base)
	_turn(&"Trumpet",tip)
	for side in 2:
		var sign_x:=1. if side==0 else -1.
		_turn(EARS[side],Vector3(-.3*flutter,sign_x*flare,sign_x*flutter))

func _foot(i: int, shift:=Vector3.ZERO, angles:=Vector3.ZERO) -> void:
	var pivot:=_pad(i)+shift
	_place(THIGHS[i],pivot+Quaternion.from_euler(angles*PI/180.)*_cap(i))
	_turn(THIGHS[i],angles)

func _walk(phase: float) -> void:
	var sway:=sin(phase*TAU)
	var rise:=cos(phase*TAU*2.)
	_body(Vector3(.085*sway,BODY_Y+.07*rise,.3),Vector3(-2.*rise,2.6*sway,-2.7*sway),Vector3(1.8*rise,-2.*sway,1.7*sway))
	_trunk(Vector3(-9.-3.*rise,1.5*sway,0),Vector3(-9.,0,-3.*sway),-5.*rise,5.*sway)
	# Fore-aft travel follows the actual distance in BestiaryStride.
	for i in 4:
		var u:=clampf((fposmod(phase-SHIFTS[i],1.)-.25)*2.,0.,1.)
		var lift:=sin(u*PI)
		_foot(i,UP*(.33*lift*lift),Vector3(-10.*sin(TAU*u)*lift,0,0))

func _strike(t: float) -> void:
	# Rock onto the hind pair. The front boots plant just before the
	# trunk uncurls. The distal rim is the striking surface at 0.50 s.
	var wind:=smoothstep(0.,.26,t)*(1.-smoothstep(.315,.477,t))
	var drive:=smoothstep(.33,.50,t)*(1.-smoothstep(.50,.84,t))
	var lag:=smoothstep(.365,.5,t)*(1.-smoothstep(.53,.87,t))
	var recoil:=smoothstep(.50,.60,t)*(1.-smoothstep(.61,.94,t))
	var ease:=smoothstep(.67,.82,t)*(1.-smoothstep(.84,1.,t))
	var center:=Vector3(.125*wind,BODY_Y+.56*wind-.18*drive+.13*recoil,.3+.52*wind-.79*drive+.17*recoil)
	# Hold the shoulder behind the rim while it passes over the tusks,
	# then extend the last half metre only at the bottom of the arc.
	center.z+=.55*smoothstep(.30,.41,t)*(1.-smoothstep(.437,.5,t))
	center.z+=.32*smoothstep(.56,.68,t)*(1.-smoothstep(.71,.87,t))
	_body(center,Vector3(12.*wind-11.*drive,5.*wind,-4.*wind),Vector3(12.*wind-5.*drive+5.*recoil,-10.*wind,3.*wind))
	_trunk(Vector3(-9.+25.*wind-38.*drive-14.*recoil,12.*wind-10.*recoil,2.*wind),
		Vector3(-9.+19.*wind-41.*lag-14.*recoil+15.*ease,-8.*wind,8.*recoil),28.*wind-21.*lag,12.*wind-10.*recoil)
	for i in 4:
		if i%2==0:
			_foot(i)
			continue
		var offset:=.042 if i==3 else 0.
		var lift:=smoothstep(.04+offset,.24+offset,t)*(1.-smoothstep(.31+offset,.43+offset,t))
		_foot(i,Vector3(0,.64*lift,-.28*lift),Vector3(16.*lift,0,0))

func _flinch(t: float) -> void:
	var shock:=smoothstep(0.,.075,t)*(1.-smoothstep(.09,.35,t))
	var lag:=smoothstep(.06,.18,t)*(1.-smoothstep(.20,.42,t))
	_body(Vector3(0,BODY_Y-.11*shock,.3+.18*shock),Vector3(4.*shock,0,0),Vector3(-12.*lag,0,0))
	_trunk(Vector3(-9.+18.*shock,0,0),Vector3(-9.+16.*lag,0,0),-22.*shock,9.*lag)
	for i in 4: _foot(i)

func _rally(t: float) -> void:
	# Raise the trunk to trumpet, then stamp out the ice ward at 1.10 s.
	var call:=smoothstep(.04,.75,t)*(1.-smoothstep(1.17,1.98,t))
	var up:=smoothstep(.36,.92,t)*(1.-smoothstep(.93,1.1,t))
	var stamp:=smoothstep(.97,1.1,t)*(1.-smoothstep(1.1,1.39,t))
	var flutter:=sin(18.*t)*call
	_body(Vector3(0,BODY_Y+.57*up-.18*stamp,.3+.36*up),Vector3(15.*up-5.*stamp,0,0),Vector3(16.*call-6.*stamp,0,0))
	_trunk(Vector3(-9.+36.*call,4.*flutter,0),Vector3(-9.-21.*call,0,6.*flutter),26.*call+5.*flutter,17.*up-11.*stamp)
	for i in 4:
		var lift:=up if i%2==1 else 0.
		_foot(i,Vector3(0,.72*lift,-.17*lift),Vector3(14.*lift,0,0))

func _fall(t: float) -> void:
	var land:=LAND/30.
	var brace:=smoothstep(0.,.18,t)*(1.-smoothstep(.21,.42,t))
	var drop:=clampf((t-.27)/(land-.27),0.,1.)
	var bounce:=smoothstep(land,.961,t)*(1.-smoothstep(.961,1.12,t))
	var stagger:=smoothstep(.14,.45,t)*(1.-smoothstep(.48,land,t))
	var height:=lerpf(BODY_Y,2.104,drop*drop)-.16*brace+.145*bounce
	# The chest stops level on the ground. Head, ears and trunk settle
	# afterwards, each with a smaller delayed rebound.
	var nod:=smoothstep(.61,1.02,t)-.14*smoothstep(1.02,1.1,t)*(1.-smoothstep(1.1,1.26,t))
	var limp:=smoothstep(.74,1.22,t)
	var last:=smoothstep(.84,1.33,t)
	_body(Vector3(.15*stagger,height,.3-.27*drop),Vector3(-6.*stagger,0,-5.*stagger),
		Vector3(-8.*brace+11.*stagger-17.*nod,4.*stagger,5.*stagger),.224*nod)
	_trunk(Vector3(-9.-17.*brace+17.*stagger-39.55*limp,25.*limp,5.*limp),
		Vector3(-9.+21.*stagger-39.*last,0,0),17.*stagger-20.*limp,-9.*stagger-26.*last)
	for eye in _eyes:
		var shut:=smoothstep(.69,.97,t)
		_clip.scale_track_insert_key(_track(eye,Animation.TYPE_SCALE_3D),t,Vector3(1.,1.-.97*shut,1.))
	for i in 4:
		var sign_x:=1. if i<2 else -1.
		var rear:=i%2==0
		var delay:=(.085 if rear else 0.)+(.032 if i<2 else 0.)
		var slide:=smoothstep(.265+delay,.95+delay,t)
		var roll:=(69. if rear else 75.)*slide
		var skid:=slide+.047*bounce
		var move:=Vector3(sign_x*(1.78 if rear else 1.66)*skid,_floor(roll)-SOLE,(.58 if rear else -.78)*skid)
		_foot(i,move,Vector3(0,sign_x*(18. if rear else -24.)*slide,sign_x*roll))

# As the boot tips outwards the sole, heel then cuff support its weight.
# These are the lower hull's four extreme points in the boot's roll plane.
func _floor(degrees: float) -> float:
	var s:=sin(deg_to_rad(degrees))
	var c:=cos(deg_to_rad(degrees))
	return maxf(maxf(SOLE*c+.427*s,1.07*c+.876*s),maxf(.937*c+.918*s,.036*c+.94*s))
