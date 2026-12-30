extends RefCounted
## Apply ground contact after Move, without advancing the animation clock.
## All positions are in rig space, with the previous frame transformed
## into the current one. This keeps the pivot independent of camera yaw.
const STAND_SPEED := .06
const SOLE_HEIGHT := .036
const TURN_LEAD := .124
const TAP_TIME := .16
const HINGES := {
	"08-reaver":"Tibia", "11-stinger":"Tibia", "B02-matriarch":"Tibia",
	"56-ballista":"Spike", "B04-crab":"Knee",
}

var _joints:=PackedInt32Array()
var _linked:=false
var _source:Array[Transform3D]=[]
var _applied:=false
var _ground:Array[Transform3D]=[]
var _hold:=-1.
var _weight:=0.
var _advance:=0.
var _length:float
var _touch:float
var _pads:=PackedVector3Array()
var _last:=PackedVector3Array()
var _shift:=PackedVector3Array()
var _space:=Transform3D.IDENTITY
var _tracking:=false
var _taps:=PackedFloat32Array()
var _pivots:=0

func _init(id:String, rig:Skeleton3D, feet:PackedInt32Array, pads:PackedVector3Array, stride:float, scale:float) -> void:
	_touch=SOLE_HEIGHT/scale
	_length=stride
	if HINGES.has(id):
		_linked=true
		for i in rig.get_bone_count():
			if String(rig.get_bone_name(i)).begins_with(HINGES[id]):
				_joints.append(rig.get_bone_parent(i))
				_joints.append(i)
	elif not feet.is_empty():
		_joints=feet
	elif rig.find_bone(&"FootL")>=0:
		_joints=PackedInt32Array([rig.find_bone(&"FootL"),rig.find_bone(&"FootR")])

	for i in range(1 if _linked else 0,_joints.size(),2 if _linked else 1):
		var bone:=_joints[i]
		var rest:=rig.get_bone_global_rest(bone).origin
		var point:=Vector3(0.,-rest.y,0.)
		if _linked: point=_toe(id,rig.get_bone_name(bone),rest)
		elif not pads.is_empty(): point=pads[i]
		elif id=="B09-glacier":
			# Its cuffs are rigid children of the four independent caps.
			var boot:=rig.get_bone_global_rest(rig.find_bone("Pillar"+str(i)))
			point=rig.get_bone_global_rest(bone).affine_inverse()*(boot*Vector3(0.,-1.431,-.627))
		_pads.append(point)
	_source.resize(_joints.size())
	_ground.resize(_joints.size())
	_last.resize(_pads.size())
	_shift.resize(_pads.size())
	_taps.resize(_pads.size())

# Sole centres relative to the pivots of angled lower legs.
static func _toe(id:String, joint:String, rest:Vector3) -> Vector3:
	var side:=signf(rest.x)
	match id:
		"08-reaver": return Vector3(.28*side,-rest.y,.33 if rest.z>0 else -.35)
		"11-stinger": return Vector3(.23*side,-rest.y,.37 if rest.z>0 else -.28)
		"B02-matriarch":
			var foot:Vector2=[Vector2(1.08,-1.22),Vector2(1.34,-1.16),Vector2(1.76,.01),Vector2(1.61,1.16)][int(joint.right(1))]
			return Vector3(foot.x*side,-rest.y,foot.y)
		"56-ballista": return Vector3(.095*side,-rest.y,.09*signf(rest.z))
		"B04-crab": return Vector3(.95*side,-rest.y,.86*signf(rest.z))
	return Vector3(0.,-rest.y,0.)

# Keep the raw channels intact for unkeyed joints and combat transitions.
func release(rig:Skeleton3D, interrupted:bool) -> void:
	if _applied:
		for i in _source.size(): rig.set_bone_pose(_joints[i],_source[i])
		_applied=false
	if interrupted:
		_tracking=false
		_hold=-1.
		_weight=0.

func _plant(rig:Skeleton3D) -> void:
	_advance=0.
	for i in _joints.size():
		var bone:=_joints[i]
		var goal:=rig.get_bone_rest(bone) if _linked and i%2 else rig.get_bone_global_rest(bone)
		if not _linked:
			# The supporting boot stays put. Only the raised boot comes
			# back under the body, leaving a staggered stance.
			var at:=rig.get_bone_global_pose(bone).origin
			var lift:=smoothstep(.012,.13,at.y-goal.origin.y)
			goal.origin.x=lerpf(at.x,goal.origin.x,lift*.76)
			goal.origin.z=lerpf(at.z,goal.origin.z,lift*.76)
		_ground[i]=goal

# A stationary fighter returning from an action already has a planted
# stance. Do not expose the interrupted run frame between attacks.
func recover(rig:Skeleton3D) -> void:
	_plant(rig)
	_weight=1.

func update(rig:Skeleton3D, now:float, dt:float, travel:float, aiming:bool, visible:bool) -> void:
	if _joints.is_empty(): return
	var moving:=travel>dt*STAND_SPEED
	# A skipped frame cannot carry a world lock. Reacquire from the
	# current stride before the first full-rate step in view.
	if not visible and moving:
		_tracking=false
		_weight=0.
		_hold=-1.
		return
	var current:=rig.global_transform
	var delta2:=current.origin.distance_squared_to(_space.origin)
	var track:=visible and (not moving or delta2>1e-10)
	var locked:=track and _tracking and delta2<.42*.42
	# Stay asleep on a planted pose. A turn, a new sample or a
	# pending pivot still has to place the feet.
	if locked and not moving and _weight>=1. and _applied and _pivots==0 and current==_space:
		return
	var shift:=current.affine_inverse()*_space if locked else Transform3D.IDENTITY
	_space=current
	_tracking=track
	if not locked:
		_taps.fill(0.)
		_pivots=0
		_shift.fill(Vector3.ZERO)
	if moving:
		_hold=-1.
		_advance+=travel
		_weight=maxf(0.,_weight-dt*7.5)
	else:
		if _hold<0.: _hold=now
		if _weight==0. and now-_hold < (.035 if aiming else .26):
			if not aiming: return
		else:
			if _weight==0.: _plant(rig)
			_weight=minf(1.,_weight+dt*6.5)
	if _applied: release(rig,false)
	if _weight<=0. and not track: return
	_applied=true
	var t:=smoothstep(0.,1.,_weight)
	for i in _joints.size():
		var bone:=_joints[i]
		var local:=rig.get_bone_pose(bone)
		_source[i]=local
		if _weight>0.:
			var goal:=_ground[i]
			if _linked and i%2:
				rig.set_bone_pose(bone,local.interpolate_with(goal,t))
			else:
				goal.origin.z+=_advance
				rig.set_bone_global_pose(bone,rig.get_bone_global_pose(bone).interpolate_with(goal,t))
		if track and (not _linked or i%2):
			_support(rig,bone,i/2 if _linked else i,shift,locked,dt)

# Carry each loaded sole into the new body frame. Leave the authored
# vertical arc intact and release the correction during toe-off.
func _support(rig:Skeleton3D, bone:int, i:int, shift:Transform3D, locked:bool, dt:float) -> void:
	var pose:=rig.get_bone_global_pose(bone)
	var point:=pose*_pads[i]
	if not locked:
		_last[i]=point
		return
	var cap:=maxf(_length*.34,point.length()*.245)
	var offset:=Vector3.ZERO
	var low:=point.y<=_touch and _last[i].y<=_touch
	var lead:=(point-shift.basis*point)*(TURN_LEAD/dt)
	lead.y=0.
	lead=lead.limit_length(.72*cap)
	if low or _taps[i]>0.:
		offset=shift*_last[i]-point
		offset.y=0.
		# Transfer the load while the body turns. Broad stances can
		# run out of reach even while travelling at walking speed.
		var turn:=absf(shift.basis.z.x)>.001
		var loaded:=offset.length_squared()>cap*cap*(.22 if _weight>.9 else .46)
		var wide:=_pads.size()>2 and offset.dot(lead)<0.
		var lift:=turn and loaded and _pivots<_pads.size()/2 and (_weight>.9 or wide)
		if _taps[i]>0. or lift:
			if _taps[i]==0.: _pivots+=1
			offset=_pivot(i,offset,lead,point.y,dt)
		offset=offset.limit_length(cap)
	else:
		offset=(shift.basis*_shift[i]).move_toward(lead,dt*_length*3.6)
	# Keep left and right boots on their own side of the spine.
	var inward:=maxf(.0,absf(point.x)-.08*_length)
	if offset.x*signf(point.x)<-inward: offset.x=-inward*signf(point.x)
	_shift[i]=offset
	_last[i]=point+offset
	if offset.length_squared()<.0000001: return
	if _linked:
		_last[i]=aim_leg(rig,bone,pose,point,point+offset)
		_shift[i]=_last[i]-point
	else:
		pose.origin+=offset
		rig.set_bone_global_pose(bone,pose)

# Transfer the correction to the next support point. Ease out of
# world lock early to avoid whipping a leg around as the body turns.
func _pivot(i:int, offset:Vector3, lead:Vector3, height:float, dt:float) -> Vector3:
	var t:=_taps[i]
	var next:=minf(1.,t+dt/TAP_TIME)
	var before:=smoothstep(0.,1.,t)
	var progress:=smoothstep(0.,1.,next)
	offset=offset.lerp(_shift[i],smoothstep(0.,.40,t))
	offset=offset.lerp(lead*.64,(progress-before)/maxf(.00001,1.-before))
	offset.y=maxf(0.,sin(PI*next)*_length*.10-maxf(height,0.))
	if next>=1.:
		_pivots-=1
		next=0.
	_taps[i]=next
	return offset

# Solve the triangle in the authored bend plane. Rotate both links instead
# of dragging the end bone off its socket. Never stretch past full extension.
static func aim_leg(rig: Skeleton3D, b: int, knee: Transform3D, toe: Vector3, anchor: Vector3) -> Vector3:
	var hip:=rig.get_bone_parent(b)
	var root:=rig.get_bone_global_pose(hip)
	var thigh:=knee.origin-root.origin
	var shin:=toe-knee.origin
	# If a wide turn puts the goal beyond extension, give up some
	# horizontal reach without pulling the planted toe off the floor.
	var upper:=thigh.length()
	var lower:=shin.length()
	var limit:=upper+lower-.001
	var delta:=anchor-root.origin
	if delta.length_squared()>limit*limit and absf(delta.y)<limit:
		var flat:=Vector2(delta.x,delta.z).limit_length(sqrt(maxf(0.,limit*limit-delta.y*delta.y)))
		anchor=root.origin+Vector3(flat.x,delta.y,flat.y)
	var axis:=root.origin.direction_to(anchor)
	var bend:=thigh.slide(axis).normalized()
	if minf(upper,lower)<.002 or bend.is_zero_approx(): return toe
	var d:=clampf(root.origin.distance_to(anchor),absf(upper-lower)+.001,limit)
	var along:=(thigh.length_squared()-shin.length_squared()+d*d)/(2.0*d)
	var reach:=axis*along+bend*sqrt(maxf(.0,thigh.length_squared()-along*along))
	root.basis=Basis(Quaternion(thigh.normalized(),reach.normalized()))*root.basis
	knee.basis=Basis(Quaternion(shin.normalized(),(axis*d-reach).normalized()))*knee.basis
	knee.origin=root.origin+reach
	rig.set_bone_global_pose(hip,root)
	rig.set_bone_global_pose(b,knee)
	return root.origin+axis*d
