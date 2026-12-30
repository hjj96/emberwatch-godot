extends Node3D
## Animated guardian used at treasure sites and in siege waves.
const MODEL = preload("res://assets/runic-guardian.glb")
const CROSS_TIME := .60
const SLAM_TIME := .83
const CROSS_REACH := 2.45
const SLAM_REACH := 2.75
const CROSS_DOT := .56
const SPEED := 1.19
const BOOT_Z := .11 # Neutral ankle position along the imported +Z walk.
const STOP_DELAY := .13
const HP := 116
var player: AnimationPlayer
var actor: Node3D
const DANGER = preload("res://scenes/danger_zone.gd")
var tell: DANGER
var state := &"Idle"
var impact_at := INF
var ready_at := 0.0
var aim := Vector2.UP
var attack_count := 0
var cue_paint: ShaderMaterial
var boots: Array[Node3D]
var planted := [Vector2.INF,Vector2.INF]
var corrections := [Vector2.ZERO,Vector2.ZERO]
var release := [Vector3.ZERO,Vector3.ZERO]
var release_time := 0.0
var last_step := [Vector2.INF,Vector2.INF]
var last_heading := NAN
var held := 0.0
var stride := Vector2.ZERO
var pivot := 0.0
var last_at := Vector3.ZERO
var lift := 1.0

func _ready() -> void:
	actor=MODEL.instantiate()
	add_child(actor)
	preload("res://scenes/bestiary/style/rigid_faces.gd").guardian(actor)
	player=actor.find_child("AnimationPlayer",true,false) as AnimationPlayer
	boots=[actor.find_child("Boot_L",true,false),actor.find_child("Boot_R",true,false)]
	player.mixer_applied.connect(_support)
	for clip in [&"Idle",&"Walk"]:
		player.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	_play(&"Idle")
	if DisplayServer.get_name()=="headless": return
	tell=DANGER.new()
	cue_paint=tell.paint
	add_child(tell)
	tell.position.y=.11

func _play(next:StringName, blend:=.10) -> void:
	if next==state and player.current_animation==next and player.is_playing(): return
	release_time=blend if state==&"Walk" else 0.0
	last_step.fill(Vector2.INF)
	planted.fill(Vector2.INF)
	corrections.fill(Vector2.ZERO)
	state=next
	player.speed_scale=1.0
	player.play(next,blend)

# A blocked frame must not restart the imported walk. Budget a step
# for a turn around the boots as well as for linear travel.
func _walk(distance: float, dt: float) -> void:
	if dt<=0.: return
	var first:=not is_finite(last_heading)
	var turn:=angle_difference(last_heading,rotation.y) if not first and state in [&"Idle",&"Walk"] else 0.
	last_heading=rotation.y
	var start:=last_at
	last_at=global_position
	var move:=distance+absf(turn)*.47
	if move<dt*.028:
		held+=dt
		if state==&"Walk" and held<STOP_DELAY: return
		_play(&"Idle",.13)
		return
	held=0.
	# Match the clip's stride to the scaled model. Shorten slow steps
	# instead of holding a boot in midair for the whole stop.
	var scale_z:=global_basis.get_scale().z
	var step:=clampf(move,.46*dt,SPEED*2.15*dt)
	var delta:Vector3=global_basis.orthonormalized().inverse()*(global_position-start)
	var budget:=(Vector2.DOWN*distance if first else Vector2(delta.x,delta.z).limit_length(distance))/step
	var swing:=clampf(turn*scale_z/step,-2.05,2.05)
	var gain:=1.-exp(-dt*12.) if state==&"Walk" else 1.
	stride=stride.lerp(budget,gain)
	pivot=lerpf(pivot,swing,gain)
	lift=lerpf(lift,clampf(move/step,.48,1.),gain)
	_play(&"Walk",.13)
	player.speed_scale=1.0
	player.advance(step/(SPEED*scale_z))
	player.speed_scale=0.0

# The right boot supports the first half of Walk, the left the second.
# Keep the authored vertical track and release any turn correction in the air.
func _support() -> void:
	if state!=&"Walk" or player.current_animation!=&"Walk":
		if release_time>0.0:
			var fade:=1.0-smoothstep(0.0,release_time,player.current_animation_position)
			if fade<=0.0: release_time=0.0
			for i in 2:
				boots[i].global_position+=release[i]*fade
		return
	var phase:=player.current_animation_position/player.current_animation_length
	var loaded:=1 if phase<.5 else 0
	# Solve the loaded boot first, then leave room for its neighbour.
	var contact:=0.
	for pass_index in 2:
		var i:=loaded if pass_index==0 else 1-loaded
		var foot:=boots[i]
		var raw:=foot.global_position
		var local:=to_local(raw)
		var along:=(stride+Vector2(BOOT_Z,-local.x)*pivot).limit_length(1.13)
		local.x+=clampf(along.x,-.43,.43)*(local.z-BOOT_Z)
		local.z=BOOT_Z+along.y*(local.z-BOOT_Z)
		local.y*=lift
		var target:=to_global(local)
		var at:=Vector2(target.x,target.z)
		var t:=fposmod(phase*2+1-i,2.0)
		if i==loaded:
			if not planted[i].is_finite(): planted[i]=last_step[i] if last_step[i].is_finite() else at
			at+=(planted[i]-at).limit_length(.39)
		else:
			planted[i]=Vector2.INF
			at+=corrections[i]*(1.0-smoothstep(1.0,1.7,t))
		var shoe:=to_local(Vector3(at.x,target.y,at.y))
		var side:=signf(local.x)
		var limit:=.10 if i==loaded else maxf(.10,.64-contact)
		shoe.x=side*clampf(shoe.x*side,limit,.74)
		var end:=to_global(shoe)
		if i==loaded:
			contact=shoe.x*side
			corrections[i]=Vector2(end.x-target.x,end.z-target.z)
		last_step[i]=Vector2(end.x,end.z)
		release[i]=end-raw
		foot.global_position=end

func react(now:float, dead:bool, heavy:bool) -> void:
	if is_instance_valid(tell) and (dead or heavy or state not in [&"CrossStrike",&"GroundSlam"]): tell.hide()
	if dead:
		impact_at=INF
		_play(&"Collapse",.10)
		return
	if state in [&"CrossStrike",&"GroundSlam"] and not heavy: return
	impact_at=INF
	ready_at=now+1.32
	_play(&"HitReact",.075)
	player.seek(0,true)

func tick(system:Node3D, site:Dictionary, foe:Dictionary, hero:Vector2, dt:float) -> void:
	var g:Node3D=system.g
	var now:float=g.now
	var at:Vector2=foe.at
	var gap:=at.distance_to(hero)
	var facing:Vector2=foe.out
	if state in [&"CrossStrike",&"GroundSlam"] and now<ready_at:
		facing=aim
		var slam:=state==&"GroundSlam"
		var reach:=SLAM_REACH if slam else CROSS_REACH
		if now>=impact_at:
			impact_at=INF # The active beat is consumed even if the hero dodges.
			if is_instance_valid(tell): tell.hide()
			var arc:bool=slam or gap<.20 or aim.dot(at.direction_to(hero))>=CROSS_DOT
			var allowed:bool=site.alert and g.hp>0 and gap<=reach and g.air<(.55 if slam else .85)
			var clear:bool=allowed and absf(g.ground(at)-g.ground(hero))<.85 and system._clear(hero,at,g.air)
			if slam and system.native_art: g._chips(at,"stone")
			g.events.append({"kind":"runic_guardian_impact","id":foe.id,"attack":state,"contact":arc and clear})
			if arc and clear: g.hurt_hero(19 if slam else 14,foe.id,at,&"overhead" if slam else &"side",true)
		elif is_instance_valid(tell):
			var duration:=SLAM_TIME if slam else CROSS_TIME
			tell.progress(1.0-(impact_at-now)/duration)
		_place(system,at,facing,dt)
		return
	if now<ready_at:
		_place(system,at, (at.direction_to(hero) if site.alert and gap>.01 else facing),dt)
		return
	var target:Vector2=hero if site.alert else foe.home
	var distance:=at.distance_to(target)
	if distance>.07: facing=at.direction_to(target)
	if site.alert and gap<=2.19 and gap>.01 and system._clear(hero,at,g.air) and g.air<.85 and absf(g.ground(at)-g.ground(hero))<.85:
		aim=facing
		var slam:=attack_count%2==1
		attack_count+=1
		impact_at=now+(SLAM_TIME if slam else CROSS_TIME)
		ready_at=now+(2.42 if slam else 1.70)
		_place(system,at,facing,dt,true)
		_play(&"GroundSlam" if slam else &"CrossStrike",.09)
		if is_instance_valid(tell):
			tell.mark(SLAM_REACH if slam else CROSS_REACH,PI if slam else acos(CROSS_DOT),g)
		g.events.append({"kind":"runic_guardian_windup","id":foe.id,"attack":state,"impact_at":impact_at})
		return
	if distance>(1.38 if site.alert else .12):
		for bend in [0.0,.62,-.62,1.18,-1.18]:
			if system._walk(site,foe,at+facing.rotated(bend)*minf(distance,SPEED*dt)): break
	var walked:=at.distance_to(foe.at)
	_place(system,foe.at,facing,dt)
	_walk(walked,dt)

func _place(system:Node3D, at:Vector2, facing:Vector2, dt:float, snap:=false) -> void:
	position=system._world(at,0)
	if facing.length_squared()>.01:
		var yaw:float=system._bearing(facing)+PI # Imported model faces local +Z.
		rotation.y=yaw if snap else lerp_angle(rotation.y,yaw,1.0-exp(-11.0*dt))

func begin_raid_attack(slam: bool, reach := CROSS_REACH, live: Node3D = null) -> void:
	_play(&"GroundSlam" if slam else &"CrossStrike",.09)
	player.speed_scale=0.
	if is_instance_valid(tell):
		tell.mark(SLAM_REACH if slam else reach,PI if slam else acos(.55),live)

func hide_raid_tell() -> void:
	if is_instance_valid(tell): tell.hide()

func raid_pose(foe: Dictionary, time: float, distance: float, dt: float) -> void:
	var order: Dictionary=foe.get("heavy_order",foe.get("wall_order",{}))
	var recovering := time<maxf(foe.get("heavy_recover",0.),foe.get("wall_recover",0.))
	# Stones and scenery use the common obstruction order. A direct
	# cross-strike here has no area marker and cannot also hit the hero.
	if foe.has("wall_order") and state!=&"CrossStrike":
		_play(&"CrossStrike",.09)
	if (not order.is_empty() or recovering) and state in [&"GroundSlam",&"CrossStrike"]:
		# The siege advances in substeps, independent of render FPS.
		var marker := SLAM_TIME if state==&"GroundSlam" else CROSS_TIME
		var progress := 1. if order.is_empty() else clampf(inverse_lerp(order.start,order.contact,time),0.,1.)
		var age := maxf(0.,time-float(foe.strike)) if order.is_empty() else 0.
		var sample_at := minf(marker*progress+age,player.current_animation_length-.001)
		player.speed_scale=1.
		player.advance(maxf(0.,sample_at-player.current_animation_position))
		player.speed_scale=0.
		var load := smoothstep(.12,.69,progress)*(1.-smoothstep(.73,1.,progress))
		var strike := smoothstep(.76,1.,progress)*(1.-smoothstep(.05,.42,age))
		actor.position=Vector3(0,-.07*load,.16*strike-.11*load)
		if is_instance_valid(tell):
			tell.progress(progress)
			if not order.is_empty() and order.has("aim"):
				var bearing: Vector2=order.aim
				tell.global_rotation.y=atan2(bearing.x,bearing.y)
		return
	actor.position=Vector3.ZERO
	if recovering or foe.stun>0: return
	_walk(distance,dt)
