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
var launch_at := -10.0
var launch_pose := {}
var fall_speed := 0.0
var landing_force := 0.0
var turn_look := 0.0
var turn_drag := 0.0
var brake_lag := 0.0

var last_speed:=0.0
var loaded_speed:=0.0
var push:=0.0
var brake:=0.0
var corner:=0.0
var foot_load:=0.0
var sprint_blend:=0.0
var rest_age:=0.0
var rest_weight:=0.0
var glance:=0.0
var grip:=0.0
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

# Scale the full melee timeline (wind-up, contact and recovery) together.
# The authored keys below describe the original animation at 1x.
const FORMS = preload("res://scenes/hero/forms.gd")
const TECH = preload("res://scenes/hero/techniques.gd")
var weapon:=TECH.AXE
var chain_step:=-1
var contact_hold:=0.
const MELEE_RATE := .70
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
	var timing := Vector2(AXE_CONTACT[step],AXE_PERIOD[step])/MELEE_RATE
	chain_until=time+timing.y+CHAIN_GRACE
	return timing

func cancel_strike() -> void:
	strike_from=-10.0
	contact_hold=0.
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
	contact_hold=0.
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
	var weight:=1.0-smoothstep(.075 if heavy else .026,.224 if heavy else .122,(time-strike_contact)*MELEE_RATE) if strike_contact>=0 else 0.0
	if overhead and not running and weight>.8:
		travel_yaw=strike_yaw
	if weight>0: destination=lerp_angle(destination,strike_yaw,weight)
	if stone: destination=stone_yaw
	var old:=visual
	var response:=47.0 if weight>.8 else 36.0 if locked or stone else 34.0 if running and cos(old-destination)<-.5 else 20.0 if running else 24.0
	var delta:=angle_difference(old,destination)*(1.0-exp(-response*dt))
	# A reversal should cross the camera in several poses even at 30 FPS.
	# Attack and throw locks retain their exact aiming response.
	if running and not stone and weight==0.0:
		delta=clampf(delta,-22.0*dt,22.0*dt)
	visual=wrapf(old+delta,-PI,PI)
	if dt>0:
		var steer:=clampf(angle_difference(old,visual)/dt*.035,-.19,.19) if running else 0.0
		bank=lerpf(bank,steer,1.0-exp(-10.0*dt))
		# Eyes and shoulders lead into a cut. Integrate the arc actually
		# turned for weapon lag, independent of how fast the camera orbits.
		var arc:=angle_difference(old,visual) if running and not stone and weight<.1 else 0.0
		turn_look=clampf(turn_look*exp(-dt*17.0)+arc*.58,-.54,.54)
		turn_drag=clampf(turn_drag*exp(-dt*9.0)+arc*.39,-.56,.56)
	return visual

## Body and limbs take their timing from the planted foot. Acceleration is a
## visual load only; no movement lock or delayed key input is introduced.
func weight_pose(step: Dictionary,stride: float,speed: float,flight: float,on_ground: bool,
		sprint: float,time: float,dt: float,tool_mass: float) -> Dictionary:
	# Follow the speed change over a few frames so the weapon trails a
	# sudden stop instead of snapping through its entire arc in one tick.
	sprint_blend=lerpf(sprint_blend,sprint,1.0-exp(-dt*23.0)) if on_ground else 0.0
	sprint=sprint_blend
	var alpha:=1.0-exp(-dt*lerpf(26.0,36.0,sprint))
	var gain:=maxf(0.0,speed-loaded_speed)
	var drop:=maxf(0.0,loaded_speed-speed)
	var start:=smoothstep(.38,2.4,gain)*smoothstep(.5,3.8,speed)
	var stop:=smoothstep(.38,2.1,drop)*smoothstep(.65,3.8,last_speed)
	if on_ground:
		push=maxf(start,push*exp(-dt*12.5))
		brake=lerpf(brake,stop,1.0-exp(-dt*(34.0 if stop>brake else 12.0)))
		corner=lerpf(corner,-bank/.19*smoothstep(.72,4.0,speed),1.0-exp(-dt*18.0))
	else:
		push*=exp(-dt*20.0)
		brake*=exp(-dt*20.0)
		corner*=exp(-dt*14.0)
	loaded_speed=lerpf(loaded_speed,speed,1.0-exp(-dt*12.2))
	last_speed=speed
	var drive:=smoothstep(.22,2.65,speed) if on_ground else 0.0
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
		# Begin loading before the sole lands, then release through mid-step.
		# A hard one-frame dip here aliases at the sprint cadence.
		compression=1.0-smoothstep(.11,.59,u)+smoothstep(.72,1.0,u)
	else:
		foot_weight=-counter
		compression=absf(counter)
	hand_counter=lerpf(hand_counter,counter*drive,alpha)
	# More carried mass trails the free hand, then settles once on release.
	tool_counter=lerpf(tool_counter,counter*drive,1.0-exp(-dt*(23.0+5.0*sprint-9.0*tool_mass)))
	weight_side=lerpf(weight_side,foot_weight*drive,1.0-exp(-dt*22.0))
	brake_lag=lerpf(brake_lag,brake,1.0-exp(-dt*13.0))
	# Drop onto the leading boot, compress, then spring past neutral.
	# Let the gait take over as soon as the front foot has the load.
	var age:=time-landing_at
	var force:=landing_force if on_ground and age>=0.0 else 0.0
	var land:=(.18+.82*smoothstep(.0,.061,age))*(1.0-smoothstep(.071,.181,age))*force
	var rise:=_window(age,.101,.208,.222,.34)*force
	var flank:=land if lead==0 else -land
	foot_load=lerpf(foot_load,compression*drive,1.0-exp(-dt*44.0))
	var ground_weight:=1.0-flight if on_ground else 0.0
	return {
		"free_swing":hand_counter*ground_weight,
		"tool_swing":tool_counter*ground_weight,
		"drive":drive,"sprint":sprint,"settle":land,"rise":rise,
		"chest_y":-ground_weight*(foot_load*lerpf(.098,.142,sprint)+push*.077+brake*.108+sprint*.052)-land*.216+rise*.063,
		"chest_pitch":ground_weight*(drive*lerpf(.089,.40,sprint)+push*.234-brake*.405+brake_lag*.19+foot_load*.041)+land*.257-rise*.126,
		"chest_roll":ground_weight*(corner*.31-weight_side*.138)-flank*.168,
		"chest_yaw":ground_weight*(-hand_counter*lerpf(.158,.24,sprint)-corner*.095)+turn_look*.33-flank*.142,
		"chest_shift":ground_weight*(weight_side*.125-corner*.105)+flank*.126,
		"chest_reach":ground_weight*(push*.074-brake*.138+sprint*.09)+land*.087,
		"recoil":ground_weight*brake_lag*.49-land*.21,
		"head_pitch":ground_weight*(-drive*lerpf(.045,.274,sprint)-push*.13+brake*.155)-land*.134+rise*.081
	}

## Give the Viking something to do after a quiet pause. Drop the gesture
## immediately into a short blend-out when movement or an action takes over.
func rest_pose(quiet:bool,dt:float)->float:
	rest_age=rest_age+dt if quiet else 0.0
	var t:=fmod(rest_age,12.5)
	var look:=_window(t,1.45,1.81,2.38,2.98)-_window(t,8.82,9.12,9.61,10.05)
	var check:=_window(t,4.73,5.25,5.85,6.45)
	var fade:=1.0-exp(-dt*23.0)
	glance=lerpf(glance,look,fade)
	grip=lerpf(grip,check,fade)
	rest_weight=lerpf(rest_weight,smoothstep(.18,.67,rest_age),fade)
	return rest_weight

## The hands are siblings of the torso. Trace arcs around the shoulders
## instead of sliding both wrists on parallel rails.
func carry(hand:Node3D,weapon:bool,heavy_tool:bool,w:Dictionary,weight:float,idle:float,breath:float)->void:
	var sprint:float=w.sprint
	var swing:=float(-w.tool_swing if weapon else w.free_swing)
	var drive:=float(w.drive)
	var side:=-1.0 if weapon else 1.0
	var reach:=maxf(0.0,swing)
	var height:=swing*swing*(.10 if weapon else .20)+reach*(.035 if weapon else .14)
	var arc:=swing*(.13 if heavy_tool else .27) if weapon else swing*lerpf(.285,.475,sprint)
	# Carry the axe trailing behind the hips during a sprint. On braking
	# it continues forward as the chest rocks back.
	if weapon:
		arc+=-.204*sprint+.313*brake_lag+.064*idle+.32*grip
		height+=.055*drive-.054*idle+.295*grip
		hand.rotation+=Vector3(.34*swing-.60*sprint+.15*idle-.52*grip,.23*grip,-.24*sprint+.19*idle+.13*grip)*weight
		# Let the grip follow behind as the shoulders turn.
		var drag:=turn_drag*(1.0 if heavy_tool else .85)
		arc-=sin(drag)*.72
		hand.rotation.y-=drag*1.35*weight
		hand.rotation.z+=drag*.48*weight
	else:
		arc+=.09*sprint-.086*idle-.10*grip+turn_drag*.32-brake*.20
		height+=.052*drive+.106*sprint+.056*idle
		hand.rotation+=Vector3(.77*swing-.25*sprint,.27*swing,.14*swing-.17*idle)*weight
	var lateral:=float(w.chest_shift)*.59+side*(.06*drive-.073*reach)+side*.039*grip
	lateral+=side*(absf(turn_drag)*.055+float(w.settle)*.077)
	height+=float(w.rise)*(.08 if weapon else .14)-float(w.settle)*(.052 if weapon else .118)
	hand.position+=Vector3(lateral,height+breath*.033+float(w.chest_y)*.44,arc)*weight
	hand.rotation.z+=side*(.07*drive+float(w.settle)*.15)*weight
	hand.rotation.x+=float(w.recoil)*(.38 if weapon else -.62)*weight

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
# HandR lives under PoseRoot, outside the chest twist. Sweep its local
# +Z across the aim line so the Stoneborn edge reaches the target at u=1.
const SIDE_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.25,-.16,-.05,-.13,-.54,.35,.08,-.075,-.021,.04,-.146,.035,-.08],
	[.51,-.41,-.09,-.12,-1.34,.62,.22,-.28,-.061,.12,-.23,.04,-.13],
	[1.,.32,.19,.12,.75,.85,.26,1.10,-.061,-.18,.66,.074,.09],
	[1.20,.49,.21,.23,2.24,.70,.18,.89,-.082,-.21,1.25,.06,.142],
	[1.55,.18,.07,.29,1.04,.24,.05,.48,-.034,-.06,.54,.025,.05],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
]
const RISING_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.30,.17,.15,.55,.81,.14,-.098,.55,-.073,-.06,.49,.06,.09],
	[.58,.30,.23,.90,1.52,.29,-.25,.74,-.134,-.16,1.02,.07,.17],
	[1.,-.24,-.085,-.055,.46,-.36,.085,1.14,-.029,.11,.60,.12,-.10],
	[1.21,-.44,-.17,-1.06,-.18,-.34,.62,.49,.005,.135,.04,.11,-.15],
	[1.60,-.18,-.064,-.45,-.03,-.14,.20,.14,-.019,.05,-.08,.04,-.043],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
]
const OVERHEAD_KEYS := [
	[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
	[.28,-.12,-.14,-.89,.12,-.21,.23,-.063,-.029,.06,-.022,.18,-.02],
	[.62,-.09,-.20,-1.82,.13,-.31,.62,-.19,-.054,.155,.091,.33,-.054],
	[.74,-.055,-.193,-1.69,.13,-.26,.61,-.144,-.061,.17,.12,.32,-.06],
	[1.,.09,.34,.39,.66,.05,.02,1.10,-.162,-.06,.54,.09,.04],
	[1.17,.145,.44,1.05,.72,.15,-.28,.94,-.211,-.17,.51,-.055,.052],
	[1.54,.08,.16,.68,.32,.07,-.038,.30,-.089,-.052,.19,-.035,.022],
	[2.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.],
]

func strike_pose(time: float) -> Dictionary:
	if strike_from<0 or time<strike_from or time>=strike_end: return {}
	var u:=clampf((time-strike_from)/maxf(.015,strike_contact-strike_from),0,1)
	if time>=strike_contact:
		# Hold the contact silhouette on real hits only. Never freeze the
		# wave, the player's feet, the input queue or the next attack time.
		u=1.0+clampf((time-strike_contact-contact_hold)/maxf(.02,strike_end-strike_contact-contact_hold),0,1)
	var special:=weapon!=TECH.AXE and not heavy and chain_step>=0
	if special and weapon==TECH.SWORD and chain_step==2: return FORMS.spin(u)
	var keys:Array=TOOL_KEYS
	if special:
		keys=FORMS.keys(weapon,chain_step)
	else:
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
	# Hips shift into the cut. The spare fist pulls behind the ribs for a
	# side sweep, extends for balance under a rising cut and braces the slam.
	var load_up:=_window(u,0.,.56,.64,1.)
	var through:=_window(u,.69,1.06,1.17,1.81)
	var hip:=Vector3.ZERO
	var guard:=Vector3.ZERO
	match strike_style:
		&"side":
			hip.x=-.117*load_up+.148*through
			guard=Vector3(.122,.14,-.138)*through
		&"rising":
			hip.x=.106*load_up-.117*through
			guard=Vector3(.132,.082,.135)*load_up
		&"overhead",&"hammer":
			guard=Vector3(-.263,.113,.176)*load_up+Vector3(.113,-.13,-.073)*through
	hip.z=.143*through-.069*load_up
	if special and weapon==TECH.SPEAR:
		hip.z+=through*(.29 if chain_step==2 else .153)-.08*load_up
		hip.x*=.42
	return {"pose":pose,"mix":mix,"hip":hip,"guard":guard,"u":u}

## Ascent is driven by actual vertical velocity. On a long fall hold the
## open pose until the ground approaches. Model-local +Z faces forward.
## Phase, leading and trailing boots (height, reach, pitch), chest pitch,
## free and tool hands (height, reach, roll), head counter-pitch.
const FLIGHT_KEYS := [
	[0.,.025,.066,-.26,.012,-.19,-.43,.25,.05,-.10,.07,.006,-.08,-.035,-.08],
	[.13,.263,.36,-.31,.055,-.43,.63,.079,.26,.23,-.33,.102,-.26,.13,-.218],
	[.33,.32,.49,-.36,.222,-.538,.91,-.127,.518,.24,-.58,.26,-.23,.29,.056],
	[.49,.36,.465,-.24,.241,-.49,.75,.117,.582,.139,-.62,.31,-.14,.36,-.071],
	[.67,.217,.364,-.32,.184,-.28,.42,-.076,.318,.29,-.48,.218,.14,.27,.249],
	[.83,.078,.304,-.26,.146,-.13,.36,-.094,.208,.44,-.37,.124,.27,.19,.276],
	[1.,.0,.172,.0,.12,-.151,.215,.094,.084,.307,-.18,.06,.192,.078,-.01],
]

func jump_pose(flying: bool,vy: float,gap: float,speed: float,gait_phase: float,time: float,parts: Dictionary={}) -> Dictionary:
	if flying and not airborne:
		lead=0 if gait_phase<.5 else 1
		fall_speed=0.0
		launch_at=time
		# The current stride can be at either extreme when Space is pressed.
		# Start the jump from those exact local transforms.
		for key in parts:
			launch_pose[key]=parts[key][0].transform
	elif airborne and not flying:
		landing_at=time
		landing_force=smoothstep(.8,8.85,fall_speed)
	airborne=flying
	var strength:=1.0 if flying else (1.0-smoothstep(0,.14,time-landing_at))*landing_force
	if strength<=0: return {}
	fall_speed=maxf(fall_speed,-vy)
	var phase:=.5*(1.0-clampf(vy/8.6,0,1))
	if vy<0:
		# Current speed divided by predicted impact speed (Live gravity 29).
		phase=.5+.5*absf(vy)/sqrt(vy*vy+2.0*29.0*maxf(gap,0.0))
	if not flying: phase=1.0
	var i:=0
	while i<FLIGHT_KEYS.size()-2 and phase>float(FLIGHT_KEYS[i+1][0]): i+=1
	var a: Array=FLIGHT_KEYS[i]
	var b: Array=FLIGHT_KEYS[i+1]
	var t:=smoothstep(float(a[0]),float(b[0]),phase)
	var v:Array[float]=[]
	for j in a.size(): v.append(lerpf(float(a[j]),float(b[j]),t)*strength)
	var tuck:=_window(phase,.04,.32,.50,.84)*strength
	var open:=_window(phase,.44,.69,.79,1.)*strength
	var side:=1.0 if lead==0 else -1.0
	return {"v":v,"lead":lead,"reach":.66+.34*smoothstep(0,6.4,speed),"phase":phase,"strength":strength,
		"twist":side*(.29*tuck-.19*open),"tilt":side*(.135*tuck+.066*open),
		"stretch":_window(phase,0.,.13,.17,.37)*.104-tuck*.047,
		"spread":.056*strength+.097*open,"look":.91*open-.47*tuck,
		"axe":-.875*tuck+.145*open,"tuck":tuck}

func blend_launch(parts:Dictionary,time:float,hands_busy:bool)->void:
	if launch_pose.is_empty(): return
	var t:=smoothstep(0,.102,time-launch_at)
	if t>=1.0 or not airborne:
		launch_pose.clear()
		return
	for key in launch_pose:
		if hands_busy and key not in REPLANT_KEYS: continue
		var part:Node3D=parts[key][0]
		part.transform=(launch_pose[key] as Transform3D).interpolate_with(part.transform,t)

## Start the shared walk on one support. The airborne rear boot completes
## a short settling step or pushes off into a new stride if the run continues.
func land_feet(game:Node3D,parts:Dictionary,walk:Dictionary)->void:
	var back:=1-lead
	var row:Array=parts[REPLANT_KEYS[lead]]
	var front:Node3D=row[0]
	var dir:=Vector2.UP.rotated(-visual)
	var scale_y:=front.get_parent_node_3d().global_basis.get_scale().y
	var reach:=dir*scale_y*landing_force
	front.global_position=_landing_point(game,front,row[1],front.global_position,reach*.16)
	walk.stamp[lead]=front.global_position
	row=parts[REPLANT_KEYS[back]]
	var rear:Node3D=row[0]
	var target:=rear.global_position
	walk.next=back
	walk.swing=back
	walk.u=.5
	walk.starting=false
	walk.settling=true
	walk.from_yaw=visual
	walk.from=_landing_point(game,rear,row[1],target,-reach*.28)
	walk.target=target
	walk.height=.123*scale_y*landing_force
	rear.global_position=target.lerp(walk.from,.5)+Vector3.UP*walk.height
