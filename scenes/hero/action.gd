extends RefCounted
## Add secondary movement after the base pose. Feet still use the existing
## contact solver. Neither the lean nor the weapon changes the collision root.
const T = preload("res://scenes/hero/techniques.gd")
const REST_ANGLES := [Vector3.ZERO,Vector3(-.69,-.44,-.38),Vector3(-.60,-.18,.05),Vector3(-1.06,-.31,-.23)]
var previous:=Vector2.ZERO
var load:=Vector2.ZERO
var sway:=Vector2.ZERO
var settled:=false

func layer(g:Node3D,dt:float,action:Dictionary,free:bool,airborne:bool,flinch:bool) -> void:
	var kit:RefCounted=g.hero_kit
	var m:RefCounted=g.hero_motion
	var body:Node3D=g.motion_keys.BodyPivot[0]
	var head:Node3D=g.motion_keys.HeadPivot[0]
	var right:Node3D=g.motion_keys.HandR[0]
	var left:Node3D=g.motion_keys.HandL[0]
	var speed:Vector2=g.pace
	# Load the outside leg on a sharp cut. Store the impulse in world space
	# so circling with the mouse cannot trigger a false direction change.
	if dt>0.:
		var change:Vector2=(speed-previous) if settled else Vector2.ZERO
		previous=speed
		settled=true
		load=(load*exp(-dt*10.)+change*.105).limit_length(1.)
		sway=sway.lerp(load,1.-exp(-dt*24.))
	if not free or g.hp<=0: return
	var busy:float=action.get("mix",0.)
	var carry:float=(1.-busy)*(.38 if airborne else 1.)
	if flinch:
		# Let the hit reaction plant the boots, but keep the weapon in hand.
		if kit.weapon!=T.AXE:
			stance(g.motion_keys,m,action,carry,false)
		return
	var lean:Vector2=-sway.rotated(g.visual_yaw)*carry
	var sprint:float=m.sprint_blend*carry
	body.position+=Vector3(-lean.x*.09,-lean.length()*.071,-lean.y*.108)
	body.rotation+=Vector3(lean.y*.152,-lean.x*.14,-lean.x*.207)
	head.rotation+=Vector3(-lean.y*.118,lean.x*.092,lean.x*.158)
	right.rotation.x+=lean.y*.29
	left.position.z+=lean.x*.18
	body.rotation.z-=.036*sprint*sin(TAU*g.stride)
	stance(g.motion_keys,m,action,carry,not airborne and g.stride_speed<1.1,
		kit.move.get("charged",false),g.now-kit.switched_at)
	if kit.weapon!=T.AXE and sprint>0.:
		_run_guard(body,right,left,kit.weapon,g.stride,sprint)
	var age:float=g.now-kit.dash_start
	if age<kit.DASH_TIME+.155 and not airborne:
		var dip:=smoothstep(.0,.048,age)*(1.-smoothstep(.126,kit.DASH_TIME+.155,age))*(1.-busy)
		var dir:Vector2=-kit.dash_direction.rotated(g.visual_yaw)
		body.position+=Vector3(.14*dir.x,-.245,.23*dir.y)*dip
		body.rotation+=Vector3(.33*dir.y,-.30,-.31*dir.x+.19)*dip
		head.rotation+=Vector3(-.26*dir.y,.29,.26*dir.x-.19)*dip
		right.position+=Vector3(.02,-.20,-.63)*dip
		right.rotation.x-=(.15 if kit.weapon==T.SPEAR else .35)*dip
		left.position+=Vector3(-.14,.11,.44)*dip

# Hold the long spear level with both hands. The maul rides a shoulder
# while the lighter sword trails below the belt, clear of the cloak.
func _run_guard(body:Node3D,right:Node3D,left:Node3D,id:int,phase:float,t:float) -> void:
	var beat:=sin(TAU*phase-.36)
	var step:=absf(beat)
	var tilt:=sway.length()*.11
	var grip:Vector3
	var angles:Vector3
	match id:
		T.SPEAR:
			grip=Vector3(-.72,1.02+.065*step,-.18+.13*beat)
			angles=Vector3(-.177+.039*beat-tilt,.21+.026*beat,.03)
			body.rotation.y-=.14*t
		T.SWORD:
			grip=Vector3(-.93,.98+.11*step,-.31+.25*beat)
			angles=Vector3(.126+.11*beat-tilt,-2.62+.23*beat,-.52)
		T.MAUL:
			grip=Vector3(-.91,1.22+.098*step,.22+.076*beat)
			angles=Vector3(-2.01+.138*beat-tilt,.12,.20)
			body.rotation.z+=.093*t
	right.position=right.position.lerp(grip,t)
	right.rotation=right.rotation.lerp(angles,t)
	if id==T.SPEAR:
		left.position=left.position.lerp(grip+Basis.from_euler(angles,right.rotation_order)*Vector3(0,0,1.23),t)
		left.position.z+=.44*sin(t*PI)
		left.rotation=left.rotation.lerp(angles,t*.9)

static func stance(parts:Dictionary,m:RefCounted,action:Dictionary,carry:float,still:=true,charged:=false,draw_age:=1.) -> void:
	var busy:float=action.get("mix",0.)
	var body:Node3D=parts.BodyPivot[0]
	var head:Node3D=parts.HeadPivot[0]
	var right:Node3D=parts.HandR[0]
	var left:Node3D=parts.HandL[0]
	if m.weapon!=T.AXE:
		right.rotation+=REST_ANGLES[m.weapon]*carry
		right.position+=Vector3(.061,.155,.13)*carry
		if m.weapon==T.MAUL:
			body.rotation.z+=.103*carry
			left.position+=Vector3(-.15,.22,.21)*carry
	# A quick draw across the body shows a weapon swap without holding input.
	var draw:=clampf(draw_age/.28,0.,1.)
	if draw<1.:
		var flip:=sin(PI*draw)*carry
		right.rotation.z-=.41*flip
		right.position+=Vector3(.19,.32,.21)*flip
		body.rotation.y+=.21*flip
	if not action.is_empty():
		var u:float=action.u
		var brace:=smoothstep(.0,.58,u)*(1.-smoothstep(.76,1.20,u))
		var follow:=smoothstep(.69,1.07,u)*(1.-smoothstep(1.11,1.81,u))
		var weight:float=[.86,.52,.76,1.25][m.weapon]
		var side:=1. if m.strike_style!=&"rising" else -1.
		if action.get("spin",false):
			# Spot the target before the shoulders return.
			head.rotation.y+=float(action.pose[0])*.98+.69*brace-.44*follow
		else:
			body.position.z+=weight*(.106*follow-.053*brace)
			body.rotation.x+=weight*(.079*follow-.066*brace)
			head.rotation.y+=side*.119*(brace-follow)
		if m.weapon==T.SPEAR or (m.weapon==T.MAUL and m.chain_step==1):
			# Slide the free glove along the actual shaft. Pull back towards
			# the butt as the weapon hand reaches out on a thrust.
			var slide:=lerpf(.82,-.57,follow) if m.weapon==T.SPEAR else .54
			var socket:=right.position+right.basis*Vector3(0.,0.,slide+.072)
			if m.weapon==T.SPEAR:
				# Release and re-grip around the right fist, never through it.
				socket.x+=.59*sin(PI*follow)
			left.position=left.position.lerp(socket,busy)
			left.rotation=left.rotation.lerp(right.rotation,busy*.86)
		if still:
			var rear:Node3D=parts.FootR[0] if side>0 else parts.FootL[0]
			rear.rotation.x+=weight*follow*.27
			_step_into_strike(parts,m,action,brace,follow)
		if charged:
			body.position.z+=.14*follow
			body.rotation.x+=.12*follow

# Grounded, stationary gestures only. Leave walk plants to the contact
# solver and elevated or airborne boots to the jump animation.
static func _step_into_strike(parts:Dictionary,m:RefCounted,act:Dictionary,brace:float,follow:float) -> void:
	var a:Node3D=parts.FootL[0]
	var b:Node3D=parts.FootR[0]
	var u:float=act.u
	if act.get("spin",false):
		# Two short travelling pivots, with the unloaded boot clearing
		# the ground on alternate half-turns.
		var turn:=TAU*smoothstep(.35,1.65,u)
		var arc:=sin(turn)
		a.position=a.position.rotated(Vector3.UP,turn)
		b.position=b.position.rotated(Vector3.UP,turn)
		a.position.y+=maxf(0.,arc)*.237
		b.position.y+=maxf(0.,-arc)*.213
		a.rotation.y+=turn
		b.rotation.y+=turn
	elif m.weapon==T.SPEAR:
		var step:=.42 if m.chain_step==2 else .26
		a.position.z+=follow*step
		a.position.y+=step*.27*sin(PI*follow)
		b.position.z-=brace*.135
		b.rotation.y-=.22*brace
	elif m.weapon==T.MAUL and m.chain_step==1:
		a.position.y+=.242*brace*(1.-smoothstep(.83,1.,u))
		a.position.z+=.27*follow
		a.rotation.x-=.39*brace
		b.rotation.y-=.27*brace
	elif m.weapon==T.SWORD:
		var side:=1. if m.chain_step==0 else -1.
		b.rotation.y+=side*(.21*follow-.34*brace)
		a.rotation.y+=side*.27*follow

# Each rig starts from its own rest / locomotion pose. One sampled key
# controls both the real swing and the rehearsal in the equipment screen.
static func strike_joint(key:String,part:Node3D,action:Dictionary,heavy:bool) -> void:
	var strike:Array=action.pose
	match key:
		"HandR":
			var power:=1.09 if heavy else 1.0
			part.position.y+=float(strike[5])*power
			part.position.z+=float(strike[6])*power
			if strike.size()>9: part.position.x+=float(strike[9])*power
			part.rotation+=Vector3(float(strike[2]),float(strike[3]),float(strike[4]))*power
		"HandL":
			part.position+=action.guard
			part.position.z+=float(strike[8])
			if strike.size()>10: part.position.y+=float(strike[10])
		"BodyPivot":
			part.rotation.y+=float(strike[0])
			part.position+=action.hip
			part.rotation.x+=float(strike[1])
			part.position.y+=float(strike[7])
			if strike.size()>11: part.rotation.z+=float(strike[11])
		"HeadPivot":
			if strike.size()>11: part.rotation.z-=float(strike[11])*.74
			part.rotation.y-=float(strike[0])*.98
