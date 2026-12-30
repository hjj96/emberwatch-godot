extends RefCounted
## Close-up acting on the four rigid upper-body pivots. Feet, facing and
## movement remain with the gait solver. Both solvers share these joints.
const NEAR2 := 22.0 * 22.0
const FAR2 := 30.0 * 30.0
const JOINTS := ["BodyPivot","HeadPivot","HandL","HandR","FootL","FootR"]

var chest: Node3D
var head: Node3D
var palm: Node3D
var tool: Node3D
var left: Node3D
var right: Node3D
var chest_angles: Vector3
var chest_point: Vector3
var head_angles: Vector3
var palm_angles: Vector3
var palm_point: Vector3
var tool_angles: Vector3
var tool_point: Vector3
var applied := false
var phase := 0.0
var pace := 0.0
var stride := 0.0
var drag := 0.0
var role: String
var strength := 1.0

var last_pose:=-INF
var last_speed:=0.0
var travel:=Vector2.ZERO
var inside:=0.0
var brace:=0.0
var ready:=0.0

func _init(foe: Dictionary) -> void:
	var parts: Dictionary=foe.parts
	chest=parts.BodyPivot[0]
	head=parts.HeadPivot[0]
	palm=parts.HandL[0]
	tool=parts.HandR[0]
	left=parts.FootL[0]
	right=parts.FootR[0]
	phase=TAU*fposmod(float(foe.march_id)*.618034,1.0)
	strength=.92+.15*cos(phase)
	role=foe.family
	if foe.carries_bow: role="archer"
	elif foe.thrower: role="thrower"

# Both solvers smooth from the previous transforms. Restore those inputs,
# including the wrist before a bow draw, so a held pose never accumulates.
func restore() -> void:
	if not applied: return
	chest.rotation=chest_angles
	chest.position=chest_point
	head.rotation=head_angles
	palm.rotation=palm_angles
	palm.position=palm_point
	tool.rotation=tool_angles
	tool.position=tool_point
	applied=false

## Visual bearing only. A single blocked frame can point sideways while
## the following frame points down the lane. Let the feet make that step
## without swinging the face and the entire weapon through 90 degrees.
func steer(foe:Dictionary, forward:Vector2, dist:float, dt:float, now:float, nearest:float) -> Vector2:
	var speed:=dist/maxf(.001,dt)
	var yaw:float=foe.node.rotation.y
	var heavy:=role=="champion"
	var locked:bool=foe.stun>0 or foe.has("actor_attack") or foe.has("hero_swing") or foe.has("wall_order") or foe.has("bow_order") or foe.has("hex_order") or foe.has("throw_order") or foe.has("gust")
	if now-last_pose>.15 or now<last_pose:
		travel=forward
		inside=0.0
		brace=0.0
		ready=0.0
		last_speed=speed
	last_pose=now
	if dt<=0: return forward
	if locked or forward.is_zero_approx():
		travel=forward
		var recover:=exp(-dt*22.0)
		inside*=recover
		brace*=recover
		ready*=recover
		last_speed=speed
		return forward
	var moving:=smoothstep(.10,.65,speed)
	var aim:=forward
	# A visible corner gets a look ahead before the leading foot rotates.
	var route:PackedVector2Array=foe.route
	var index:int=foe.point
	if index+1<route.size():
		var corner:=route[index]
		var preview:=1.0-smoothstep(.57,1.56,corner.distance_to(foe.at))
		aim=forward.lerp(corner.direction_to(route[index+1]),preview*.60)
	var turn:=clampf(angle_difference(yaw,-atan2(aim.x,-aim.y)),-1.0,1.0)
	inside=lerpf(inside,turn*moving,1.0-exp(-dt*17.0))
	# A checked step keeps the body moving into the stop. A chief catches
	# considerably later than a runner. Do not trigger on the initial spawn.
	var stop:=smoothstep(.45,1.52,last_speed-speed)
	brace=maxf(stop,brace*exp(-dt*(6.6 if heavy else 10.0)))
	last_speed=lerpf(last_speed,speed,1.0-exp(-dt*12.0))
	var alarm:=1.0-smoothstep(2.6,5.6+strength,nearest)
	ready=lerpf(ready,alarm*moving,1.0-exp(-dt*9.0))
	if moving<.01:
		travel=forward
		return forward
	var response:=14.0 if heavy else 22.0 if role=="runner" else 17.0
	travel=travel.lerp(forward,1.0-exp(-dt*response))
	if travel.length_squared()<.065: travel=forward
	return travel.normalized()

func sample(foe: Dictionary, dist: float, dt: float, now: float, range2: float) -> void:
	if range2>=FAR2 or foe.has("axe_recoil") or foe.has("gust") or foe.stun>0:
		pace=0.0
		stride=0.0
		drag=0.0
		return
	chest_angles=chest.rotation
	chest_point=chest.position
	head_angles=head.rotation
	palm_angles=palm.rotation
	palm_point=palm.position
	tool_angles=tool.rotation
	tool_point=tool.position
	applied=true

	# A boot moving ahead drives the opposite shoulder. The equipment has
	# more inertia. None of these oscillations advance on a blocked step.
	var heavy:=role=="champion"
	# Brace can reseat the collision body during a committed strike.
	# Let the boots follow that adjustment without starting another
	# walking swing in the weapon shoulder over the authored wind-up.
	var bracing:=foe.has("wall_order") or foe.has("hero_swing")
	var speed:=0. if bracing else dist/maxf(.001,dt)
	pace=lerpf(pace,smoothstep(.12,.86,speed),1.0-exp(-dt*13.0))
	var reach:=clampf((left.position.z-right.position.z)/(.77 if heavy else .66),-1.0,1.0)
	stride=lerpf(stride,reach*pace,1.0-exp(-dt*24.0))
	drag=lerpf(drag,stride,1.0-exp(-dt*(6.4 if heavy else 10.0)))
	var gain:=1.0-smoothstep(NEAR2,FAR2,range2)
	if foe.has("actor_attack") and not foe.actor_attack.is_empty():
		var order: Dictionary=foe.actor_attack
		var contact: float=order.contact
		var pull:=smoothstep(order.start,contact-.07,now)*(1.0-smoothstep(contact-.07,contact,now))
		var drive:=smoothstep(contact-.07,contact+.03,now)*(1.0-smoothstep(contact+.05,order.end,now))
		# The weapon wrist follows its authored path. Load the rear hip
		# first, then extend through contact with the free hand pulling back.
		var load:=(pull-drive)*gain*(1.18 if heavy else .85)
		chest.position+=Vector3(-.092*load,-.087*pull*gain,-.101*load)
		head.rotation+=Vector3(.095*load,.135*load,0)
		palm.position+=Vector3(.057*pull*gain,.15*pull*gain,.27*load)
		palm.rotation.x-=.40*load
		gain*=1.0-smoothstep(order.start,contact-.08,now)*(1.0-smoothstep(contact+.05,order.end,now))
	if gain<.001: return
	var wave:=sin(now*(2.5+.22*strength if heavy else 3.2+.49*strength)+phase)
	var rest:=wave*(1.0-pace)
	var swing:=stride*strength
	var lag:=stride-drag
	var pass_height:=maxf(0.0,pace-absf(stride))
	var tilt:=Vector3.ZERO
	var hips:=Vector3(0,.026*rest,0)
	var free:=Vector3(0,.05*rest,0)
	var held:=Vector3(0,.032*rest,0)
	var wrist:=Vector3.ZERO
	var guard:=Vector3.ZERO
	match role:
		"runner":
			# Low, quick sprint. Wide alternating elbows, blade trails the hip.
			hips+=Vector3(.057*swing,-.067*pace+.092*pass_height,.074*pace)
			tilt=Vector3(.102*pace-.043*pass_height,.24*swing,-.11*swing)
			free+=Vector3(.07*pace,.13*absf(swing),.26*swing)
			held+=Vector3(-.072*pace,.095*absf(drag),-.217*drag)
			guard=Vector3(-.37*swing,0,-.18*pace)
			wrist=Vector3(.42*drag,.13*lag,.21*pace)
		"champion":
			# Broad weighted steps. Heave the axe onto one shoulder, letting
			# the head of the weapon settle after the weight has transferred.
			hips+=Vector3(.131*drag,-.063*absf(swing),-.032*pace)
			tilt=Vector3(-.083*pace,.135+.14*drag,-.126*drag)
			free+=Vector3(.063,-.075+.13*absf(swing),.16*swing)
			held+=Vector3(-.056,.24+.074*drag,-.129*drag)
			guard=Vector3(.19*swing,0,-.21)
			wrist=Vector3(-.68+.21*lag,.174,.26+.085*drag)
		"archer":
			# Keep the bow clear of the legs while running sideways on guard.
			var draw:=0.0
			if foe.has("bow_order"):
				draw=smoothstep(foe.bow_order.start,foe.bow_order.contact-.15,now)
			else:
				draw=1.0-smoothstep(.035,.25,now-float(foe.get("bow_release",-1.0)))
			tilt=Vector3(-.085*draw,-.26-.29*draw,.04*swing)
			free+=Vector3(.04,.16,.22)
			held+=Vector3(.24,.18,-.16*drag)
			guard=Vector3(-.17,-.23,-.52)
		"mage":
			# The empty palm beckons while the staff stays close to vertical.
			var ritual:=sin(now*2.7+phase)
			tilt=Vector3(-.078*pace,.16*ritual,-.052*drag)
			free+=Vector3(-.13+.14*ritual,.26+.125*ritual,.21)
			guard=Vector3(-.64+.35*ritual,-.32,-.24*ritual)
			held+=Vector3(-.071,.11+.053*drag,.09)
			wrist=Vector3(-.22*drag,.12*ritual,.091*swing)
			if foe.has("hex_order"):
				var cast:=smoothstep(foe.hex_order.start,foe.hex_end,now)
				free+=Vector3(.18,.22,.33)*sin(PI*cast)
				tilt.y+=.24*sin(TAU*cast)
		"thrower":
			# Both hands reach for the stone. Dip and lean back before
			# snapping forward; the existing throw order controls its release.
			var lift:=0.0
			if foe.has("throw_order"):
				var t:=inverse_lerp(foe.throw_order.start,foe.throw_order.end,now)
				lift=smoothstep(.0,.56,t)*(1.0-smoothstep(.74,1.0,t))
			var release:=1.0-smoothstep(.03,.31,now-float(foe.get("throw_released",-1.0)))
			hips+=Vector3(.093*drag,-.06*pace-.10*lift,-.086*lift)
			tilt=Vector3(.093*pace-.17*lift+.23*release,.095*drag,-.072*drag)
			free+=Vector3(-.115,.11+.16*lift,.155+.14*swing-.13*lift)
			held+=Vector3(.102,.11+.16*lift,.155-.14*drag-.13*lift)
			wrist=Vector3(-.26*(1.0-lift-release),.23,.29)
			guard.z=-.29
		_:
			# March behind a raised fist, keeping the weapon in reserve.
			hips+=Vector3(.083*swing,.05*pass_height,0)
			tilt=Vector3(.04*pace,-.16+.128*swing,-.066*swing)
			free+=Vector3(-.09,.21+.06*drag,.21+.17*swing)
			guard=Vector3(-.37-.24*swing,-.19,-.12)
			held+=Vector3(-.076,.125,-.16*drag)
			wrist=Vector3(-.23+.32*drag,-.24,.16)
	# Pivot into the bend. The inside shoulder dips while the outside arm
	# balances and the weapon follows. The feet remain on their world pins.
	var lean:=inside*(.74 if heavy else 1.0)
	hips+=Vector3(lean*.119,-absf(lean)*.058-brace*.129,brace*.113)
	tilt+=Vector3(brace*.18,lean*.215,-lean*.306)
	head.rotation+=Vector3(-brace*.17,inside*.472,lean*.092)*gain
	free+=Vector3(.158*lean,.19*brace+.163*maxf(0,-lean),-.217*lean)
	held+=Vector3(.132*lean,.15*brace+.18*maxf(0,lean),.218*lean+.14*brace)
	wrist+=Vector3(.51*brace,-lean*.28,lean*.36)
	# Close ranks before a blow. The runner presents a low knife, the
	# shield hand leads the guard and the chief hoists a heavy weapon.
	if role=="runner":
		tilt.x+=ready*.171
		hips.y-=ready*.105
		held+=Vector3(-.12,-.086,.242)*ready
		wrist+=Vector3(.73,.39,.255)*ready
	elif heavy:
		held+=Vector3(-.15,.282,-.135)*ready
		wrist+=Vector3(-.49,-.16,-.28)*ready
		tilt.z-=.127*ready
	elif role=="orc":
		free+=Vector3(-.118,.202,.176)*ready
		guard.x-=.36*ready
		tilt.y-=.162*ready
	chest.position+=hips*gain
	chest.rotation+=tilt*gain
	head.rotation+=(Vector3(-.044*rest,.06*lag,0)-tilt*.76)*gain
	palm.position+=free*gain
	palm.rotation+=guard*gain
	tool.position+=held*gain
	tool.rotation+=wrist*gain
