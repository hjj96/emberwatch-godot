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

func movement(displacement: Vector2,dt: float,time: float) -> void:
	if displacement.length() > .43*dt:
		travel_yaw=atan2(-displacement.x,-displacement.y)
		hold_until=time+.19

func swing(bearing: float,contact: float,hammer: bool) -> void:
	strike_yaw=bearing
	strike_contact=contact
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
