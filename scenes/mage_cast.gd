extends Node3D
## Short, readable siege spell. The wall is chosen once; the spell never
## changes targets after release, and the marker follows the cast lifecycle.
const ARC := .38
const FLIGHT := .42
var g: Node3D
var siege: Node3D
var shots: Array[Dictionary]=[]
var reserved := {}
var ring: TorusMesh
var gem: SphereMesh

func setup(live: Node3D, raid: Node3D) -> void:
	g=live
	siege=raid
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=Color("#c583f9")
	ring=TorusMesh.new()
	ring.inner_radius=.63
	ring.outer_radius=.72
	ring.rings=18
	ring.ring_segments=6
	ring.material=paint
	var core:=paint.duplicate() as StandardMaterial3D
	core.albedo_color=Color("#f0c5ff")
	gem=SphereMesh.new()
	gem.radius=.14
	gem.height=.38
	gem.radial_segments=7
	gem.rings=4
	gem.material=core

func _mesh(form: Mesh, point: Vector3, size: float) -> MeshInstance3D:
	if DisplayServer.get_name()=="headless": return null
	var visual:=MeshInstance3D.new()
	visual.mesh=form
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visual.position=point
	visual.scale=Vector3.ONE*size
	return visual

func _target(foe: Dictionary) -> Dictionary:
	var origin: Vector2=foe.at
	var chosen := {}
	var best: float=siege.db.mage.reach
	for row in g.build.records.values():
		if row.hp<=0 or not g.build.is_panel(row.type) or g.build.is_passable(row) or reserved.has(row.id) or siege.throwers.reservations.has(row.id): continue
		var point:=Vector2(row.x,row.z)
		var distance:=origin.distance_to(point)
		if distance>=best or distance<=1.75: continue
		var start: Vector3=siege._world(origin+origin.direction_to(point)*.36,1.30)
		var end: Vector3=siege._world(point,.78)
		if not siege.projectile_clear(start,end,row.id,"",ARC): continue
		best=distance
		chosen={"wall":row,"from":start,"to":end}
	return chosen

func clear_order(foe: Dictionary) -> void:
	if foe.has("hex_order"):
		var order: Dictionary=foe.hex_order
		if is_instance_valid(order.mark): order.mark.queue_free()
		if is_instance_valid(order.orb): order.orb.queue_free()
		reserved.erase(order.wall.id)
		foe.erase("hex_order")
	foe.hex_target={}
	foe.hex_end=-1.0

func update(foe: Dictionary) -> bool:
	var now: float=siege.elapsed
	if foe.has("hex_order"):
		var order: Dictionary=foe.hex_order
		if order.wall.hp<=0 or g.build.is_passable(order.wall):
			clear_order(foe)
			foe.hex_next=now+1.0
			return true
		var beat:=clampf(inverse_lerp(float(order.start),float(foe.hex_end),now),0,1)
		if is_instance_valid(order.mark): order.mark.scale=Vector3.ONE*lerpf(1.48,.85,beat)
		if is_instance_valid(order.orb):
			order.orb.scale=Vector3.ONE*lerpf(.37,1.25,beat)
			order.orb.position=order.from+Vector3.UP*sin(PI*beat)*.26
		if now>=float(foe.hex_end):
			order.launch=now
			order.source=foe.id
			order.damage=foe.stats.damage if foe.has("bestiary") else siege.db.mage.damage
			order.last=order.from
			shots.append(order)
			foe.erase("hex_order")
			foe.hex_end=-1.0
			foe.hex_target={}
			foe.hex_next=now+float(siege.db.mage.rest)
			foe.strike=now
			foe.cast_release=now
			g.events.append({"kind":"hexLaunch","target":order.wall.id,"source":foe.id,"origin":foe.at})
		return true
	if now<float(foe.hex_next) or now<float(foe.get("hex_probe",0.0)): return false
	foe.hex_probe=now+.25
	var order:=_target(foe)
	if order.is_empty(): return false
	order.start=now
	order.mark=_mesh(ring,siege._world(Vector2(order.to.x,order.to.z),.14),1.48)
	order.orb=_mesh(gem,order.from,.37)
	foe.hex_order=order
	foe.hex_target=order.wall
	foe.hex_end=now+float(siege.db.mage.wind)
	reserved[order.wall.id]=foe.id
	g.events.append({"kind":"hexWindup","target":order.wall.id,"wave":siege.wave,"source":foe.id})
	return true

func tick() -> void:
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary=shots[i]
		var beat:=clampf((float(siege.elapsed)-float(shot.launch))/FLIGHT,0,1)
		var from: Vector3=shot.from
		var to: Vector3=shot.to
		var at:=from.lerp(to,beat)+Vector3.UP*sin(beat*PI)*ARC
		if is_instance_valid(shot.orb):
			shot.orb.position=at
			shot.orb.rotation.z+=.28
		var blocked: bool=not siege.projectile_clear(shot.last,at,shot.wall.id)
		if not blocked and beat<1.0:
			shot.last=at
			continue
		var hit: bool=not blocked and shot.wall.hp>0 and not g.build.is_passable(shot.wall)
		if hit:
			siege._structure_hit(shot.wall,{"id":shot.source},int(shot.damage))
			g.events.append({"kind":"hexHit","target":shot.wall.id,"wave":siege.wave})
		g.events.append({"kind":"hexImpact","source":shot.source,"target":shot.wall.id,"at":Vector2(at.x,at.z),"blocked":blocked,"hit":hit})
		var pulse:=_mesh(ring,at,.28)
		if is_instance_valid(pulse):
			var bloom:=create_tween()
			bloom.tween_property(pulse,"scale",Vector3(1.6,.38,1.6),.21).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			bloom.tween_callback(pulse.queue_free)
		_discard(shot)
		shots.remove_at(i)

func _discard(shot: Dictionary) -> void:
	for node in [shot.mark,shot.orb]:
		if is_instance_valid(node): node.queue_free()
	reserved.erase(shot.wall.id)

func reset() -> void:
	for foe in siege.enemies:
		if foe.has("hex_order"): clear_order(foe)
	for shot in shots: _discard(shot)
	shots.clear()
	reserved.clear()
