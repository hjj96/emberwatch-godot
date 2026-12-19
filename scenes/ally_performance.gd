extends RefCounted
## Only the visible Stoneborn rig. Travel, collision, role AI and strikes
## stay with the three existing controllers.
const FEET := [&"FootL",&"FootR"]
const FEATURES := [&"EyeL",&"EyeR",&"PupilL",&"PupilR",&"BrowL",&"BrowR"]
var model:Node3D
var joints:Dictionary
var face:Dictionary={}
var clock:=0.0
var seed_phase:=0.0
var rest_side:=1.0
var last:=Vector2.INF
var velocity:=Vector2.ZERO
var loaded_speed:=0.0
var load:=0.0
var launch:=0.0
var brake:=0.0
var carve:=0.0
var dip:=0.0
var arm:=0.0
var support_shift:=0.0
var pins:Array[Vector3]=[]
var plant_yaws:Array[float]=[]
var soles:Array[float]=[]
var swing:=-1
var next:=0
var phase:=0.0
var goal:=Vector3.ZERO
var goal_dir:=Vector2.UP
var from:=Vector3.ZERO
var from_yaw:=0.0
var span:=.68
var lift:=.14
var settle:=false
var last_footfall:=Vector3.INF
var footfalls:=0
var gaze:=Vector2.ZERO
var look_yaw:=0.0
var mood:=0.0
var blink_start:=-10.0
var blink_at:=1.0
var blink_seq:=0

func setup(actor:Node3D,parts:Dictionary,seed:int,source:Dictionary={})->void:
	model=actor
	joints=parts
	seed_phase=float(posmod(seed*29,119))/119.0
	rest_side=-1.0 if seed%2 else 1.0
	next=posmod(seed,2)
	blink_at=.85+2.55*seed_phase
	for id in FEATURES:
		var n:Node3D=model.find_child(String(id)+"*",true,false)
		if not n: continue
		var copy:Array=source.get(id,[])
		face[id]=[n,n.position,n.scale,n.rotation] if copy.is_empty() else [n,copy[1],copy[2],copy[3]]

func invalidate()->void:
	last=Vector2.INF
	swing=-1
	velocity=Vector2.ZERO
	load=0.0
	loaded_speed=0.0
	arm=0.0
	dip=0.0

func _xyz(v:Vector2)->Vector3:
	return Vector3(v.x,0.0,v.y)

func _terrain(game:Node3D,p:Vector3,sole:float)->Vector3:
	p.y=game.ground(Vector2(p.x,p.z))+sole
	return p

func _neutral(i:int)->Vector3:
	var row:Array=joints[FEET[i]]
	var shoe:Node3D=row[0]
	return shoe.get_parent_node_3d().to_global(row[1])

func _replant(game:Node3D)->void:
	pins.clear()
	plant_yaws.clear()
	soles.clear()
	for i in 2:
		var row:Array=joints[FEET[i]]
		var shoe:Node3D=row[0]
		var depth:=float(row[1].y)*shoe.get_parent_node_3d().global_basis.get_scale().y
		soles.append(depth)
		pins.append(_terrain(game,_neutral(i),depth))
		plant_yaws.append(model.rotation.y)
	swing=-1
	phase=0.0

func _begin(game:Node3D,i:int,dir:Vector2,speed:float)->void:
	swing=i
	phase=0.0
	settle=speed<.18
	from=pins[i]
	from_yaw=plant_yaws[i]
	span=.65+(seed_phase-.5)*.084+.26*smoothstep(1.7,4.35,speed)+.22*smoothstep(4.5,6.1,speed)
	lift=lerpf(.110,.210,smoothstep(1.25,4.3,speed)) if not settle else .058
	goal_dir=dir
	var p:=_neutral(i)+_xyz(dir)*span*(1.34 if not settle else 0.0)
	goal=_terrain(game,p,soles[i])

func _legs(game:Node3D,motion:Vector2,real_speed:float,aim:Vector2,dt:float)->void:
	last_footfall=Vector3.INF
	if swing>=0:
		var shoe:Node3D=joints[FEET[swing]][0]
		if real_speed<.14 and not settle:
			from=shoe.global_position
			from_yaw=wrapf(model.rotation.y+shoe.rotation.y-float(joints[FEET[swing]][2].y),-PI,PI)
			goal=_terrain(game,_neutral(swing),soles[swing])
			lift=.046
			phase=0.0
			settle=true
		var moved:=motion.length()
		if not settle and real_speed>.16:
			var dir:=motion.normalized()
			goal_dir=goal_dir.lerp(dir,1.0-exp(-24.0*dt)).normalized()
			if goal_dir.length_squared()<.2: goal_dir=dir
			# Predict the landing from the future hip at the end of the swing.
			var prediction:=_neutral(swing)+_xyz(goal_dir)*span*(.33+(1.0-phase)*.96)
			goal=_terrain(game,goal.lerp(prediction,1.0-exp(-24.0*dt)),soles[swing])
			var hold:=_neutral(1-swing)-pins[1-swing]
			moved*=1.0+.45*smoothstep(span*1.04,span*1.58,Vector2(hold.x,hold.z).length())
		phase=minf(1.0,phase+(dt/.185 if settle else moved/span))
		var ease:=smoothstep(0.0,1.0,phase)
		var point:=from.lerp(goal,ease)
		var hump:=sin(PI*phase)
		point.y+=pow(maxf(0.0,hump),1.29)*lift
		shoe.global_position=point
		var rest:Vector3=joints[FEET[swing]][2]
		shoe.rotation=rest+Vector3(-model.rotation.x-.25*sin(TAU*phase)*hump,angle_difference(model.rotation.y,lerp_angle(from_yaw,model.rotation.y,ease)),-model.rotation.z)
		if phase>=1.0:
			pins[swing]=goal
			plant_yaws[swing]=model.rotation.y
			next=1-swing
			swing=-1
			last_footfall=goal
			footfalls+=1
			if not settle: dip=maxf(dip,lerpf(.046,.10,load))
	if swing<0:
		var need:=_neutral(next)-pins[next]
		var err:=Vector2(need.x,need.z)
		var other:=_neutral(1-next)-pins[1-next]
		if real_speed>.19:
			var heading:=motion.normalized()
			if err.dot(heading)>.24 or err.length()>.47 or footfalls==0: _begin(game,next,heading,real_speed)
		elif err.length_squared()>.21*.21 or Vector2(other.x,other.z).length_squared()>.23*.23:
			var i:=next if err.length_squared()>=Vector2(other.x,other.z).length_squared() else 1-next
			_begin(game,i,aim,0.0)
	for i in 2:
		if i==swing and phase>0.0: continue
		var row:Array=joints[FEET[i]]
		var shoe:Node3D=row[0]
		shoe.global_position=pins[i]
		var rest:Vector3=row[2]
		shoe.rotation=rest+Vector3(-model.rotation.x,angle_difference(model.rotation.y,plant_yaws[i]),-model.rotation.z)

func _body(aim:Vector2,dt:float,real_speed:float,busy:float,carry:bool,alive:bool)->void:
	var breath:=sin(clock*3.2+seed_phase*TAU)*(1.0-load)*(1.0-busy)
	var idle:=(1.0-load)*(1.0-busy*.8)
	var pace_axis:=velocity.normalized() if velocity.length_squared()>.075 else aim
	var separation:Vector3=(joints.FootL[0] as Node3D).global_position-(joints.FootR[0] as Node3D).global_position if joints.has(&"FootL") and joints.has(&"FootR") else Vector3.ZERO
	var counter:=clampf(Vector2(separation.x,separation.z).dot(pace_axis)/.72,-1.0,1.0)*load
	arm=lerpf(arm,counter,1.0-exp(-dt*(13.0 if carry else 22.0)))
	var support:=rest_side*.45 if swing<0 else (1.0 if swing==1 else -1.0)*(1.0-smoothstep(.72,1.0,phase))
	support_shift=lerpf(support_shift,support*(.4+.6*load),1.0-exp(-19.0*dt))
	var sprint:=smoothstep(3.0,5.75,real_speed)
	for key in [&"HandR",&"HandL",&"BodyPivot",&"HeadPivot"]:
		var row:Array=joints.get(key,[])
		if row.is_empty(): continue
		var joint:Node3D=row[0]
		var p:Vector3=row[1]
		var r:Vector3=row[2]
		if alive:
			if key==&"HandL" or key==&"HandR":
				var side:=1.0 if key==&"HandL" else -1.0
				var weight:=arm*side*(1.0-busy*.88)
				p.z-=weight*lerpf(.18,.29,sprint)
				p.y+=absf(weight)*.069+breath*.017
				r.x+=weight*.39+brake*side*.17
				r.z+=side*(.041+.045*load)+rest_side*.073*idle
				if carry:
					p.z+=.34+weight*.096
					p.x-=side*.18
					p.y+=.13+dip*.50
					r.x-=.40
			elif key==&"BodyPivot":
				p.x+=support_shift*.117+idle*rest_side*.034
				p.y+=breath*.017-dip-brake*.065-launch*.056
				p.z+=launch*.078-brake*.083
				r.x+=load*lerpf(.073,.25,sprint)+launch*.319-brake*.312
				r.y+=arm*.113
				r.z+=-carve*.17-support_shift*.093
			else:
				r.x+=-.038*load-launch*.081+brake*.14+(.09 if carry else 0.0)
				r.z+=carve*.095+support_shift*.028+idle*rest_side*.033
				r.y+=look_yaw*.56-arm*.075
		joint.position=p
		joint.rotation=r

func _face(dt:float,target:Vector2,busy:float,carry:bool,alive:bool)->void:
	var period:=4.36+1.5*seed_phase
	var cycle:=fposmod(clock+seed_phase*period,period)
	var idle_glance:=smoothstep(.42,.75,cycle)*(1.0-smoothstep(1.12,1.49,cycle))*rest_side
	var turn:=clampf(target.x*1.04,-.73,.73) if target.length_squared()>.03 else idle_glance*.49
	look_yaw=lerpf(look_yaw,turn,1.0-exp(-13.0*dt))
	gaze=gaze.lerp(Vector2(turn*.70,-.24 if carry else .08*idle_glance),1.0-exp(-22.0*dt))
	mood=lerpf(mood,busy,1.0-exp(-12.0*dt))
	if clock>=blink_at:
		blink_start=clock
		blink_seq+=1
		blink_at=clock+2.4+float(posmod(blink_seq*37+int(seed_phase*107.0),101))/101.0*2.7
	var age:=clock-blink_start
	var blink:=smoothstep(0.0,.049,age)*(1.0-smoothstep(.064,.139,age))
	for key in face:
		var row:Array=face[key]
		var joint:Node3D=row[0]
		var p:Vector3=row[1]
		var r:Vector3=row[3]
		var scale:Vector3=row[2]
		if String(key).begins_with("Eye"):
			scale.y*=maxf(.07,(1.0-.925*blink) if alive else .13)
			joint.scale=scale
		elif String(key).begins_with("Pupil"):
			var offset:=gaze*.089
			p.x+=offset.x
			p.y+=offset.y
			p.z-=absf(offset.x)*.18
			joint.position=p
		else:
			var side:=1.0 if key==&"BrowL" else -1.0
			p.y+=side*gaze.x*.011-mood*.019
			r.z+=side*mood*.166+gaze.x*.058
			joint.position=p
			joint.rotation=r

func update(game:Node3D,at:Vector2,look:Vector2,interest:Vector2,dt:float,busy:=0.0,carry:=false,alive:=true)->void:
	clock+=maxf(0.0,dt)
	var yaw_before:=model.rotation.y
	if look.length_squared()>.002:
		var target:=atan2(-look.x,-look.y)
		model.rotation.y=lerp_angle(yaw_before,target,1.0-exp(-15.0*dt)) if last.is_finite() else target
	var aim:=Vector2.UP.rotated(-model.rotation.y)
	var valid:=last.is_finite() and last.distance_squared_to(at)<pow(maxf(.87,dt*11.0),2)
	var move:Vector2=at-last if valid else Vector2.ZERO
	last=at
	var speed:=move.length()/maxf(dt,.001)
	var mix:=1.0-exp(-15.0*dt)
	velocity=velocity.lerp(move/maxf(dt,.001),mix)
	var delta:=speed-loaded_speed
	launch=maxf(smoothstep(.3,3.8,delta),launch*exp(-dt*13.4))
	brake=maxf(smoothstep(.26,3.3,-delta),brake*exp(-dt*14.1))
	loaded_speed=lerpf(loaded_speed,speed,1.0-exp(-13.5*dt))
	load=lerpf(load,smoothstep(.16,2.52,speed),mix)
	carve=lerpf(carve,clampf(angle_difference(yaw_before,model.rotation.y)/maxf(dt,.001)*.086,-1.0,1.0)*load,1.0-exp(-13.1*dt))
	dip*=exp(-dt*20.0)
	if joints.has(&"FootL") and joints.has(&"FootR"):
		if not valid or pins.is_empty(): _replant(game)
		if alive:
			_legs(game,move,speed,aim,dt)
		else:
			for i in 2:
				var row:Array=joints[FEET[i]]
				(row[0] as Node3D).position=row[1]
				(row[0] as Node3D).rotation=row[2]
			invalidate()
	var desired:=interest if interest.length_squared()>.03 else velocity.normalized() if speed>.65 else Vector2.ZERO
	_face(dt,-desired.rotated(model.rotation.y),busy,carry,alive)
	_body(aim,dt,speed,busy,carry,alive)
