extends RefCounted
## The host rig's nested glTF Scene already turns the positive-Z sculpture
## around: gameplay's Hero_host faces -Z. yaw and every bearing here use
## Godot rotations around +Y; camera orbit is NOT the run direction.
var travel_yaw := 0.0
var hold_until := -10.0
var strike_yaw := 0.0
var strike_contact := -10.0
var heavy := false
var visual := 0.0
var bank := 0.0
var landing_at := -10.0
var airborne := false
var lead := 0
var primed := false

var last_speed:=0.0
var loaded_speed:=0.0
var push:=0.0
var brake:=0.0
var corner:=0.0
var step_chest:=0.0
var hand_counter:=0.0
var tool_counter:=0.0
var weight_side:=0.0
var strike_from:=-10.0
var strike_end:=-10.0

# A separate non-fatal animation layer. Root/velocity, target/collision
# and attack deadlines belong to Live and are never modified here.
var hit_from:=-100.0
var hit_length:=.54
var hit_gain:=0.0
var hit_direction:=Vector2.ZERO
var hit_planted:=false
var hit_feet:Dictionary={}
var hit_style:StringName=&"side"
## Transient contact stream read after Live._pose(); no gameplay event.
var recovery_stamps:Array[Dictionary]=[]
const REPLANT_KEYS: Array[StringName]=[&"FootL",&"FootR"]
# Out start/end, return start/end, lift and reach by stance.
const RECOVERY_FEET: Dictionary={
	&"side":[Vector4(.014,.264,.51,.84),Vector4(.13,.402,.61,.92),Vector4(.21,.149,1.0,1.0)],
	&"rising":[Vector4(.070,.34,.51,.79),Vector4(.16,.47,.63,.94),Vector4(.287,.206,.84,.83)],
	&"overhead":[Vector4(.015,.237,.57,.85),Vector4(.22,.432,.66,.94),Vector4(.188,.115,1.066,.95)]
}

func receive_hit(direction:Vector2,strength:float,time:float,planted:bool,heavy_hit:=false,style:StringName=&"")->void:
	var power:=clampf(strength,0.0,1.0)
	# If simultaneous hazards overlap, keep the strongest readable direction.
	if time-hit_from<.038 and power+.06<hit_gain: return
	hit_from=time
	hit_style=style if RECOVERY_FEET.has(style) else &"overhead" if heavy_hit else &"side"
	hit_length=lerpf(.49,.58,power)
	match hit_style:
		&"rising": hit_length+=.058
		&"overhead": hit_length+=.137
	hit_gain=power
	hit_direction=direction.normalized() if direction.is_finite() and direction.length_squared()>.0025 else Vector2.DOWN.rotated(-visual)
	hit_planted=planted
	hit_feet.clear()

func clear_hit()->void:
	hit_from=-100.0
	hit_gain=0.0
	hit_feet.clear()

## Impact recoil, compression, arm guard, and follow-through. The shoulders
## travel away from the contact, then return past centre before recovering.
const RECEIVE_KEYS := [
	[0.00, 0.00,0.00,0.00,0.00],
	[0.09, 0.84,0.60,0.50,0.74],
	[0.21, 1.00,0.89,0.78,1.00],
	[0.36, 0.69,1.00,0.97,0.65],
	[0.50, 0.27,0.54,0.81,0.30],
	[0.63,-0.16,0.15,0.42,0.03],
	[0.78,-0.08,0.04,0.19,0.00],
	[1.00, 0.00,0.00,0.00,0.00],
]

func _window(t:float,start:float,full:float,hold:float,end:float)->float:
	return smoothstep(start,full,t)*(1.0-smoothstep(hold,end,t))

func received_pose(time:float,heading:float)->Dictionary:
	recovery_stamps.clear()
	var t:=(time-hit_from)/hit_length
	if t>=1.0:
		if not hit_feet.is_empty(): hit_feet.clear()
		return {}
	if t<0.0 or hit_gain<=0.0: return {}
	var i:=0
	while i<RECEIVE_KEYS.size()-2 and t>float(RECEIVE_KEYS[i+1][0]): i+=1
	var a:Array=RECEIVE_KEYS[i]
	var b:Array=RECEIVE_KEYS[i+1]
	var u:=smoothstep(float(a[0]),float(b[0]),t)
	var amplitude:=lerpf(.58,1.0,hit_gain)
	# The Scene under Hero_host already turns the rig through Pi.
	var direction:Vector2=-hit_direction.rotated(heading)
	# Side ward/brush, rising pop/nod, heavy crouch/push-up. The recovery
	# tasks replace the previous single oscillation for all three strikes.
	var ward:=0.0
	var brush:=0.0
	var chin:=0.0
	var reset:=0.0
	var knee:=0.0
	var push_up:=0.0
	match hit_style:
		&"side":
			ward=_window(t,.065,.22,.35,.54)*amplitude
			brush=_window(t,.42,.55,.65,.866)*amplitude
		&"rising":
			chin=_window(t,.023,.18,.28,.46)*amplitude
			reset=_window(t,.41,.545,.61,.83)*amplitude
		&"overhead":
			knee=_window(t,.068,.34,.50,.72)*amplitude
			push_up=_window(t,.53,.694,.76,.93)*amplitude
	return {"t":t,"axis":direction,"amplitude":amplitude,"recoil":lerpf(float(a[1]),float(b[1]),u)*amplitude,
		"compress":lerpf(float(a[2]),float(b[2]),u)*amplitude,"guard":lerpf(float(a[3]),float(b[3]),u)*amplitude,
		"snap":lerpf(float(a[4]),float(b[4]),u)*amplitude,"ward":ward,"brush":brush,"chin":chin,
		"reset":reset,"knee":knee,"push_up":push_up,"planted":hit_planted}

# Facial pieces belong to the imported hero, not to the hitbox. EyeL/R
# include their pupils, so the whole eye squashes as one readable shape.
const FACE_PARTS := [&"EyeL",&"EyeR",&"BrowL",&"BrowR",&"BeardPivot"]
var face_parts: Dictionary={}
var _face_mode:=0

func bind_face(model:Node3D)->void:
	face_parts.clear()
	_face_mode=0
	for key in FACE_PARTS:
		var part:=model.find_child(String(key),true,false) as Node3D
		if part: face_parts[key]=[part,part.position,part.rotation,part.scale]

func combat_face(hurt:Dictionary,drive:Vector4,alive:bool)->void:
	# Return the imported transforms to rest once, not every idle frame.
	var mode:=2 if not alive else 1 if not hurt.is_empty() or not drive.is_zero_approx() else 0
	if mode!=1 and mode==_face_mode: return
	_face_mode=mode
	var phase:=float(hurt.get("t",1.0))
	var amplitude:=float(hurt.get("amplitude",0.0))
	var axis:Vector2=hurt.get("axis",Vector2.ZERO)
	var power:=float(hurt.get("snap",0.0))
	var recovery:=_window(phase,.56,.67,.73,.92)*amplitude
	# Different rhythms keep the charge, pop and heavy brace readable.
	var blink:=_window(phase,.01,.095,.17,.37)*amplitude
	match hit_style:
		&"rising": blink=_window(phase,.018,.12,.17,.31)*amplitude
		&"overhead": blink=_window(phase,0.0,.085,.29,.62)*amplitude
	var recoil_damped:=sin(clampf(phase,0.0,1.0)*TAU*1.35)*_window(phase,.08,.23,.49,.93)*amplitude
	for key in face_parts:
		var row:Array=face_parts[key]
		var part:Node3D=row[0]
		var pos:Vector3=row[1]
		var rot:Vector3=row[2]
		var fit:Vector3=row[3]
		var side:=1.0 if key==&"EyeL" or key==&"BrowL" else -1.0
		# A glancing hit closes the nearer eye slightly sooner/deeper.
		var pinch:=clampf(blink*(1.0-axis.x*side*.17),0.0,1.0) if alive else 0.79
		if key==&"EyeL" or key==&"EyeR":
			fit.y*=maxf(.14,1.0-.86*pinch-.09*drive.w)
			pos.y-=.036*pinch
		elif key==&"BeardPivot":
			rot.x+=float(alive)*(.165*recoil_damped+.12*axis.y*power-drive.z*.30)
			rot.z+=float(alive)*(-axis.x*.24*recoil_damped+drive.x*.28)
			pos.y-=power*.035
		else:
			pos.y+=-.064*pinch-.033*drive.w+recovery*.030
			rot.z+=side*(.29*pinch+.19*drive.w)+axis.x*power*.081
		part.position=pos
		part.rotation=rot
		part.scale=fit

func _landing_point(game:Node3D,foot:Node3D,rest:Vector3,from:Vector3,wish:Vector2)->Vector3:
	var root_xz:=Vector2(from.x,from.z)
	# A boot can replant on the open shoulder, but not visually cross a
	# tree, collider or wall even when the hero was hit at the very edge.
	var move:=wish
	for attempt in 4:
		if not game._blocked(root_xz,root_xz+move*.5,0.0,.085) and not game._blocked(root_xz,root_xz+move,0.0,.085): break
		move*=.48 if attempt<2 else 0.0
	var at:=root_xz+move
	var sole:=rest.y*foot.get_parent_node_3d().global_basis.get_scale().y
	return Vector3(at.x,game.ground(at)+sole,at.y)

## Two staggered catch steps, planted in world space, laid OVER the gait.
## Fade out the overlay on live movement/reorientation instead of locking
## the player into the reaction. A deck uses in-place ankle rolls so neither
## shoe steps onto a nonexistent upper-storey contact.
func brace_feet(game:Node3D,parts:Dictionary,speed:float,flying:bool,grounded:bool,beat:Dictionary)->void:
	var t:=float(beat.t)
	var power:=float(beat.amplitude)
	if flying:
		for i in 2:
			var row:Array=parts.get(["FootL","FootR"][i],[])
			if row.is_empty(): continue
			var foot:Node3D=row[0]
			var arch:=float(beat.snap)*(.15 if i==0 else .24)
			var sideways:=float(beat.axis.x)*float(beat.recoil)
			foot.position+=Vector3(sideways*.10,arch,float(beat.axis.y)*(.24 if i==0 else .12)*float(beat.recoil))
			foot.rotation.x-=arch*1.9
		return
	if not grounded or not hit_planted or speed>2.65: return
	if game.floor_id!="":
		var fore:=0 if float(beat.axis.x)>=0.0 else 1
		var footing:=1.0-smoothstep(.22,2.4,speed)
		for i in 2:
			var row:Array=parts.get(["FootL","FootR"][i],[])
			if row.is_empty(): continue
			var foot:Node3D=row[0]
			var low:=.025 if i==fore else .16
			var high:=.49 if i==fore else .64
			var beat_u:=smoothstep(low,high,t)
			var raised:=sin(beat_u*PI)*power*footing
			foot.position.y+=raised*.075
			foot.rotation.x+=sin(beat_u*TAU)*power*.23*footing
		return
	if hit_feet.is_empty():
		# Don't grab a fresh anchor after the live gait has already moved out.
		if t>.20: return
		var axis:Vector2=beat.axis
		var forefoot:=1 if axis.x<-.09 else 0
		if absf(axis.x)<=.09 and game.tide_stride.has("walk"):
			var gait:Dictionary=game.tide_stride.walk
			forefoot=int(gait.swing) if int(gait.swing)>=0 else int(gait.next)
		var anchors:Array[Array]=[]
		var lateral:=Vector2(-hit_direction.y,hit_direction.x)
		if lateral.dot(Vector2.LEFT.rotated(-visual))<0.0: lateral=-lateral
		for i in 2:
			var row:Array=parts.get(["FootL","FootR"][i],[])
			if row.is_empty(): return
			var foot:Node3D=row[0]
			var start:Vector3=foot.global_position
			var tune:Vector4=RECOVERY_FEET[hit_style][2]
			var direction:=hit_direction*(lerpf(.27,.44,hit_gain)*tune.z if i==forefoot else lerpf(.12,.22,hit_gain)*tune.w)
			direction+=lateral*(.076 if i==0 else -.076)*power
			anchors.append([start,_landing_point(game,foot,row[1],start,direction)])
		hit_feet={"pins":anchors,"tip":forefoot,"root":game.position_xz,"yaw":visual,"stamp_mask":0,"phase":t}
	var root_error:float=(hit_feet.root as Vector2).distance_to(game.position_xz)
	var turn_error:=absf(angle_difference(float(hit_feet.yaw),visual))
	var mix:=1.0-maxf(smoothstep(.22,2.4,speed),maxf(smoothstep(.14,.43,root_error),smoothstep(.37,1.02,turn_error)))
	var previous_t:=float(hit_feet.phase)
	hit_feet.phase=t
	if mix<=0.0: return
	var timing:Array=RECOVERY_FEET[hit_style]
	var tune:Vector4=timing[2]
	for i in 2:
		var row:Array=parts[REPLANT_KEYS[i]]
		var foot:Node3D=row[0]
		var first:bool=i==int(hit_feet.tip)
		var phases:Vector4=timing[0] if first else timing[1]
		var ease:=smoothstep(phases.x,phases.y,t)
		var back:=smoothstep(phases.z,phases.w,t)
		var anchors:Array=hit_feet.pins[i]
		var anchor:Vector3=(anchors[0] as Vector3).lerp(anchors[1],ease)
		var hump:=sin(ease*PI)*power*(tune.x if first else tune.y)
		var home_hop:=sin(back*PI)*power*(.128 if first else .097)
		anchor.y+=hump
		anchor=anchor.lerp(foot.global_position,back)
		anchor.y+=home_hop
		foot.global_position=foot.global_position.lerp(anchor,mix)
		var peel:=sin(ease*TAU)*(.31 if first else .22)+sin(back*TAU)*.15
		foot.rotation.x+=peel*mix*power
		if mix<.94 or speed>.38: continue
		_record_replant(game,foot,row[1],anchors,phases,previous_t,t,i,first,power)

func _record_replant(game:Node3D,foot:Node3D,rest:Vector3,anchors:Array,phases:Vector4,previous_t:float,t:float,i:int,first:bool,power:float)->void:
	var phase:StringName=&""
	var flag:=0
	if previous_t<phases.w and t>=phases.w:
		phase=&"return"
		flag=1<<(i+2)
	elif previous_t<phases.y and t>=phases.y and t<phases.z:
		phase=&"brace"
		flag=1<<i
	if flag==0 or (int(hit_feet.stamp_mask)&flag)!=0: return
	var delta:Vector3=anchors[1]-anchors[0]
	if Vector2(delta.x,delta.z).length_squared()<.059*.059: return
	var q:=foot.global_position
	var level:float=game.ground(Vector2(q.x,q.z))
	var sole:=rest.y*foot.get_parent_node_3d().global_basis.get_scale().y
	if absf(q.y-(level+sole))>.021: return
	hit_feet.stamp_mask=int(hit_feet.stamp_mask)|flag
	var force:=power*(1.0 if first and hit_style==&"overhead" else .70 if first else .55)
	if phase==&"return": force*=.51
	recovery_stamps.append({"at":Vector3(q.x,level+.02,q.z),"foot":REPLANT_KEYS[i],"phase":phase,"style":hit_style,"strength":force})

# 3 clicks at the existing average cadence: .38 + .34 + .42 = 3*.38.
# Style is frozen with attack bearing; damage, cone and distance are not
# defined here. Axe resource work and Mjolnir keep their old timings.
const AXE_CHAIN: Array[StringName]=[&"side",&"rising",&"overhead"]
const AXE_CONTACT := [.085,.110,.154]
const AXE_PERIOD := [.380,.340,.420]
const CHAIN_GRACE := .46
var strike_style: StringName=&"side"
var chain_next:=0
var chain_until:=-10.0

func axe_timing(time: float,harvesting: bool) -> Vector2:
	if harvesting:
		chain_next=0
		chain_until=-10.0
		strike_style=&"harvest"
		return Vector2(.126,.445)
	var step:=chain_next if time<=chain_until else 0
	strike_style=AXE_CHAIN[step]
	chain_next=posmod(step+1,AXE_CHAIN.size())
	chain_until=time+float(AXE_PERIOD[step])+CHAIN_GRACE
	return Vector2(AXE_CONTACT[step],AXE_PERIOD[step])

func cancel_strike() -> void:
	strike_from=-10.0
	strike_contact=-10.0
	strike_end=-10.0
	chain_next=0
	chain_until=-10.0

func movement(displacement: Vector2,dt: float,time: float) -> void:
	if displacement.length() > .43*dt:
		travel_yaw=atan2(-displacement.x,-displacement.y)
		hold_until=time+.19

func swing(bearing: float,time: float,contact: float,recover: float,hammer: bool) -> void:
	strike_yaw=bearing
	strike_from=time
	strike_contact=contact
	strike_end=recover
	heavy=hammer
	if hammer:
		strike_style=&"hammer"
		chain_next=0
		chain_until=-10.0

func facing(aim: float,overhead: bool,locked: bool,stone: bool,stone_yaw: float,time: float,dt: float) -> float:
	if not primed:
		visual=aim
		if hold_until < 0: travel_yaw=aim
		primed=true
	var running:=time<hold_until and not locked
	var destination:=travel_yaw if (overhead and not locked) or running else aim
	var weight:=1.0-smoothstep(.075 if heavy else .026,.224 if heavy else .122,time-strike_contact) if strike_contact>=0 else 0.0
	if overhead and not running and weight>.8:
		travel_yaw=strike_yaw
	if weight>0: destination=lerp_angle(destination,strike_yaw,weight)
	if stone: destination=stone_yaw
	var old:=visual
	var response:=47.0 if weight>.8 else 36.0 if locked or stone else 34.0 if running and cos(old-destination)<-.5 else 20.0 if running else 24.0
	visual=wrapf(lerp_angle(old,destination,1.0-exp(-response*dt)),-PI,PI)
	if dt>0:
		var steer:=clampf(angle_difference(old,visual)/dt*.035,-.19,.19) if running else 0.0
		bank=lerpf(bank,steer,1.0-exp(-10.0*dt))
	return visual

## Body and limbs take their timing from the planted foot. Acceleration is a
## visual load only; no movement lock or delayed key input is introduced.
func weight_pose(step: Dictionary,stride: float,speed: float,flight: float,on_ground: bool,
		touched_down: bool,time: float,dt: float,tool_mass: float) -> Dictionary:
	var alpha:=1.0-exp(-dt*20.0)
	var gain:=maxf(0.0,speed-loaded_speed)
	var drop:=maxf(0.0,loaded_speed-speed)
	var start:=smoothstep(.38,2.4,gain)*smoothstep(.5,3.8,speed)
	var stop:=smoothstep(.38,2.1,drop)*smoothstep(.65,3.8,last_speed)
	if on_ground:
		push=maxf(start,push*exp(-dt*12.5))
		brake=maxf(stop,brake*exp(-dt*14.0))
		corner=lerpf(corner,-bank/.19*smoothstep(.72,4.0,speed),1.0-exp(-dt*18.0))
	else:
		push*=exp(-dt*20.0)
		brake*=exp(-dt*20.0)
		corner*=exp(-dt*14.0)
	loaded_speed=lerpf(loaded_speed,speed,1.0-exp(-dt*12.2))
	last_speed=speed
	var drive:=smoothstep(.22,2.65,speed) if on_ground else 0.0
	var sprint:=smoothstep(5.5,8.3,speed)
	var counter:=sin(TAU*stride)
	var foot_weight:=.0
	var compression:=.0
	if not step.is_empty():
		var which:int=step.swing if int(step.swing)>=0 else step.next
		var side:=1.0 if which==0 else -1.0
		var u:=float(step.u) if int(step.swing)>=0 else 0.0
		# Foot moving forward sends the same-side hand back. At touchdown
		# change supports without resetting the opposing hand's position.
		counter=side*(1.0-2.0*smoothstep(.0,.91,u))
		foot_weight=-side*(1.0-smoothstep(.73,1.0,u))
		compression=1.0-smoothstep(.0,.43,u)
	else:
		foot_weight=-counter
		compression=absf(counter)
	hand_counter=lerpf(hand_counter,counter*drive,alpha)
	# More carried mass trails the free hand, then settles once on release.
	tool_counter=lerpf(tool_counter,counter*drive,1.0-exp(-dt*(18.0-8.0*tool_mass)))
	weight_side=lerpf(weight_side,foot_weight*drive,1.0-exp(-dt*22.0))
	var land_age:=time-landing_at
	var land:=0.0
	if on_ground and land_age>=0 and land_age<.19:
		land=(.48+.52*smoothstep(0,.034,land_age))*(1.0-smoothstep(.036,.19,land_age))
	var hit:=0.07 if touched_down and drive>.25 else 0.0
	step_chest=maxf(step_chest*exp(-dt*23.0),hit)
	var ground_weight:=1.0-flight if on_ground else 0.0
	return {
		"free_swing":hand_counter*ground_weight,
		"tool_swing":tool_counter*ground_weight,
		"drive":drive,"sprint":sprint,"settle":land,
		"chest_y":-ground_weight*(compression*drive*.068+push*.077+brake*.083+step_chest)-land*.128,
		"chest_pitch":ground_weight*(drive*lerpf(.098,.25,sprint)+push*.234-brake*.255)+land*.26,
		"chest_roll":ground_weight*(corner*.23-weight_side*.103),
		"chest_yaw":ground_weight*(hand_counter*.122-corner*.065),
		"chest_shift":ground_weight*(weight_side*.106-corner*.085),
		"chest_reach":ground_weight*(push*.074-brake*.085),
		"recoil":ground_weight*(brake*.36-land*.21),
		"head_pitch":ground_weight*(-drive*.032-push*.099+brake*.112)-land*.132
	}

## Windup phase [0,1], shared impact at exactly 1, recovery (1,2].
## Columns: phase, chest yaw, chest pitch, wrist pitch/yaw/roll, weapon-hand
## lift/reach, chest sink, offhand reach; optional hand X, offhand lift and
## chest roll. These are stylized puppet poses, not changes to the hit cone.
const TOOL_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.30,-.13,-.11,-.63,.18,-.21,.06,-.12,-.015,.03],
	[.61,-.35,-.19,-1.45,.42,-.45,.24,-.26,-.070,.14],
	[1.,.24,.25,.58,-.38,.21,.08,.28,-.091,-.17],
	[1.21,.34,.29,1.05,-.50,.27,-.11,.22,-.105,-.18],
	[1.56,.14,.08,.42,-.22,.14,-.07,.05,-.060,-.065],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.]
]
const SIDE_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.27,-.16,-.05,-.13,.37,-.34,.08,-.075,-.021,.04,-.146,.035,-.08],
	[.59,-.41,-.09,-.42,.82,-.63,.19,-.24,-.061,.12,-.25,.04,-.13],
	[1.,.32,.19,.35,-.62,.24,.14,.43,-.061,-.18,.285,.074,.09],
	[1.20,.49,.21,.43,-1.02,.37,.11,.29,-.082,-.21,.52,.06,.142],
	[1.55,.18,.07,.29,-.46,.17,.03,.13,-.034,-.06,.22,.025,.05],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
]
const RISING_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.29,.17,.15,.55,-.24,.14,-.098,.018,-.073,-.06,.13,.06,.09],
	[.62,.30,.23,.90,-.43,.44,-.21,-.105,-.134,-.16,.19,.07,.17],
	[1.,-.24,-.085,-.52,.40,-.26,.36,.33,-.029,.11,-.16,.12,-.10],
	[1.21,-.44,-.17,-1.02,.64,-.39,.54,.27,.005,.135,-.19,.11,-.15],
	[1.60,-.18,-.064,-.45,.33,-.14,.20,.14,-.019,.05,-.08,.04,-.043],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
]
const OVERHEAD_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.28,-.12,-.14,-.89,.12,-.21,.23,-.063,-.029,.06,-.022,.18,-.02],
	[.62,-.09,-.20,-1.82,.13,-.31,.50,-.19,-.054,.155,.091,.33,-.054],
	[.81,-.055,-.193,-1.69,.13,-.26,.49,-.144,-.061,.17,.12,.32,-.06],
	[1.,.09,.34,.77,-.085,.10,-.04,.46,-.162,-.06,.15,.09,.04],
	[1.17,.145,.44,1.34,-.16,.15,-.14,.37,-.211,-.17,.18,-.055,.052],
	[1.54,.08,.16,.68,-.08,.07,-.038,.12,-.089,-.052,.07,.015,.022],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
]

# A second acting track independent of weapon interpolation: slack in the
# free palm, head settling later than the shoulders, opposing boot load.
# Phase, lateral body load, offhand reach, neck pitch, focus,
# lead lift/pitch/toe-out, trail lift/pitch/toe-out.
const STRIKE_SUPPORT := {
	&"side":[[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
		[.55,-.155,-.23,-.07,.35,.085,-.25,-.16,.0,.08,.17],
		[1.,.154,.30,.055,.82,.014,.19,.28,.105,-.30,-.24],
		[1.23,.222,.33,.15,.57,.0,.10,.26,.179,-.36,-.35],
		[1.55,.085,.125,-.04,.22,.0,-.045,.12,.068,.12,-.14],
		[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.]],
	&"rising":[[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
		[.59,.131,-.19,.25,.49,.033,.18,.13,.0,-.09,.19],
		[1.,-.14,.26,-.27,.85,.179,-.34,-.16,.0,.21,.23],
		[1.24,-.184,.33,-.40,.56,.207,-.21,-.19,.035,.15,.14],
		[1.60,-.04,.125,.11,.21,.052,.23,-.085,.0,-.07,.08],
		[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.]],
	&"overhead":[[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
		[.62,.028,.36,-.22,.39,.066,-.24,.15,.05,-.28,-.11],
		[.80,.018,.39,-.27,.54,.145,-.31,.16,.10,-.32,-.15],
		[1.,-.024,-.24,.15,.94,.0,.065,.22,.018,.08,-.18],
		[1.20,-.06,-.31,.31,.70,.0,.11,.245,.0,.12,-.20],
		[1.55,-.027,-.13,-.09,.25,.0,-.05,.095,.0,-.08,-.09],
		[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.]],
}

func support_pose(action:Dictionary,in_flight:bool,speed:float)->Dictionary:
	if action.is_empty() or not STRIKE_SUPPORT.has(strike_style): return {}
	var phase:=float(action.phase)
	var keys:Array=STRIKE_SUPPORT[strike_style]
	var i:=0
	while i<keys.size()-2 and phase>float(keys[i+1][0]): i+=1
	var a:Array=keys[i]
	var b:Array=keys[i+1]
	var t:=smoothstep(float(a[0]),float(b[0]),phase)
	var foot_mix:=0.0 if in_flight else 1.0-smoothstep(.35,2.4,speed)
	return {"drive":Vector4(lerpf(a[1],b[1],t),lerpf(a[2],b[2],t),lerpf(a[3],b[3],t),lerpf(a[4],b[4],t)),
		"lead":Vector3(lerpf(a[5],b[5],t),lerpf(a[6],b[6],t),lerpf(a[7],b[7],t))*foot_mix,
		"trail":Vector3(lerpf(a[8],b[8],t),lerpf(a[9],b[9],t),lerpf(a[10],b[10],t))*foot_mix}

func strike_pose(time: float) -> Dictionary:
	if strike_from<0 or time<strike_from or time>=strike_end: return {}
	var u:=clampf((time-strike_from)/maxf(.015,strike_contact-strike_from),0,1)
	if time>=strike_contact:
		u=1.0+clampf((time-strike_contact)/maxf(.02,strike_end-strike_contact),0,1)
	var keys:Array=TOOL_KEYS
	match strike_style:
		&"side": keys=SIDE_KEYS
		&"rising": keys=RISING_KEYS
		&"overhead": keys=OVERHEAD_KEYS
	var i:=0
	while i<keys.size()-2 and u>float(keys[i+1][0]): i+=1
	var a: Array=keys[i]
	var b: Array=keys[i+1]
	var t:=smoothstep(float(a[0]),float(b[0]),u)
	# Carry speed through the key that matches the real hit. The slow-out
	# still applies in the backswing and finish; no event before the hit key.
	if keys!=TOOL_KEYS and float(a[0])<=1.0 and float(b[0])>=1.0:
		t=lerpf(t,clampf(inverse_lerp(float(a[0]),float(b[0]),u),0,1),.68)
	var pose:Array[float]=[]
	for j in range(1,a.size()): pose.append(lerpf(float(a[j]),float(b[j]),t))
	var mix:=smoothstep(0,.35,u)*(1.0-smoothstep(1.34,2.,u))
	return {"pose":pose,"mix":mix,"phase":u}

## Web hero-jump keys: time follows vertical speed, not an unrelated looping clip.
## Lead/trailing boots (lift, reach, pitch), chest, free/tool hands (lift, reach,
## roll), and head counter-tilt. Model-local +Z is the front below PoseRoot.
const FLIGHT_KEYS := [
	[0.,.025,.066,-.26,.012,-.19,-.43,.14,.05,-.10,.07,.006,-.08,-.035,-.08],
	[.20,.340,.295,-.35,.170,-.29,-.71,-.13,.33,.15,-.31,.155,-.15,.17,.10],
	[.49,.405,.235,-.05,.315,-.04,-.35,-.25,.48,.22,-.42,.25,.08,.23,.22],
	[.70,.230,.155,.33,.155,.12,.02,.02,.26,.41,-.35,.15,.19,.15,-.04],
	[.88,.067,.260,.26,.046,.045,.30,.28,.09,.39,-.24,.061,.20,.09,-.145],
	[1.,.010,.130,.08,.020,-.10,.10,.24,.047,.23,-.09,.033,.13,.06,-.105],
]

func jump_pose(flying: bool,vy: float,gap: float,speed: float,gait_phase: float,time: float) -> Dictionary:
	if flying and not airborne: lead=0 if gait_phase<.5 else 1
	elif airborne and not flying: landing_at=time
	airborne=flying
	var strength:=1.0 if flying else 1.0-smoothstep(0,.12,time-landing_at)
	if strength<=0: return {}
	var phase:= .5*(1.0-clampf(vy/8.6,0,1)) if vy>0 else .5+.5*clampf(-vy/10.1,0,1)
	if not flying: phase=1.0
	var i:=0
	while i<FLIGHT_KEYS.size()-2 and phase>float(FLIGHT_KEYS[i+1][0]): i+=1
	var a: Array=FLIGHT_KEYS[i]
	var b: Array=FLIGHT_KEYS[i+1]
	var t:=smoothstep(float(a[0]),float(b[0]),phase)
	var v:Array[float]=[]
	for j in a.size(): v.append(lerpf(float(a[j]),float(b[j]),t)*strength)
	var approach := 1.0-smoothstep(0,maxf(.35,-vy*.105),gap) if flying and vy<-.6 else 0.0
	return {"v":v,"lead":lead,"approach":approach,"reach":.66+.34*smoothstep(0,6.4,speed),"phase":phase,"strength":strength}
