extends Node3D
## One persistent brown-bearded Viking, with AI or local control.
const COVER_RANGE := 2.28
const WINDUP := .16
const AllyPose = preload("res://scenes/ally_performance.gd")
const DamageType = preload("res://scenes/damage_type.gd")
var anim:=AllyPose.new()
const WoodlandMotion = preload("res://scenes/woodland_motion.gd")
var woodland_walk:=WoodlandMotion.new()
const FINISH := .42
const RESET := 1.55
const PER_FOE := 2.75
const LEASH := 3.60
const POST_RANGE := 12.0
const POST_WALK := 14.0
const POST_SECONDS := 11.0
const RADIUS := .32
const PRESSURE_WINDOW := 2.4
const PRESSURE_SAMPLE := .28
const TURN_OFFSETS := [0.0,.54,-.54,.99,-.99,1.43,-1.43]
var g: Node3D
var model: Node3D
var marker: Label3D
var at := Vector2.ZERO
var pace := Vector2.ZERO
var look := Vector2.UP
var preferred_side := 1.0
var gait := .18
var parts := {}
var trail: Array[Vector2] = []
var order := {}
var mode := "follow"
var target := {}
var wound_at := -5.0
var impact_at := -1.0
var next_swing := 0.0
var planning_at := 0.0
var route: Array[Vector2] = []
var observed_breach := ""
var observed_flank := -1
var last_wave := 0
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
var pressure := {}
var next_pressure_probe := 0.0

func setup(live: Node3D, guest: Node3D) -> void:
	g=live
	model=guest
	Input.joy_connection_changed.connect(_local_device_changed)
	var spawn: Dictionary=g.data.meta.players.guest
	at=Vector2(spawn.x,spawn.z)
	preferred_side=1.0 if at.x>=g.position_xz.x else -1.0
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var joint: Node3D=model.find_child(key+"*",true,false)
		if joint: parts[key]=[joint,joint.position,joint.rotation]
	anim.setup(model,parts,19)
	woodland_walk.setup(model,parts,-2)
	if DisplayServer.get_name()!="headless":
		marker=Label3D.new()
		marker.text="◇"
		marker.font_size=32
		marker.outline_size=4
		marker.modulate=Color("#ffd28d")
		marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		marker.pixel_size=.007
		add_child(marker)
		marker.hide()
	_pose(0.0,0.0)

func _clear(from: Vector2,to: Vector2) -> bool:
	var steps := maxi(1,ceili(from.distance_to(to)/.24))
	var previous := from
	for i in range(1,steps+1):
		var next := from.lerp(to,float(i)/steps)
		if g._blocked(previous,next,0.0,RADIUS): return false
		previous=next
	return true

func _route(from: Vector2,to: Vector2,max_length: float) -> Array[Vector2]:
	var route_out: Array[Vector2] = []
	var d := from.distance_to(to)
	if d>max_length or g._blocked(to,to,0.0,RADIUS,"",false): return route_out
	if _clear(from,to):
		route_out.append(to)
		return route_out
	var lateral := from.direction_to(to).orthogonal()
	var best:=max_length+.001
	for shift in [1.50,-1.50,2.85,-2.85,4.35,-4.35]:
		var rail: Array[Vector2]=[]
		for t in [0.0,.25,.5,.75,1.0]: rail.append(from.lerp(to,t)+lateral*float(shift))
		for i in rail.size():
			if not _clear(from,rail[i]): continue
			for j in range(i,rail.size()):
				var length := from.distance_to(rail[i])+rail[i].distance_to(rail[j])+rail[j].distance_to(to)
				if length>=best or not _clear(rail[j],to): continue
				if i!=j and not _clear(rail[i],rail[j]): continue
				best=length
				route_out.clear()
				route_out.append(rail[i])
				if i!=j: route_out.append(rail[j])
				route_out.append(to)
		if best<d+2.0: break
	return route_out

func _reset_route() -> void:
	route.clear()
	planning_at=0.0

func guard(point: Vector2, automatic := false, gap := {}, front := -1, wall := "") -> bool:
	if local_player or g.siege.phase=="lose": return false
	if not automatic and g.position_xz.distance_to(point)>POST_RANGE+0.001: return false
	if at.distance_to(point)>POST_WALK: return false
	var path := _route(at,point,POST_WALK)
	if path.is_empty(): return false
	order={"point":point,"expires":g.now+POST_SECONDS,"wave":g.siege.wave,"gap":gap,"auto":automatic,"front":front,"wall":wall}
	route=path
	mode="moving"
	if marker:
		marker.position=Vector3(point.x,g.ground(point)+1.2,point.y)
		marker.show()
	g.events.append({"kind":"crewPost","auto":automatic,"x":point.x,"z":point.y,"breach":gap.get("id",""),"front":front,"wall":wall})
	if not automatic: g._say("Напарник прикроет эту точку")
	return true

func release() -> void:
	order.clear()
	_reset_route()
	mode="follow"
	if marker: marker.hide()

func reset_trial_state() -> void:
	hp=MAX_HP
	down_at=-1.0
	recover_at=-1.0
	rescue_since=-1.0
	hurt_at=-5.0
	down_pose=0.0
	release()
	target={}
	wound_at=-5.0
	impact_at=-1.0
	next_swing=0.0
	pace=Vector2.ZERO
	trail.clear()
	observed_breach=""
	observed_flank=-1
	pressure.clear()
	next_pressure_probe=0.0
	var guest: Dictionary=g.data.meta.players.guest
	var home:=Vector2(guest.x,guest.z)
	var found:=false
	for radius in [0.0,1.3,2.4,3.8]:
		for i in (1 if radius==0.0 else 8):
			var spot:=home+Vector2.from_angle(float(i)*TAU/8.0)*float(radius)
			if not g._blocked(spot,spot,0.0,RADIUS,"",false):
				at=spot
				found=true
				break
		if found: break
	look=Vector2.UP
	gait=.18
	_pose(0.0,1.0)

func _closed_gap(gap: Dictionary) -> bool:
	if gap.is_empty(): return false
	for row in g.build.records.values():
		if row.id!=gap.id and row.hp>0 and g.build.is_panel(row.type) and absf(float(row.yaw)-float(gap.yaw))<.1:
			if Vector2(row.x,row.z).distance_squared_to(gap.at)<.04: return true
	return false

func _auto_breach() -> void:
	if not order.is_empty() and not order.auto: return
	var gap: Dictionary=g.siege.latest_breach
	if gap.is_empty() or gap.id==observed_breach or g.now-float(gap.time)>4.4: return
	if g.position_xz.distance_to(gap.at)<5.4 or _closed_gap(gap): return
	observed_breach=gap.id
	var inward: Vector2=gap.at.direction_to(Vector2.ZERO)
	if inward==Vector2.ZERO: return
	var point: Vector2=gap.at+inward*1.65
	guard(point,true,gap)

func _auto_flank() -> void:
	if not order.is_empty() and order.get("wall","")=="": return
	var signal_row: Dictionary=g.siege.flank_order
	if signal_row.is_empty() or g.now-float(signal_row.time)>3.4: return
	var portal := int(signal_row.portal)
	if portal==observed_flank: return
	observed_flank=portal
	var p: Dictionary=g.data.meta.portals[portal]
	var side := Vector2(p.x,p.z).normalized()
	var goal := side*4.8
	if g.position_xz.distance_to(goal)<4.0: return
	for slide in [0.0,1.3,-1.3]:
		var point := goal+side.orthogonal()*float(slide)
		if guard(point,true,{},portal): return

func note_wall_contact(row: Dictionary, foe: Dictionary) -> void:
	# A front is under pressure only when multiple live ground attackers
	# actually reach and strike its panel; an isolated projectile is not a rush.
	if g.siege.phase!="wave" or g.creator or row.type not in ["wall","fence"] or row.hp<=0 or not foe.has("at") or foe.family=="flyer": return
	var center:=Vector2(row.x,row.z)
	if center.length_squared()>16.0*16.0: return
	var attacker: Vector2=foe.at
	if attacker.length_squared()<=center.length_squared(): return
	if not pressure.has(row.id): pressure[row.id]={}
	pressure[row.id][foe.id]=g.now

func _pressure_posts() -> void:
	if g.now<next_pressure_probe: return
	next_pressure_probe=g.now+PRESSURE_SAMPLE
	var choices: Array[Dictionary]=[]
	var covered: String=order.get("wall","")
	var found_cover:=false
	for key in pressure.keys():
		var row: Dictionary=g.build.records.get(key,{})
		if row.is_empty() or row.hp<=0 or g.build.is_passable(row):
			pressure.erase(key)
			continue
		var strikes: Dictionary=pressure[key]
		for source in strikes.keys():
			if g.now-float(strikes[source])>PRESSURE_WINDOW: strikes.erase(source)
		if strikes.is_empty():
			pressure.erase(key)
			continue
		var center:=Vector2(row.x,row.z)
		var enough:=strikes.size()>=(1 if covered==key else 2)
		if not enough or center.distance_to(g.position_xz)<5.4: continue
		if covered==key: found_cover=true
		var score:=float(strikes.size())*2.7+2.4*(1.0-float(row.hp)/float(row.max_hp))-center.distance_to(at)*.15
		choices.append({"center":center,"score":score,"wall":key})
	if covered!="" and not found_cover: release()
	if not order.is_empty(): return
	choices.sort_custom(func(a,b): return a.score>b.score)
	for choice in choices:
		var center: Vector2=choice.center
		var inward:=center.direction_to(Vector2.ZERO)
		if inward.is_zero_approx(): continue
		for slide in [0.0,1.3,-1.3]:
			var point:=center+inward*1.72+inward.orthogonal()*float(slide)
			if guard(point,true,{},-1,choice.wall): return

func _fallback(attempt: Vector2, lower_bound: float) -> Vector2:
	if attempt.is_zero_approx(): return Vector2.ZERO
	var hero: Vector2=g.position_xz
	for theta in TURN_OFFSETS:
		var steer := attempt.rotated(float(theta))
		var next := at+steer*.74
		if next.distance_to(hero)<lower_bound and next.distance_to(hero)<at.distance_to(hero): continue
		if _clear(at,next): return steer
	return Vector2.ZERO

func _follow() -> Vector2:
	var host: Vector2=g.position_xz
	var speed: float=g.pace.length()
	var distance := at.distance_to(host)
	if g.air<.02 and (trail.is_empty() or trail.back().distance_to(host)>=.82):
		trail.append(host)
		if trail.size()>32: trail.pop_front()
	if distance<2.10 or (distance<3.65 and speed<.4): return Vector2.ZERO
	var ahead: Vector2=g.pace.normalized() if speed>.55 else Vector2.UP.rotated(-g.yaw)
	var aim := host-ahead*2.7-ahead.orthogonal()*preferred_side*1.35
	if at.distance_to(aim)>=7.0 or not _clear(at,aim):
		for i in range(trail.size()-1,-1,-1):
			var mark := trail[i]
			if mark.distance_to(host)>1.65 and at.distance_to(mark)>.72 and at.distance_to(mark)<8 and _clear(at,mark):
				aim=mark
				break
		if distance>5 and distance<9 and _clear(at,host): aim=host
	var n := at.distance_to(aim)
	if n<.54: return Vector2.ZERO
	var factor := 1.0 if distance>5.4 else clampf((n-.4)*.36,.2,.86)
	return _fallback(at.direction_to(aim),1.86)*factor*(6.55 if distance>6.1 else 4.65)

func _claim(foe: Dictionary) -> bool:
	if g.contact_at<0 or absf(g.now-g.last_attack)>.40: return false
	var delta: Vector2=foe.at-g.position_xz
	return delta.length_squared()<3.35*3.35 and delta.normalized().dot(Vector2.UP.rotated(-g.hero_motion.strike_yaw))>.68

func _damage_limit(foe: Dictionary) -> int:
	# The first expedition teaches players to return to the fire. A nearby
	# companion may also finish a lone raider who slipped through.
	if g.journey and foe.family in ["runner","orc"] and Vector2(foe.at).length_squared()<=4.0*4.0:
		return int(foe.hp)
	return int(foe.hp)-1

func _opportunity() -> Dictionary:
	var choice := {}
	var best := INF
	var post: Vector2=order.get("point",at)
	for foe in g.siege.enemies:
		if foe.hp<=1 and _damage_limit(foe)<=0: continue
		if foe.family=="flyer" or foe.stun>0 or _claim(foe): continue
		if float(foe.get("crew_hit_at",-8))+PER_FOE>g.now: continue
		var point: Vector2=foe.at
		var gap := at.distance_to(point)
		var hero: float=point.distance_to(g.position_xz)
		var hearth := point.length()
		var posted := not order.is_empty()
		if gap>(4.5 if posted else 6.25): continue
		if posted and post.distance_to(point)>LEASH: continue
		if not posted and hero>4.0 and hearth>5.3: continue
		if not g.siege._line_clear(at,point,"",.78): continue
		var strike: bool=absf(float(g.siege.elapsed)-float(foe.strike))<.36
		var score := gap+.31*minf(hearth,hero)-(2.4 if strike else 0.0)+(post.distance_to(point)*.36 if posted else 0.0)
		if score<best:
			best=score
			choice=foe
	return choice

func _strike_contact() -> void:
	var foe := target
	target={}
	if foe.is_empty() or _claim(foe) or not g.siege.enemies.has(foe): return
	var limit:=_damage_limit(foe)
	if limit<=0: return
	if at.distance_to(foe.at)>COVER_RANGE+.11: return
	if not g.siege._line_clear(at,foe.at,"",.78): return
	var before: int=foe.hp
	var hit := mini(limit,5 if foe.family=="champion" else 10)
	g.siege._damage(foe,hit,at)
	foe.crew_hit_at=g.now
	foe.next=maxf(float(foe.next),float(g.siege.elapsed)+.40)
	var shoved := false
	if foe.hp>0 and foe.type in ["runner","orc"]:
		var old: Vector2=foe.at
		var dest := old+at.direction_to(old)*.62
		if not g._blocked(old,dest,0.0,float(foe.stats.radius)) and _clear(old,dest):
			foe.at=dest
			shoved=true
	foe.push=Vector2.ZERO
	foe.stun=maxf(.34 if shoved else .24,float(foe.stun))
	g.events.append({"kind":"crewCover","target":foe.id,"before":before,"after":foe.hp,"shove":shoved})

func _to_post() -> Vector2:
	var point: Vector2=order.point
	while not route.is_empty() and at.distance_to(route.front())<.38: route.pop_front()
	if at.distance_to(point)<.44:
		mode="holding"
		return Vector2.ZERO
	if route.is_empty() or not _clear(at,route.front()):
		if g.now>=planning_at:
			route=_route(at,point,POST_WALK)
			planning_at=g.now+.55
		if route.is_empty(): return Vector2.ZERO
	mode="moving"
	return _fallback(at.direction_to(route.front()),1.38)*4.85

func set_local(enabled: bool) -> void:
	if local_player==enabled: return
	local_player=enabled
	seat_revision+=1
	release()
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
	target={}
	wound_at=-5.0
	impact_at=-1.0
	trail.clear()
	g.events.append({"kind":"crewSeat","local":enabled})

func melee_reachable(from: Vector2, reach: float) -> bool:
	return local_player and hp>0 and g.now>=recover_at and not g.creator and g.siege.phase=="wave" and from.distance_squared_to(at)<=reach*reach and absf(g.ground(at)-g.ground(from))<=.85 and g.siege.projectile_clear(Vector3(from.x,g.ground(from)+.58,from.y),Vector3(at.x,g.ground(at)+.56,at.y),"","")

func hurt(amount: int, source: String) -> bool:
	if not local_player or hp<=0 or amount<=0 or g.now<recover_at or g.creator or g.siege.phase!="wave": return false
	amount=g.siege.incoming_damage(source,"guest",amount)
	if amount==0: return true
	var before:=hp
	hp=maxi(0,hp-amount)
	g.show_damage(&"Viking/guest",Vector3(at.x,g.ground(at)+1.76,at.y),before-hp,DamageType.INCOMING)
	hurt_at=g.now
	g.events.append({"kind":"crewHit","source":source,"hp":hp})
	if hp==0:
		down_at=g.now
		rescue_since=-1.0
		local_strike=false
		impact_at=-1.0
		wound_at=-5.0
		pace=Vector2.ZERO
		g.events.append({"kind":"crewDown","source":source})
		g._say("Напарник упал! Подойди, чтобы поднять его")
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
	if not rescued:
		var spawn: Dictionary=g.data.meta.players.guest
		var point:=Vector2(spawn.x,spawn.z)
		for offset in [Vector2.ZERO,Vector2(1.3,0),Vector2(-1.3,0),Vector2(0,1.3)]:
			var spot: Vector2=point+offset
			if not g._blocked(spot,spot,0.0,RADIUS,"",false):
				at=spot
				break
	hp=55
	down_at=-1.0
	rescue_since=-1.0
	recover_at=g.now+1.25
	g.events.append({"kind":"crewRevived","method":"hero" if rescued else "camp","hp":hp})
	g._say("Напарник снова в строю")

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
	g._say("Геймпад отключён. Напарника ведёт бот · F2 — вернуть управление")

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
	g.siege._damage(chosen,23,at,true,&"",0,DamageType.STRIKE)
	g.events.append({"kind":"localVikingHit","target":chosen.id,"amount":before-int(chosen.hp)})

func _local_tick(dt: float) -> void:
	mode="local"
	if local_axes.length_squared()>.027 and impact_at<0.0:
		look=local_axes.normalized()
	if local_strike:
		local_strike=false
		if g.siege.phase=="wave" and g.now>=next_swing:
			local_heading=look
			wound_at=g.now
			impact_at=g.now+.15
			next_swing=g.now+.54
	if impact_at>=0.0 and g.now>=impact_at:
		impact_at=-1.0
		if g.siege.phase=="wave": _local_hit()
	var wish:=local_axes*(4.4 if impact_at>=0 else 6.10)
	pace=pace.lerp(wish,1.0-exp(-26.0*dt))
	var old:=at
	var limit:=float(g.data.meta.limit)
	var desired: Vector2=(at+pace*dt).clamp(Vector2.ONE*-limit,Vector2.ONE*limit)
	for step in [desired,Vector2(desired.x,at.y),Vector2(at.x,desired.y)]:
		if not g._blocked(at,step,0.0,RADIUS):
			at=step
			break
	var speed:=at.distance_to(old)/maxf(dt,.001)
	gait+=speed*dt*4.8
	_pose(speed,dt)

func tick(dt: float) -> void:
	if g.siege.phase=="lose":
		pace=Vector2.ZERO
		return
	if hp<=0:
		_update_down()
		_pose(0.0,dt)
		return
	if local_player:
		_local_tick(dt)
		return
	if last_wave!=int(g.siege.wave):
		last_wave=int(g.siege.wave)
		observed_breach=""
		observed_flank=-1
		pressure.clear()
		next_pressure_probe=0.0
	if not order.is_empty() and (g.now>order.expires or order.wave!=g.siege.wave or _closed_gap(order.gap)): release()
	if (g.hp<=0 or g.siege.phase!="wave" and order.get("wall","")!="") and not order.is_empty(): release()
	if g.siege.phase=="wave" and g.hp>0:
		_auto_breach()
		_auto_flank()
		_pressure_posts()
	if impact_at>=0.0 and g.now>=impact_at:
		impact_at=-1.0
		_strike_contact()
	var wish := Vector2.ZERO
	var look_target := Vector2.ZERO
	var ready: bool=g.siege.phase=="wave" and g.now-wound_at>=FINISH
	var threat := _opportunity() if ready and g.hp>0 else {}
	if not threat.is_empty():
		look_target=at.direction_to(threat.at)
		if at.distance_to(threat.at)<=COVER_RANGE:
			if g.now>=next_swing:
				target=threat
				wound_at=g.now
				impact_at=g.now+WINDUP
				next_swing=g.now+RESET
				g.events.append({"kind":"crewWindup","target":threat.id})
		else: wish=_fallback(look_target,1.38)*3.95
		mode="cover"
	elif g.now-wound_at<FINISH:
		look_target=look
	elif g.hp<=0 and g.air<.24 and at.distance_to(g.position_xz)<g.RESCUE_DISTANCE and _clear(at,g.position_xz):
		mode="rescue"
		look_target=at.direction_to(g.position_xz)
	elif not order.is_empty(): wish=_to_post()
	else:
		mode="follow"
		wish=_follow()
	if not look_target.is_zero_approx(): look=look_target
	elif wish.length_squared()>.3: look=wish.normalized()
	pace=pace.lerp(wish,1.0-exp(-(13.0 if wish.length_squared()>.1 else 24.0)*dt))
	var old := at
	var delta := pace*dt
	if not g._blocked(at,at+delta,0.0,RADIUS): at+=delta
	else:
		for slide in [Vector2(delta.x,0),Vector2(0,delta.y)]:
			if slide.length_squared()>.000001 and not g._blocked(at,at+slide,0.0,RADIUS):
				at+=slide
				break
	var travelled := at.distance_to(old)
	gait+=travelled*4.8
	_pose(travelled/maxf(dt,.001),dt)

func _pose(speed: float, dt: float) -> void:
	model.position=Vector3(at.x,g.ground(at),at.y)
	down_pose=lerpf(down_pose,1.0 if hp<=0 else 0.0,1.0-exp(-11.0*dt))
	model.rotation.z=down_pose*1.38+(1.0-down_pose)*.19*(1.0-smoothstep(0.0,.22,g.now-hurt_at))
	var run:=clampf(speed/3.6,0.0,1.0)
	var guard:float=g.fort_test.tide_alert*(1.0-run)*(0.0 if g.now-wound_at<FINISH or hp<=0 else 1.0) if g.fort_test and g.fort_test.orc_tide else 0.0
	var breath:=sin(g.now*5.35+1.6)
	var age:float=g.now-wound_at
	var wind:=sin(clampf(age/WINDUP,0,1)*PI*.5)*(1.0-smoothstep(WINDUP,WINDUP+.11,age))
	var cut:=sin(clampf((age-WINDUP)/(FINISH-WINDUP),0,1)*PI)
	var ready:bool=age<FINISH or mode in ["cover","holding","rescue"]
	var interest:=look if ready or local_player and speed>.2 else at.direction_to(g.position_xz) if speed<.6 and mode=="follow" else Vector2.ZERO
	anim.update(g,at,look,interest,dt,maxf(guard,1.0 if age<FINISH else .49 if ready else .0),false,hp>0)
	if hp<=0:
		woodland_walk.cancel(at,g.now)
		return
	if parts.has("HandR"):
		var hand:Node3D=parts.HandR[0]
		hand.rotation.x+=.87*wind-1.10*cut+guard*(.38+.09*breath)
		hand.rotation.z-=guard*.25
		hand.position.y+=.21*wind
		hand.position.z+=.51*cut
	if parts.has("BodyPivot"):
		var body:Node3D=parts.BodyPivot[0]
		body.rotation.y+=.29*wind-.38*cut-guard*.25
		body.rotation.z+=guard*.115
		body.rotation.x+=guard*(.11+breath*.039)
		body.position.y-=guard*.075
	if parts.has("HeadPivot"):
		var head:Node3D=parts.HeadPivot[0]
		head.rotation.x-=guard*.09

	woodland_walk.apply(g,at,dt,g.now,not ready and g.now-hurt_at>.26 and guard<.04 and
		at.distance_squared_to(g.position_xz)<WoodlandMotion.FAR)

func label() -> String:
	if hp<=0: return "Напарник упал · Подойди, чтобы поднять"
	if local_player: return "Викинг 2: ❤ %d/%d · Стрелки / стик · . / A — удар · F2 — бот" % [hp,MAX_HP]+g.build.crew_service_hint()
	if mode=="rescue": return "Напарник: поднимает тебя"
	if order.get("wall","")!="":
		return "Напарник: прикрывает стену" if mode=="holding" else "Напарник: идёт к стене под натиском"
	match mode:
		"cover": return "Напарник: перехватывает"
		"holding": return "Напарник: держит позицию"
		"moving": return "Напарник: идёт прикрывать"
		_: return "Напарник: рядом · B назначить точку"
