extends RefCounted
## Each Move clip is 0.8 s long, but the soles travel very different distances.
## Lengths are in unscaled model metres per cycle. A phase marks the middle
## of a planted step, measured at the lowest vertices of each supporting bone.
const Balance = preload("res://scenes/bestiary/bestiary_balance.gd")
const Carriage = preload("res://scenes/bestiary/bestiary_carriage.gd")
const CYCLE := .8
const FEET := ["FootL","FootR"]
const ALTERNATE := [0.0,.5]
const QUARTERS := [.375,.125,.875,.625]

var _carriage: Carriage
var balance: Balance
var metres := 0.0
var length := 0.0
var _bones := PackedInt32Array()
var _rest := PackedVector3Array()
var _centres := PackedFloat32Array()
var _direct := false
var _fixed_sockets := false
var _pads := PackedVector3Array()
var _articulated := false

func _init(id: String, rig: Skeleton3D, scale: float, serial := 0) -> void:
	_carriage=Carriage.new(id,rig,serial)
	balance=Balance.new(id,rig,_carriage._body,_carriage._head)
	# Several rigs already have linear contact tracks. Leave the authored
	# joints alone and match their exact travel, including the eight legs.
	match id:
		"01-drummer","02-horn","03-sapper","04-trapper","05-cook","06-climber","10-troll":
			length=.96
		"B01-gorr": length=3.51
		"08-reaver","11-stinger": length=.70
		"B02-matriarch": length=3.32
		# Two complete wheel revolutions in each vehicle loop.
		"29-ram": length=2.0*TAU*.303
		"55-grinder": length=2.0*TAU*.245
		"07-ironmaw": _bind(rig,1.02,["BootL","BootR"],[.25,.75])
		"13-stump": _bind(rig,.86,["RootsL","RootsR"],[.25,.75])
		"14-toad": _bind(rig,.86,["RearPawL","RearPawR","FrontPawL","FrontPawR"],[.94,.94,.84,.84])
		"15-cap": _bind(rig,.92,["ShoeL","ShoeR"],[.75,.75])
		"18-briar","20-gargoyle","26-mimic","27-reaper":
			_bind(rig,.85,["Foot-1","Foot1"],ALTERNATE)
		"30-kiln": _bind(rig,.74,["Foot-1Z-1","Foot-1Z1","Foot1Z-1","Foot1Z1"],QUARTERS)
		"49-hydra": _bind(rig,.74,["Paw0","Paw1","Paw2","Paw3"],QUARTERS)
		"51-cyclops": _bind(rig,.80,["Shoe0","Shoe1"],ALTERNATE)
		"56-ballista":
			_bind(rig,1.24,["Spike0","Spike1","Spike2","Spike3"],QUARTERS)
			_contacts(.095,.09,-.09,true)
			_shift(.03,.20)
		"57-cauldron":
			_bind(rig,.77,["Foot0","Foot1","Foot2","Foot3"],[.39,.84,.89,.34])
			_contacts(.25,.04,-.35)
			_fixed_sockets=true
		"59-flail": _bind(rig,.90,["Boot0","Boot1"],ALTERNATE)
		"60-throne": _bind(rig,.83,["Armrest0","Armrest1"],[.12,.62])
		"B03-lich": _bind(rig,2.52,FEET,ALTERNATE)
		"B04-crab":
			_bind(rig,3.8,["Knee-1Z-1","Knee-1Z1","Knee1Z-1","Knee1Z1"],[.19,.97,.53,.31])
			_contacts(.95,.86,-.86,true)
			_shift(.17,0)
		"B05-elder": _bind(rig,2.10,["Roots0","Roots1"],ALTERNATE)
		"B08-minotaur": _bind(rig,3.54,["Hoof0","Hoof1"],ALTERNATE)
		"B09-glacier":
			_bind(rig,2.45,["Pillar0","Pillar1","Pillar2","Pillar3"],QUARTERS)
			_contacts(0,-.63,-.63,true)
			_shift(.12,.34)
		"B10-dragon":
			_bind(rig,2.4,["Hock-1","Hock1"],ALTERNATE)
			_contacts(.41,-.47,-.47)
		_:
			# Short, sinusoidal strides need room for a natural cadence.
			if rig.find_bone("FootL")>=0: _bind(rig,.84,FEET,ALTERNATE)
	metres=length*scale

func _bind(rig: Skeleton3D, stride: float, names: Array, phases: Array) -> void:
	length=stride
	for joint in names:
		var b:=rig.find_bone(joint)
		_bones.append(b)
		_rest.append(rig.get_bone_global_rest(b).origin)
	_centres=PackedFloat32Array(phases)
	_direct=rig.get_bone_name(rig.get_bone_parent(_bones[0]))==&"Motion"

# Sole centres relative to the pivots of angled legs. For a two-link
# leg rotate the hip, keeping the knee attached throughout the stride.
func _contacts(width: float, rear: float, front: float, articulated:=false) -> void:
	_articulated=articulated
	for rest in _rest:
		_pads.append(Vector3(signf(rest.x)*width,-rest.y,rear if rest.z>0 else front))

# Articulated rigs close in from the bind stance as their weight settles.
func _shift(x: float, z: float) -> void:
	for i in _rest.size():
		var p:=_rest[i]
		_rest[i]-=Vector3(signf(p.x)*x,0,signf(p.z)*z)

# Rotation-only tracks do not overwrite offsets from the foot solver.
# Reset the cauldron sockets and the knees of the articulated legs so
# repeated world/local conversions cannot change their length over time.
func release(rig: Skeleton3D) -> void:
	balance.release(rig)
	_carriage.release(rig)
	if _fixed_sockets or _articulated:
		for b in _bones: rig.set_bone_pose_position(b,rig.get_bone_rest(b).origin)

# In model space the planted foot must move one metre back per metre
# travelled. Match that velocity on both sides of the swing using a cubic.
# The upper-body layer never alters authored vertical foot travel or roll.
func apply(rig: Skeleton3D, moment: float, now:=0.0) -> void:
	var phase:=moment/CYCLE
	_carriage.apply(rig,phase*TAU,now)
	balance.apply(rig)
	for i in _bones.size():
		var b:=_bones[i]
		var u:=fposmod(phase-_centres[i],1.0)
		var step:=(u-smoothstep(.25,.75,u))*length
		var rest:=_rest[i]
		if _direct:
			var foot:=rig.get_bone_pose_position(b)
			foot.x=rest.x
			foot.z=rest.z+step
			rig.set_bone_pose_position(b,foot)
			continue
		var pose:=rig.get_bone_global_pose(b)
		var pad:=_pads[i] if not _pads.is_empty() else Vector3(0,-rest.y,0)
		var point:=pose*pad
		var goal:=rest+pad+Vector3(0,point.y,step)
		if _articulated:
			if point.y<.30:
				_aim_leg(rig,b,pose,point,point.lerp(goal,1.0-smoothstep(.05,.30,point.y)))
		else:
			pose.origin+=goal-point
			rig.set_bone_global_pose(b,pose)

# Solve the triangle in the authored bend plane. Rotate both links instead
# of dragging the end bone off its socket. Never stretch past full extension.
func _aim_leg(rig: Skeleton3D, b: int, knee: Transform3D, toe: Vector3, anchor: Vector3) -> void:
	var hip:=rig.get_bone_parent(b)
	var root:=rig.get_bone_global_pose(hip)
	var thigh:=knee.origin-root.origin
	var shin:=toe-knee.origin
	var axis:=root.origin.direction_to(anchor)
	var bend:=thigh.slide(axis).normalized()
	var upper:=thigh.length()
	var lower:=shin.length()
	if minf(upper,lower)<.002 or bend.is_zero_approx(): return
	var d:=clampf(root.origin.distance_to(anchor),absf(upper-lower)+.001,upper+lower-.001)
	var along:=(thigh.length_squared()-shin.length_squared()+d*d)/(2.0*d)
	var reach:=axis*along+bend*sqrt(maxf(.0,thigh.length_squared()-along*along))
	root.basis=Basis(Quaternion(thigh.normalized(),reach.normalized()))*root.basis
	knee.basis=Basis(Quaternion(shin.normalized(),(axis*d-reach).normalized()))*knee.basis
	knee.origin=root.origin+reach
	rig.set_bone_global_pose(hip,root)
	rig.set_bone_global_pose(b,knee)

func rest_pose(rig: Skeleton3D, now: float, hovering:=false) -> void:
	balance.release(rig)
	_carriage.rest_pose(rig,now,hovering)
	balance.apply(rig)
