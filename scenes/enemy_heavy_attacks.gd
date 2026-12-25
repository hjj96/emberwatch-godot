extends Node3D
## Ground attacks lock their area before contact. The pose, marker and
## damage all use the same siege clock, including when a rune slows it.
const GUARDIAN = preload("res://scenes/runic_guardian.gd")
const SPIDER_WINDUP := .50
const SPIDER_RADIUS := 1.17
const SPIDER_REACH := 2.45
var battle: Node3D
var g: Node3D
var spider_ring: TorusMesh
var active := {}

func setup(live: Node3D, siege: Node3D) -> void:
	g=live
	battle=siege
	spider_ring=TorusMesh.new()
	spider_ring.inner_radius=SPIDER_RADIUS-.065
	spider_ring.outer_radius=SPIDER_RADIUS
	spider_ring.rings=32
	spider_ring.ring_segments=5
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=Color("#ffb169")
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	spider_ring.material=paint

func _ring(at: Vector2) -> MeshInstance3D:
	if DisplayServer.get_name()=="headless": return null
	var mark:=MeshInstance3D.new()
	mark.mesh=spider_ring
	mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.position=battle._world(at,.095)
	return mark

func update(foe: Dictionary, forward: Vector2) -> bool:
	var time: float=battle.elapsed
	if foe.has("heavy_order"):
		var order: Dictionary=foe.heavy_order
		if time>=order.contact:
			_finish(foe,order)
		return true
	if time<float(foe.get("heavy_recover",0.0)): return true
	if time<float(foe.next): return false
	var spider: bool=foe.family=="brute"
	var at: Vector2=foe.at
	var mark: Vector2=g.position_xz
	var kind := "hero"
	var panel := {}
	var reach:=SPIDER_REACH if spider else 2.22
	if g.hp<=0 or g.now<g.recover_at or g.air>.83 or at.distance_squared_to(mark)>reach*reach or not _clear(at,mark,g.air+.64):
		if at.length_squared()<2.13*2.13:
			kind="hearth"
			mark=Vector2.ZERO
		else:
			panel=battle._near_panel(foe,forward)
			if panel.is_empty(): return false
			kind="wall"
			mark=Vector2(panel.x,panel.z)
	var heading:=at.direction_to(mark)
	if heading.is_zero_approx(): heading=forward if not forward.is_zero_approx() else Vector2.DOWN
	var slam := not spider and int(foe.get("guardian_strikes",0))%2==1
	var duration := SPIDER_WINDUP if spider else GUARDIAN.SLAM_TIME if slam else GUARDIAN.CROSS_TIME
	var marker:=_ring(mark) if spider else null
	foe.heavy_order={"start":time,"contact":time+duration,"mark":mark,"target":kind,"panel":panel,
		"aim":heading,"marker":marker,"slam":slam}
	foe.heavy_aim=heading
	battle._trace_swing(foe,foe.heavy_order,"heavy_order")
	if not spider:
		foe.guardian_strikes=int(foe.get("guardian_strikes",0))+1
		foe.node.begin_raid_attack(slam)
	active[foe.id]=foe
	g.events.append({"kind":"spiderWindup" if spider else "guardianRaidWindup","source":foe.id,
		"at":mark,"origin":at,"target":kind,"contact":time+duration,"slam":slam})
	return true

func _clear(from: Vector2,to: Vector2,height: float) -> bool:
	return battle.projectile_clear(battle._world(from,.66),battle._world(to,height),"")

func _finish(foe: Dictionary, order: Dictionary) -> void:
	var time: float=battle.elapsed
	var spider: bool=foe.family=="brute"
	var reach := SPIDER_REACH if spider else GUARDIAN.SLAM_REACH if order.slam else GUARDIAN.CROSS_REACH
	var at: Vector2=foe.at
	var current: Vector2=g.position_xz
	var hit:=false
	var damage:=int(foe.stats.damage)
	if not spider and order.slam: damage+=5
	if spider and order.target=="hero":
		# A short lunge follows the telegraph; the normal collision query
		# stops its body at newly placed cover.
		battle._move(foe,at.move_toward(order.mark,.49))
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
				if at.length_squared()<=2.13*2.13:
					battle.fire=maxi(0,battle.fire-battle.incoming_damage(foe.id,"hearth",damage))
					g.events.append({"kind":"hearthHit","source":foe.id,"hp":battle.fire})
					hit=true
	if order.slam and DisplayServer.get_name()!="headless": g._chips(at,"stone")
	g.events.append({"kind":"spiderContact" if spider else "guardianRaidContact","source":foe.id,
		"target":order.target,"hit":hit,"slam":order.slam,"at":order.mark})

func _clear_order(foe: Dictionary) -> void:
	var order: Dictionary=foe.heavy_order
	if is_instance_valid(order.marker): order.marker.queue_free()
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

func spider_pose(foe: Dictionary) -> void:
	var order: Dictionary=foe.get("heavy_order",{})
	var time: float=battle.elapsed
	var draw:=0.0
	if not order.is_empty():
		draw=smoothstep(float(order.start),float(order.contact),time)
	else:
		var age := time-float(foe.strike)
		if age<.31: draw=-sin(PI*smoothstep(0,.31,age))
	if is_zero_approx(draw): return
	var node: Node3D=foe.node
	node.position.y+=draw*.19
	node.rotation.x=lerpf(node.rotation.x,-.44*signf(draw),absf(draw))
	for i in 8:
		var data: Array=foe.parts.get("Leg%d"%i,[])
		if data.is_empty(): continue
		var leg: Node3D=data[0]
		var side := signf(leg.position.x)
		leg.rotation.y+=side*.22*draw
		leg.rotation.z+=side*.45*draw*(1.0 if i%4<2 else -.65)
