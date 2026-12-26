extends RefCounted
## Existing Stoneborn face meshes have independent pivots. Cache each rest
## pose once and sample absolutely so pausing or reposing cannot add drift.
var eyes:Array[Array]=[]
var locks:Array[Array]=[]
var blink_at:=1.73
var blink_start:=-1.0
var gaze:=Vector2.ZERO
var beard:=Vector2.ZERO

func setup(actor:Node3D)->void:
	for side in ["L","R"]:
		var eye:=actor.find_child("Eye"+side,true,false) as Node3D
		var brow:=actor.find_child("Brow"+side,true,false) as Node3D
		var pupil:=actor.find_child("Pupil"+side,true,false) as Node3D
		if eye and brow and pupil:
			eyes.append([eye,eye.scale,brow,brow.position,brow.rotation,pupil,pupil.position,1.0 if side=="L" else -1.0])
	for i in 5:
		var lock:=actor.find_child("BeardLobe"+str(i),true,false) as Node3D
		if lock: locks.append([lock,lock.rotation,1.0-absf(i-2)*.24])

func pose(time:float,dt:float,motion:RefCounted,weight:Dictionary,attack:float,hurt:Dictionary,alive:bool,jump:Dictionary)->void:
	if time>=blink_at:
		blink_start=time
		blink_at=time+3.45+.91*sin(time*4.3)
	var age:=time-blink_start
	var blink:=smoothstep(0,.045,age)*(1.0-smoothstep(.058,.136,age))
	var snap:=float(hurt.get("snap",0.0))
	var land:=float(weight.settle)
	var effort:=maxf(land,maxf(attack,maxf(snap,float(weight.sprint)*.68)))
	var look:=float(jump.get("look",0.0))*(1.0-attack)
	blink=maxf(blink,land*.53)
	var aim:=Vector2(motion.glance-motion.grip+motion.turn_look*2.7,.38*absf(motion.glance)-motion.grip-look)
	gaze=gaze.lerp(aim.limit_length(),1.0-exp(-dt*30.0))
	for data in eyes:
		var eye:Node3D=data[0]
		var brow:Node3D=data[2]
		var pupil:Node3D=data[5]
		var side:float=data[7]
		var open:=1.0-maxf(.93*blink,maxf(.19*effort,.73*snap)) if alive else .09
		eye.scale=data[1]*Vector3(1,open,1)
		brow.position=data[3]+Vector3.UP*(gaze.x*side*.029-effort*.031)
		brow.rotation=data[4]+Vector3(0,0,side*effort*.195+.10*gaze.x)
		var at:Vector3=data[6]
		at.x=clampf(at.x+gaze.x*.045,-.084,.084)
		at.y+=gaze.y*.041
		at.z-=absf(gaze.x)*.009
		pupil.position=at
	# Roots trail the head, with more freedom on the longer central locks.
	# Follow the live turn, deceleration and weight transfer, not a second gait.
	var sway:=Vector2(weight.chest_pitch*.51+weight.chest_y*.52-motion.brake*.21,weight.chest_roll*.9+motion.bank*.68)
	sway+=Vector2(-snap*.31-motion.grip*.45+look*.33-land*.26,-motion.glance*.15-motion.turn_drag*.49)
	beard=beard.lerp(sway.limit_length(.53),1.0-exp(-dt*16.0))
	for data in locks:
		var lock:Node3D=data[0]
		var bend:=sway.lerp(beard,float(data[2]))*float(data[2])
		lock.rotation=data[1]+Vector3(bend.x,0,bend.y)
