extends Node3D
## Only an explicitly connected local player owns a body. The second seat
## keeps HP and cooldowns across disconnects but never takes actions alone.
const LANG = preload("res://scenes/language.gd")
const COVER_RANGE := 2.28
const CONTACT := .15
const FINISH := .42
const MAIN = preload("res://scenes/main_mode.gd")
const RADIUS := MAIN.HERO_FOOTPRINT
const AllyPose = preload("res://scenes/ally_performance.gd")
const DamageType = preload("res://scenes/damage_type.gd")
const WoodlandMotion = preload("res://scenes/woodland_motion.gd")
var anim: AllyPose
const Mantle = preload("res://scenes/hero_mantle.gd")
const Footing = preload("res://scenes/hero_footing.gd")
var mantle: Mantle
var footing: Footing
var woodland_walk: WoodlandMotion
var g: Node3D
var model: Node3D
var at := Vector2.ZERO
var pace := Vector2.ZERO
var look := Vector2.UP
var gait := .18
var parts := {}
var wound_at := -5.0
var impact_at := -1.0
var next_swing := 0.0
const MAX_HP := 100
var hp := MAX_HP
var seat_revision := 0
var down_at := -1.0
var recover_at := -1.0
var rescue_since := -1.0
var hurt_at := -5.0
var down_pose := 0.0
var local_player := false
var local_axes := Vector2.ZERO
var local_strike := false
var local_heading := Vector2.UP
var local_pad_held := false
var local_pad_repair := false
var local_pad_id := -1
var local_focus := true
var local_keys_armed := true
var local_pad_armed := false

func setup(live: Node3D) -> void:
	g=live
	var spawn: Dictionary=g.data.meta.players.guest
	at=Vector2(spawn.x,spawn.z)
	Input.joy_connection_changed.connect(_local_device_changed)

func _attach_player() -> void:
	var heroes: Node3D=load("res://assets/%s-live-heroes.glb"%g.map_id).instantiate()
	model=heroes.find_child("Hero_guest",true,false)
	model.get_parent().remove_child(model)
	model.scale*=MAIN.ACTOR_SCALE
	heroes.free()
	g.actor.get_parent().add_child(model)
	g.companion=model
	anim=AllyPose.new()
	woodland_walk=WoodlandMotion.new()
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var joint: Node3D=model.find_child(key+"*",true,false)
		if joint: parts[key]=[joint,joint.position,joint.rotation]
	preload("res://scenes/axe_trail.gd").setup_grip(model)
	anim.setup(model,parts,19)
	if DisplayServer.get_name()!="headless":
		preload("res://scenes/frontier_finish.gd").apply(model,true)
		mantle=Mantle.new()
		mantle.fit(model,parts.BodyPivot[0],true)
		footing=Footing.new()
		footing.fit(model)
	woodland_walk.setup(model,parts,-2)
	# A wall may have been built while the seat was vacant.
	if g._blocked(at,at,0.0,RADIUS,"",false):
		_find_spawn()
	_pose(0.0,0.0)

func _detach_player() -> void:
	g.build.crew_repair.stop(g)
	g.rescue_since=-1.0
	rescue_since=-1.0
	g.companion=null
	parts.clear()
	anim=null
	mantle=null
	footing=null
	woodland_walk=null
	model.free()
	model=null

func _clear(from: Vector2,to: Vector2) -> bool:
	var steps := maxi(1,ceili(from.distance_to(to)/.24))
	var previous := from
	for i in range(1,steps+1):
		var next := from.lerp(to,float(i)/steps)
		if g._blocked(previous,next,0.0,RADIUS): return false
		previous=next
	return true

func _find_spawn() -> void:
	var guest: Dictionary=g.data.meta.players.guest
	var home:=Vector2(guest.x,guest.z)
	for radius in [0.0,1.3,2.4,3.8,5.0]:
		for i in (1 if radius==0.0 else 12):
			var spot:=home+Vector2.from_angle(float(i)*TAU/12.0)*float(radius)
			if not g._blocked(spot,spot,0.0,RADIUS,"",false):
				at=spot
				return

func reset_trial_state() -> void:
	if not local_player: return
	hp=MAX_HP
	down_at=-1.0
	recover_at=-1.0
	rescue_since=-1.0
	hurt_at=-5.0
	down_pose=0.0
	wound_at=-5.0
	impact_at=-1.0
	next_swing=0.0
	pace=Vector2.ZERO
	_find_spawn()
	look=Vector2.UP
	gait=.18
	_pose(0.0,1.0)

func set_local(enabled: bool) -> void:
	if local_player==enabled: return
	local_player=enabled
	seat_revision+=1
	var pads:=Input.get_connected_joypads()
	local_pad_id=pads[0] if enabled and not pads.is_empty() else -1
	local_keys_armed=local_keys_armed and local_focus
	local_pad_armed=false
	local_axes=Vector2.ZERO
	local_strike=false
	local_pad_held=false
	local_pad_repair=false
	local_heading=look
	pace=Vector2.ZERO
	wound_at=-5.0
	impact_at=-1.0
	if enabled: _attach_player()
	else: _detach_player()
	g.events.append({"kind":"crewSeat","local":enabled})

func melee_reachable(from: Vector2, reach: float) -> bool:
	return local_player and hp>0 and g.now>=recover_at and g.siege.phase=="wave" and from.distance_squared_to(at)<=reach*reach and absf(g.ground(at)-g.ground(from))<=.85 and g.siege.projectile_clear(Vector3(from.x,g.ground(from)+.58*MAIN.ACTOR_SCALE,from.y),Vector3(at.x,g.ground(at)+.56*MAIN.ACTOR_SCALE,at.y),"","")

func hurt(amount: int, source: String) -> bool:
	if not local_player or hp<=0 or amount<=0 or g.now<recover_at or g.siege.phase!="wave": return false
	amount=g.siege.incoming_damage(source,"guest",amount)
	if amount==0: return true
	var before:=hp
	hp=maxi(0,hp-amount)
	g.show_damage(&"Viking/guest",Vector3(at.x,g.ground(at)+1.76*MAIN.ACTOR_SCALE,at.y),before-hp,DamageType.INCOMING)
	hurt_at=g.now
	g.events.append({"kind":"crewHit","source":source,"hp":hp,"at":at})
	if hp==0:
		g.build.crew_repair.stop(g)
		down_at=g.now
		rescue_since=-1.0
		local_strike=false
		impact_at=-1.0
		wound_at=-5.0
		pace=Vector2.ZERO
		g.events.append({"kind":"crewDown","source":source,"at":at})
		g._say(LANG.t("Игрок 2 упал! Подойди, чтобы поднять его"))
	return true

func _update_down() -> void:
	if not g.siege.phase in ["wave","prep"]: return
	var host: Vector2=g.position_xz
	var eligible: bool=g.hp>0 and g.air<.24 and absf(g.ground(host)-g.ground(at))<.45 and host.distance_to(at)<g.RESCUE_DISTANCE and _clear(host,at)
	if eligible:
		if rescue_since<0.0: rescue_since=g.now
	elif rescue_since>=0.0: rescue_since=-1.0
	var rescued: bool=rescue_since>=0.0 and g.now-rescue_since>=g.RESCUE_SECONDS
	if not rescued and g.now-down_at<10.0: return
	if not rescued: _find_spawn()
	hp=55
	down_at=-1.0
	rescue_since=-1.0
	recover_at=g.now+1.25
	g.events.append({"kind":"crewRevived","method":"hero" if rescued else "camp","hp":hp})
	g._say(LANG.t("Игрок 2 снова в строю"))

func local_input(raw: Vector2, attack: bool) -> void:
	if not local_player or hp<=0: return
	local_axes=Vector2.ZERO if not raw.is_finite() else raw.limit_length(1.0)
	local_strike=local_strike or attack

func set_local_focus(focused: bool) -> void:
	local_focus=focused
	local_keys_armed=false
	local_pad_armed=false
	local_axes=Vector2.ZERO
	local_strike=false
	local_pad_held=false
	local_pad_repair=false
	pace=Vector2.ZERO
	if local_player:
		impact_at=-1.0
		wound_at=-5.0

func _local_device_changed(device: int, connected: bool) -> void:
	if connected or not local_player or device!=local_pad_id: return
	set_local(false)
	g._say(LANG.t("Геймпад отключён · F2 — подключить второго игрока"))

func local_key(attack: bool) -> void:
	if not local_player or not local_focus or not local_keys_armed or hp<=0: return
	if attack: local_input(local_axes,true)
	else: _local_interact()

func _local_interact() -> void:
	if not g.build.blueprint_action(at,g.stock): g.build.crew_service_action()

func sample_local_input() -> void:
	if not local_player or not local_focus: return
	var right:=Input.is_physical_key_pressed(KEY_RIGHT)
	var left:=Input.is_physical_key_pressed(KEY_LEFT)
	var up:=Input.is_physical_key_pressed(KEY_UP)
	var down:=Input.is_physical_key_pressed(KEY_DOWN)
	var keys_busy:=right or left or up or down or Input.is_physical_key_pressed(KEY_PERIOD) or Input.is_physical_key_pressed(KEY_SLASH)
	var axes:=Vector2(float(right)-float(left),float(down)-float(up))
	var stick:=Vector2.ZERO
	var attack:=false
	var repair:=false
	if local_pad_id>=0:
		if not Input.get_connected_joypads().has(local_pad_id):
			_local_device_changed(local_pad_id,false)
			return
		stick=Vector2(Input.get_joy_axis(local_pad_id,JOY_AXIS_LEFT_X),Input.get_joy_axis(local_pad_id,JOY_AXIS_LEFT_Y))
		attack=Input.is_joy_button_pressed(local_pad_id,JOY_BUTTON_A)
		repair=Input.is_joy_button_pressed(local_pad_id,JOY_BUTTON_X)
	_sample_local_controls(axes,keys_busy,stick,attack,repair)

func _sample_local_controls(axes: Vector2, keys_busy: bool, stick: Vector2, attack: bool, repair: bool) -> void:
	if not local_player or not local_focus: return
	local_keys_armed=local_keys_armed or not keys_busy
	var wish:=axes if local_keys_armed else Vector2.ZERO
	var swing:=false
	if local_pad_id>=0:
		local_pad_armed=local_pad_armed or (stick.length()<=.23 and not attack and not repair)
		if local_pad_armed:
			if wish.is_zero_approx() and stick.length()>.23: wish=stick
			swing=attack and not local_pad_held
			if repair and not local_pad_repair and hp>0: _local_interact()
			if local_pad_repair and not repair: g.build.crew_repair.stop(g)
		local_pad_held=attack
		local_pad_repair=repair
	local_input(wish.rotated(-g.yaw),swing)

func _local_hit() -> void:
	var closest:=COVER_RANGE+.18
	var chosen := {}
	for foe in g.siege.enemies:
		if foe.hp<=0 or (foe.family=="flyer" and foe.lift>.74): continue
		var point: Vector2=foe.at
		var dist:=at.distance_to(point)
		if dist>closest or at.direction_to(point).dot(local_heading)<.50 or not g.siege._line_clear(at,point,"",.78): continue
		closest=dist
		chosen=foe
	if chosen.is_empty(): return
	var before: int=chosen.hp
	g.siege._damage(chosen,23*chosen.get("initial_units",1),at,true,&"",0,DamageType.STRIKE)
	g.events.append({"kind":"localVikingHit","target":chosen.id,"amount":before-int(chosen.hp),"at":chosen.at})

func _local_tick(dt: float) -> void:
	if local_axes.length_squared()>.027 and impact_at<0.0:
		look=local_axes.normalized()
	if local_strike:
		g.build.crew_repair.stop(g)
		local_strike=false
		if g.siege.phase=="wave" and g.now>=next_swing:
			local_heading=look
			wound_at=g.now
			impact_at=g.now+CONTACT
			next_swing=g.now+.54
			g.siege_audio.actor_cue("attack",at,"hero")
	if impact_at>=0.0 and g.now>=impact_at:
		impact_at=-1.0
		if g.siege.phase=="wave": _local_hit()
	var wish:=local_axes*(4.4 if impact_at>=0 else 6.10)
	if g.engineering: wish*=float(g.engineering.lab.hero_speed)
	pace=pace.lerp(wish,1.0-exp(-26.0*dt))
	var old:=at
	var desired: Vector2=g.hero_position(at+pace*dt)
	for step in [desired,g.hero_position(Vector2(desired.x,at.y)),g.hero_position(Vector2(at.x,desired.y))]:
		if not g._blocked(at,step,0.0,RADIUS):
			at=step
			break
	var speed:=at.distance_to(old)/maxf(dt,.001)
	var foot:=floori(gait/PI)
	gait+=speed*dt*4.8
	if speed>.7 and floori(gait/PI)!=foot: g.siege_audio.actors.planted(at)
	_pose(speed,dt)

func tick(dt: float) -> void:
	if not local_player: return
	if g.siege.phase=="lose":
		pace=Vector2.ZERO
		return
	if hp<=0:
		_update_down()
		_pose(0.0,dt)
		return
	_local_tick(dt)

func _pose(speed: float, dt: float) -> void:
	model.position=Vector3(at.x,g.ground(at),at.y)
	down_pose=lerpf(down_pose,1.0 if hp<=0 else 0.0,1.0-exp(-11.0*dt))
	model.rotation.z=down_pose*1.38+(1.0-down_pose)*.19*(1.0-smoothstep(0.0,.22,g.now-hurt_at))
	var age:float=g.now-wound_at
	var ready:bool=age<FINISH
	var interest:=look if ready or speed>.2 else Vector2.ZERO
	anim.update(g,at,look,interest,dt,1.0 if ready else 0.0,false,hp>0)
	if is_instance_valid(footing): footing.follow(g,parts,0.0,true)
	if hp<=0:
		woodland_walk.cancel(at,g.now)
		if is_instance_valid(mantle): mantle.follow(dt)
		return
	if ready or g.now-hurt_at<.32: _combat_pose(age,g.now-hurt_at)
	woodland_walk.apply(g,at,dt,g.now,not ready and g.now-hurt_at>.26 and
		at.distance_squared_to(g.position_xz)<WoodlandMotion.FAR)
	if is_instance_valid(mantle): mantle.follow(dt)

# A short cross-body chop. The blade reaches full extension on the same
# frame as _local_hit. The shoulder and off hand settle a little later.
func _combat_pose(age: float, hit_age: float) -> void:
	var wind:=smoothstep(0,.075,age)*(1.0-smoothstep(.087,CONTACT,age))
	var cut:=smoothstep(.082,CONTACT,age)*(1.0-smoothstep(CONTACT+.035,FINISH,age))
	var through:=smoothstep(CONTACT,CONTACT+.076,age)*(1.0-smoothstep(CONTACT+.093,FINISH,age))
	var flinch:=smoothstep(0,.054,hit_age)*(1.0-smoothstep(.08,.32,hit_age))
	if parts.has("HandR"):
		var hand:Node3D=parts.HandR[0]
		hand.position+=Vector3(-.12*wind+.28*through,.32*wind-.10*through,.46*cut-.26*wind)
		hand.rotation+=Vector3(.92*wind-1.26*cut,-.44*wind+.57*through,.28*wind-.32*cut)
	if parts.has("HandL"):
		var guard:Node3D=parts.HandL[0]
		guard.position+=Vector3(.12*cut,.14*wind+.17*flinch,.18*wind-.29*cut)
		guard.rotation.x+=.43*cut-.31*flinch
	var twist:=.39*wind-.42*cut-.14*through
	if parts.has("BodyPivot"):
		var body:Node3D=parts.BodyPivot[0]
		body.position+=Vector3(-.066*wind+.09*cut,-.09*through-.06*flinch,.14*cut-.12*flinch)
		body.rotation+=Vector3(-.10*wind+.24*cut-.19*flinch,twist,.14*wind-.11*cut)
	if parts.has("HeadPivot"):
		var head:Node3D=parts.HeadPivot[0]
		head.rotation+=Vector3(-.13*cut+.08*flinch,-.82*twist,-.13*wind+.084*cut)
