extends Node3D
## Ground attacks lock their area before contact. The pose, marker and
## damage all use the same siege clock, including when a rune slows it.
const GUARDIAN = preload("res://scenes/runic_guardian.gd")
const Reach = preload("res://scenes/enemy_reach.gd")
const SPIDER_WINDUP := .50
const SPIDER_RADIUS := 1.17
var battle: Node3D
var g: Node3D
const DANGER = preload("res://scenes/danger_zone.gd")
var active := {}

func setup(live: Node3D, siege: Node3D) -> void:
	g=live
	battle=siege

func _ring(at: Vector2) -> DANGER:
	if DisplayServer.get_name()=="headless": return null
	var zone:=DANGER.new()
	add_child(zone)
	zone.position=battle._world(at,.11)
	zone.mark(SPIDER_RADIUS,PI,g)
	return zone

func update(foe: Dictionary, forward: Vector2) -> bool:
	var time: float=battle.elapsed
	if foe.has("heavy_order"):
		var order: Dictionary=foe.heavy_order
		if is_instance_valid(order.marker):
			order.marker.progress(inverse_lerp(order.start,order.contact,time))
		if time+.000001>=order.contact:
			_finish(foe,order)
		return true
	if time<float(foe.get("heavy_recover",0.0)): return true
	if time<float(foe.next): return false
	var spider: bool=foe.family=="brute"
	var at: Vector2=foe.at
	var mark: Vector2=g.position_xz
	var kind := "hero"
	var panel := {}
	var reach:=float(foe.melee_reach)
	var acquire:=reach+Reach.STEP
	if g.hp<=0 or g.now<g.recover_at or g.air>.83 or at.distance_squared_to(mark)>acquire*acquire or not _clear(at,mark,g.air+.64):
		if not foe.has("siege_target") and battle._at_hearth(foe):
			kind="hearth"
			mark=Vector2.ZERO
			reach=foe.hearth_reach
		else:
			# At the assigned slot the remaining travel vector is zero.
			# Test the lane towards the tower, including any intervening wall.
			if foe.has("siege_target") and at.distance_squared_to(foe.goal)<.04:
				var rig: Dictionary=g.build.records.get(foe.siege_target,{})
				if not rig.is_empty(): forward=at.direction_to(battle._point(rig))
			panel=battle._near_panel(foe,forward)
			if panel.is_empty(): return false
			kind="wall"
			var shape: Array=g.build.shape(panel)
			mark=Reach.foot(shape,at)
			reach=Reach.edge(foe,shape)+float(shape[4])
	var heading:=at.direction_to(mark)
	if heading.is_zero_approx(): heading=forward if not forward.is_zero_approx() else Vector2.DOWN
	var slam := not spider and int(foe.get("guardian_strikes",0))%2==1
	var duration := SPIDER_WINDUP if spider else GUARDIAN.SLAM_TIME if slam else GUARDIAN.CROSS_TIME
	var marker:=_ring(mark) if spider else null
	foe.heavy_order={"start":time,"contact":time+duration,"mark":mark,"target":kind,"panel":panel,
		"aim":heading,"marker":marker,"slam":slam,"reach":reach}
	foe.heavy_aim=heading
	battle._trace_swing(foe,foe.heavy_order,"heavy_order")
	if not spider:
		foe.guardian_strikes=int(foe.get("guardian_strikes",0))+1
		foe.node.begin_raid_attack(slam,float(foe.melee_reach)+.05,g)
	active[foe.id]=foe
	g.events.append({"kind":"spiderWindup" if spider else "guardianRaidWindup","source":foe.id,
		"at":mark,"origin":at,"target":kind,"contact":time+duration,"slam":slam})
	return true

func _clear(from: Vector2,to: Vector2,height: float) -> bool:
	return battle.projectile_clear(battle._world(from,.66),battle._world(to,height),"")

func _finish(foe: Dictionary, order: Dictionary) -> void:
	var time: float=battle.elapsed
	var spider: bool=foe.family=="brute"
	var reach := GUARDIAN.SLAM_REACH if order.slam else float(foe.melee_reach)+.05
	var at: Vector2=foe.at
	var current: Vector2=g.position_xz
	var hit:=false
	var damage:=int(foe.stats.damage)
	if not spider and order.slam: damage+=5
	# The spider's reach comes from its forelegs. Moving its collider here
	# used to skip the last half metre in a single simulation step.
	_clear_order(foe)
	foe.strike=time
	foe.next=time+float(foe.stats.interval)
	foe.heavy_recover=time+(.31 if spider else .55)
	if not battle._skip_melee(foe):
		match order.target:
			"hero":
				var arc: bool=order.slam or at.distance_squared_to(current)<.04 or order.aim.dot(at.direction_to(current))>=.55
				var in_mark: bool=not spider or current.distance_squared_to(order.mark)<=SPIDER_RADIUS*SPIDER_RADIUS
				if g.hp>0 and g.air<(.55 if order.slam else .85) and at.distance_squared_to(current)<=reach*reach and arc and in_mark and _clear(at,current,g.air+.64):
					hit=g.hurt_hero(damage,foe.id,at,&"overhead" if order.slam else &"side")
			"wall":
				var panel: Dictionary=battle._near_panel(foe,order.aim)
				if not panel.is_empty() and panel.id==order.panel.id:
					battle._structure_hit(panel,foe,damage)
					hit=true
			"hearth":
				if battle._at_hearth(foe):
					battle.fire=maxi(0,battle.fire-battle.incoming_damage(foe.id,"hearth",damage))
					g.events.append({"kind":"hearthHit","source":foe.id,"hp":battle.fire})
					hit=true
	if order.slam and DisplayServer.get_name()!="headless":
		battle.enemy_fx.slam(battle,at,GUARDIAN.SLAM_REACH)
		g._chips(at,"stone")
	g.events.append({"kind":"spiderContact" if spider else "guardianRaidContact","source":foe.id,
		"target":order.target,"hit":hit,"slam":order.slam,"at":order.mark})

func _clear_order(foe: Dictionary) -> void:
	var order: Dictionary=foe.heavy_order
	if is_instance_valid(order.marker):
		order.marker.hide()
		order.marker.queue_free()
	if foe.family=="guardian": foe.node.hide_raid_tell()
	active.erase(foe.id)
	foe.erase("heavy_order")

func interrupt(foe: Dictionary, heavy: bool) -> void:
	if not foe.has("heavy_order") or (foe.family=="guardian" and not heavy): return
	_clear_order(foe)
	foe.next=battle.elapsed+.70
	foe.heavy_recover=battle.elapsed+.27

func reset() -> void:
	for foe in active.values():
		if is_instance_valid(foe.node): _clear_order(foe)
	active.clear()

# Two diagonal groups of four legs share one support transform apiece.
# While a group is down, compensate the body's advance and turn in its local
# frame. The other group steps forward in the air. Keep the original root
# transforms for the windup, lunge and recoil.
class SpiderSteps:
	# Stride length is in world units, while the leg limits are local.
	const LENGTH := .30 * Reach.MAIN.ACTOR_SCALE
	const REST_DELAY := .09
	const TURN_LIMIT := .235
	const SWEEP_LIMIT := .38
	var feet: Array[Array]=[[],[]]
	var holding := 0
	var phase := .5
	var planted := Transform3D.IDENTITY
	var takeoff := Transform3D.IDENTITY
	var landing := Transform3D.IDENTITY
	var weight := 0.0
	var last_root := Transform3D.IDENTITY
	var lead := Vector3.ZERO
	var twist := 0.0
	var still := 0.0

	func _init(foe: Dictionary) -> void:
		for i in 8: feet[(i+i/4)%2].append(foe.parts["Leg%d"%i])
		holding=int(foe.march_id)%2
		planted=foe.node.transform
		takeoff=planted
		landing=planted
		last_root=planted

	func apply(foe: Dictionary, travel: float, dt: float) -> void:
		var root: Transform3D=foe.node.transform
		if dt<=0.: return
		var inv:=root.affine_inverse()
		var delta:=inv*last_root
		last_root=root
		var turn:=-delta.basis.get_euler().y
		# Count the outside claws' arc as travel, even in a pivot.
		var move:=travel+absf(turn)*.93
		var walking:=move>dt*.018
		var gain:=1.-exp(-dt*20.)
		still=0. if walking else still+dt
		weight=lerpf(weight,1. if walking or (still<REST_DELAY and weight>0.) else 0.,gain)
		if walking:
			var budget:=LENGTH/maxf(move,.48*dt)
			lead=lead.lerp((-delta.origin*budget).limit_length(.30),gain)
			twist=lerpf(twist,clampf(turn*budget,-TURN_LIMIT,TURN_LIMIT),gain)
		elif weight<.001:
			phase=.5
			planted=root
			takeoff=root
			landing=root
			weight=0.0
			lead=Vector3.ZERO
			twist=0.
		elif still>=REST_DELAY:
			# Decay the anchors themselves so a restart cannot restore an old offset.
			planted=planted.interpolate_with(root,gain)
			takeoff=takeoff.interpolate_with(root,gain)
			lead*=1.-gain
			twist*=1.-gain
		phase+=minf(move,dt*2.35)/LENGTH
		if phase>=1.0:
			phase=fposmod(phase,1.0)
			holding=1-holding
			takeoff=planted
			planted=landing
		var support_yaw:=0.
		var support_offset:=Vector3.ZERO
		for group in 2:
			var stance:=group==0
			var side:=holding if stance else 1-holding
			var frame: Transform3D=inv*(planted if stance else takeoff)
			# Limit reach on sharp turns, where a spider should pivot.
			var yaw:=clampf(frame.basis.get_euler().y,-TURN_LIMIT,TURN_LIMIT)
			var offset:=frame.origin.limit_length(.24)
			var lift:=0.0
			if stance:
				support_yaw=yaw
				support_offset=offset
			else:
				var step:=clampf((phase-.12)/.80,0.0,1.0)
				var ease:=smoothstep(0.0,1.0,step)+1.75*step*step*(1.-step)*(1.-step)*(1.-2.*step)
				yaw=lerpf(yaw,twist*(1.5-phase),ease)
				offset=offset.lerp(lead*(1.5-phase),ease)
				# Keep the rear and front claws in order even when their
				# two diagonals rotate around the body in opposite directions.
				var sweep:=absf(offset.z-support_offset.z)+1.25*absf(yaw-support_yaw)
				if sweep>SWEEP_LIMIT:
					yaw=lerpf(support_yaw,yaw,SWEEP_LIMIT/sweep)
					offset=support_offset.lerp(offset,SWEEP_LIMIT/sweep)
				lift=sin(ease*PI)*weight
			var pivot:=Basis(Vector3.UP,yaw)
			if not stance: landing=root*Transform3D(pivot,offset)
			for row: Array in feet[side]:
				var leg: Node3D=row[0]
				var base: Vector3=row[1]
				var at:=pivot*base+offset
				var facing:=pivot
				if not stance:
					# Front claws reach first, back legs drag then flick. No
					# offset survives touchdown on the supporting diagonal.
					var front:=.5-base.z
					var hand:=signf(base.x)
					var arc:=lift*(.72+front*.46)
					var rake:=arc*(.50-phase)*.33
					at.z-=rake*front
					at.x+=hand*arc*.041
					facing*=Basis.from_euler(Vector3(0,hand*rake,hand*arc*.245))
				leg.transform=Transform3D(facing,at)

func spider_pose(foe: Dictionary, travel: float, dt: float) -> void:
	var order: Dictionary=foe.get("heavy_order",foe.get("wall_order",{}))
	var time: float=battle.elapsed
	var age:=time-float(foe.strike)
	var free:bool=foe.stun<=0 and not foe.has("gust") and not foe.has("axe_recoil")
	if free and order.is_empty() and age>=.31:
		if not foe.has("spider_steps"): foe.spider_steps=SpiderSteps.new(foe)
		foe.spider_steps.apply(foe,travel,dt)
		return
	foe.erase("spider_steps")
	# Coil, rear up, hang for a beat, then scissor both front claws
	# inward. Time comes from the actual order, including frost delays.
	var coil:=0.0
	var rear:=0.0
	var snap:=0.0
	if not order.is_empty():
		var u:=clampf(inverse_lerp(order.start,order.contact,time),0.0,1.0)
		coil=smoothstep(.0,.21,u)*(1.0-smoothstep(.22,.47,u))
		rear=smoothstep(.18,.66,u)*(1.0-smoothstep(.78,1.0,u))
		snap=smoothstep(.78,1.0,u)
	elif free and age<.31:
		snap=1.0-smoothstep(.024,.31,age)
		rear=.14*sin(PI*smoothstep(.046,.31,age))
	var node:Node3D=foe.node
	var pitch:=.40*rear-.14*coil-.155*snap
	var rise:=.128*rear-.061*coil-.043*snap
	var surge := .42*snap-.13*rear-.06*coil
	if free:
		node.position.y+=rise*Reach.MAIN.ACTOR_SCALE
		node.rotation.x=pitch
		node.position+=Vector3.FORWARD.rotated(Vector3.UP,node.rotation.y)*surge*Reach.MAIN.ACTOR_SCALE
	var unpitch:=Basis(Vector3.RIGHT,-pitch)
	for i in 8:
		var data: Array=foe.parts["Leg%d"%i]
		var leg:Node3D=data[0]
		var rest:Vector3=data[1]
		var side:=signf(rest.x)
		# Undo only the thorax tilt for grounded pairs. Both rear pairs
		# brace the body while the forelegs fan out and reach the marker.
		var mount:=unpitch*(rest-Vector3.UP*rise)
		var claw:=1.0 if i%4==0 else .44 if i%4==1 else 0.0
		var sweep:=claw*(1.12*snap+.15*rear-.17*coil)
		var lift:=claw*(.94*rear+.08*coil+.07*snap)
		mount+=Vector3(side*(.07*rear-.13*snap),.34*rear+.08*snap,-.4*snap+.21*coil-.095*rear)*claw
		mount+=unpitch*Vector3.BACK*surge*(1.-claw)
		leg.transform=Transform3D(unpitch*Basis.from_euler(Vector3(0,side*sweep,side*lift)),mount)

class Flight:
	var phase:float
	var rate:float
	var last_yaw:float
	var bank:=0.0
	var pitch:=0.0

	func _init(id:int,yaw:float)->void:
		phase=fposmod(id*2.39996,TAU)
		rate=18.0+float((id*7)%11)*.53
		last_yaw=yaw

# The same wing hinges feed the individual mesh and the crowd renderer.
# Flight only turns the silhouette. Lift and the committed target stay in Siege.
func bat_pose(foe: Dictionary, travel: float, dt: float) -> void:
	var node:Node3D=foe.node
	var yaw:=node.rotation.y
	var flight:Flight=foe.get("flight")
	if not flight:
		flight=Flight.new(foe.march_id,yaw)
		foe.flight=flight
	var time:float=battle.elapsed
	var order:Dictionary=foe.get("bat_hunt",{})
	var flare:=0.0
	var tuck:=0.0
	var rise:=0.0
	if not order.is_empty():
		if order.done:
			var u:=clampf((time-float(order.climb))/battle.BAT_CLIMB,0.0,1.0)
			tuck=1.0-smoothstep(.02,.31,u)
			rise=sin(PI*smoothstep(0,.92,u))
		else:
			var age:=time-float(order.start)
			var dive:=clampf((age-battle.BAT_TELEGRAPH)/battle.BAT_SWEEP,0.0,1.0)
			flare=smoothstep(.35,.91,age/battle.BAT_TELEGRAPH)*(1.0-smoothstep(.0,.38,dive))
			tuck=smoothstep(.0,.49,dive)
	else:
		var age:=time-float(foe.dive)
		tuck=smoothstep(0,.16,age)*(1.0-smoothstep(.35,.68,age))
		rise=sin(PI*smoothstep(.72,1.38,age))
	var step:=maxf(.001,dt)
	var turn:=clampf(angle_difference(flight.last_yaw,yaw)*.085/step,-.57,.57)
	flight.last_yaw=yaw
	flight.bank=lerpf(flight.bank,turn,1.0-exp(-dt*12.0))
	flight.pitch=lerpf(flight.pitch,-.084+.32*flare-.46*tuck+.44*rise,1.0-exp(-dt*25.0))
	var glide:=smoothstep(.77,1.0,sin(time*3.1+float(foe.march_id)*1.3))*(1.0-rise) if order.is_empty() else 0.0
	var burst:=smoothstep(.2,3.8,travel/step)
	flight.phase=fposmod(flight.phase+dt*flight.rate*(.90+.18*burst+.38*rise-.48*glide),TAU)
	var beat:=sin(flight.phase+.27*cos(flight.phase))
	var fold:=maxf(tuck,flare)
	var flap:=lerpf(.15+.73*beat,.11,glide)
	# Keep low passes from driving a wingtip into the ground.
	flap=maxf(flap,-.015-.58*smoothstep(.45,1.25,foe.lift))
	var sweep:=lerpf(.22*(1.0-beat),.075,glide)
	flap=flap*(1.0-fold)+1.08*flare+.30*tuck
	sweep=sweep*(1.0-fold)+.87*tuck
	if not foe.has("gust") and not foe.has("axe_recoil"):
		node.rotation.z=flight.bank
		node.rotation.x=flight.pitch+.083*beat*(1.0-fold)*(1.0-glide)
	for key in ["WingL","WingR"]:
		var data:Array=foe.parts[key]
		var wing:Node3D=data[0]
		var side:float=signf(data[1].x)
		var feather:=.19*cos(flight.phase)*(1.0-fold)*(1.0-glide)
		wing.rotation=data[2]+Vector3(feather+.28*tuck,-side*sweep,side*flap-.38*flight.bank)
