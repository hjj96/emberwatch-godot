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

## Normalized relative to the existing hit event, so harvest, axe and hammer
## animate to their actual contact. Keyframes: chest twist/lean, wrist
## pitch/yaw/roll, mitt offset, front compression, opposite-hand reach.
const AXE_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.30,-.13,-.11,-.63,.18,-.21,.06,-.12,-.015,.03],
	[.61,-.35,-.19,-1.45,.42,-.45,.24,-.26,-.070,.14],
	[1.,.24,.25,.58,-.38,.21,.08,.28,-.091,-.17],
	[1.21,.34,.29,1.05,-.50,.27,-.11,.22,-.105,-.18],
	[1.56,.14,.08,.42,-.22,.14,-.07,.05,-.060,-.065],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.]
]

func strike_pose(time: float) -> Dictionary:
	if strike_from<0 or time<strike_from or time>=strike_end: return {}
	var u:=clampf((time-strike_from)/maxf(.015,strike_contact-strike_from),0,1)
	if time>=strike_contact:
		u=1.0+clampf((time-strike_contact)/maxf(.02,strike_end-strike_contact),0,1)
	var i:=0
	while i<AXE_KEYS.size()-2 and u>float(AXE_KEYS[i+1][0]): i+=1
	var a: Array=AXE_KEYS[i]
	var b: Array=AXE_KEYS[i+1]
	var t:=smoothstep(float(a[0]),float(b[0]),u)
	var pose:Array[float]=[]
	for j in range(1,a.size()): pose.append(lerpf(float(a[j]),float(b[j]),t))
	var mix:=smoothstep(0,.35,u)*(1.0-smoothstep(1.34,2.,u))
	return {"pose":pose,"mix":mix}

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
