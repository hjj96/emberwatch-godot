extends Node3D
## Crest archers telegraph an aimed shot. After release the arrow owns its
## trajectory, so moving the hero, raising cover or killing the archer matter.
const WINDUP := .71
const RELOAD := 3.25
const RANGE := 9.5
const MAX_DRAWS := 2
const SPEED := 18.0
const DAMAGE := 12
var battle: Node3D
var g: Node3D
var draws := {}
var shots: Array[Dictionary] = []
var arrow: CylinderMesh
var sight: BoxMesh

func setup(live: Node3D, siege: Node3D) -> void:
	g=live
	battle=siege
	var steel := StandardMaterial3D.new()
	steel.albedo_color=Color("#ffce88")
	steel.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow=CylinderMesh.new()
	arrow.top_radius=.012
	arrow.bottom_radius=.036
	arrow.radial_segments=5
	arrow.height=.78
	arrow.material=steel
	var warning := StandardMaterial3D.new()
	warning.albedo_color=Color("#ffb169")
	warning.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	sight=BoxMesh.new()
	sight.material=warning
	sight.size=Vector3.ONE

func _mesh(form: Mesh) -> MeshInstance3D:
	if DisplayServer.get_name()=="headless": return null
	var visual := MeshInstance3D.new()
	visual.mesh=form
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	return visual

func aim(foe: Dictionary) -> Vector2:
	return foe.bow_aim

func update(foe: Dictionary) -> bool:
	var time: float=battle.elapsed
	if foe.has("bow_order"):
		var order: Dictionary=foe.bow_order
		if time>=order.contact:
			_release(foe,order)
		return true
	if time<float(foe.get("bow_ready",0.0)) or draws.size()>=MAX_DRAWS or shots.size()>=4: return false
	if g.hp<=0 or g.now<g.recover_at or foe.has("forest_edge"): return false
	var at: Vector2=foe.at
	var gap := at.distance_squared_to(g.position_xz)
	if gap<2.35*2.35 or gap>RANGE*RANGE: return false
	foe.bow_ready=time+.22
	var to: Vector2=g.position_xz
	var source: Vector3=battle._world(at+at.direction_to(to)*.39,1.19)
	var target: Vector3=battle._world(to,g.air+.96)
	if not battle.projectile_clear(source,target,""): return false
	var marker:=_mesh(sight)
	if is_instance_valid(marker):
		marker.position=(source+target)*.5
		marker.look_at(target)
		marker.scale=Vector3(.022,.022,source.distance_to(target))
	foe.bow_aim=at.direction_to(to)
	foe.bow_order={"start":time,"contact":time+WINDUP,"target":to,"aim":target,"from":source,"marker":marker}
	draws[foe.id]=foe
	g.events.append({"kind":"orcBowDraw","source":foe.id,"at":to})
	return true

func _release(foe: Dictionary, order: Dictionary) -> void:
	_clear_draw(foe)
	foe.bow_ready=battle.elapsed+RELOAD+.21*(int(foe.march_id)%3)
	foe.bow_release=battle.elapsed
	var visual:=_mesh(arrow)
	if is_instance_valid(visual): visual.position=order.from
	shots.append({"start":battle.elapsed,"from":order.from,"to":order.aim,"last":order.from,
		"duration":order.from.distance_to(order.aim)/SPEED,"source":foe.id,"visual":visual})
	g.events.append({"kind":"orcArrowLaunch","source":foe.id,"at":order.target,"origin":foe.at,"family":foe.family})

func _clear_draw(foe: Dictionary) -> void:
	if not foe.has("bow_order"): return
	var order: Dictionary=foe.bow_order
	if is_instance_valid(order.marker): order.marker.queue_free()
	draws.erase(foe.id)
	foe.erase("bow_order")

func interrupt(foe: Dictionary) -> void:
	if not foe.has("bow_order"): return
	_clear_draw(foe)
	foe.bow_ready=battle.elapsed+1.12
	g.events.append({"kind":"orcBowInterrupted","source":foe.id})

func pose(foe: Dictionary) -> void:
	if not foe.parts.has_all(["HandL","HandR"]): return
	var order: Dictionary=foe.get("bow_order",{})
	var time: float=battle.elapsed
	var lift := 0.0
	var draw := 0.0
	var flick := 0.0
	if not order.is_empty():
		var span:=float(order.contact)-float(order.start)
		var t:=(time-float(order.start))/maxf(.001,span)
		lift=smoothstep(.0,.44,t)
		draw=smoothstep(.23,.89,t)
	else:
		var age := time-float(foe.get("bow_release",-20.0))
		if age<.30:
			lift=1.0-smoothstep(.055,.30,age)
			draw=1.0-smoothstep(.10,.27,age)
			flick=smoothstep(0,.04,age)*(1.0-smoothstep(.058,.17,age))
	if lift<=0.0: return
	var bow: Node3D=foe.parts.HandL[0]
	var string_hand: Node3D=foe.parts.HandR[0]
	# PoseRoot faces local +Z, and the bow is slanted across the palm in
	# the imported rig. Raise it first, draw the string back to the cheek,
	# then let the fingers slip past the jaw as the arrow leaves.
	var align:=Basis.looking_at(Vector3(-.724,.257,-.506),Vector3.UP).inverse()
	bow.position=bow.position.lerp(Vector3(.34-.11*draw,1.26+.034*flick,.48+.21*draw),lift)
	bow.quaternion=bow.quaternion.slerp((Basis(Vector3.RIGHT,-.135*flick)*align).get_rotation_quaternion(),lift)
	string_hand.position=string_hand.position.lerp(Vector3(-.15-.21*draw-.14*flick,1.23+.082*draw,.50-.30*draw-.145*flick),lift)
	string_hand.rotation=string_hand.rotation.lerp(Vector3(-.44,.63,-.35*draw),lift)

func tick() -> void:
	var center: Vector3=battle._world(g.position_xz,g.air+.96)
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary=shots[i]
		var from: Vector3=shot.last
		var goal: Vector3=shot.to
		var u:=clampf((float(battle.elapsed)-float(shot.start))/maxf(.045,shot.duration),0,1)
		var to: Vector3=Vector3(shot.from).lerp(goal,u)
		var closest:=Geometry3D.get_closest_point_to_segment(center,from,to)
		var touches: bool=g.hp>0 and closest.distance_squared_to(center)<.43*.43
		var blocked: bool=not battle.projectile_clear(from,closest if touches else to,"")
		if blocked or touches or u>=1.0:
			var hit:=false
			if touches and not blocked:
				hit=g.hurt_hero(DAMAGE,shot.source)
			g.events.append({"kind":"orcArrowImpact","source":shot.source,"at":Vector2(to.x,to.z),"hit":hit,"blocked":blocked})
			if is_instance_valid(shot.visual): shot.visual.queue_free()
			shots.remove_at(i)
		else:
			if is_instance_valid(shot.visual):
				shot.visual.position=to
				var direction:=from.direction_to(to)
				if direction.length_squared()>.001:
					shot.visual.rotation=Vector3(PI*.5,atan2(direction.x,direction.z),0)
			shot.last=to

func reset() -> void:
	for foe in draws.values(): _clear_draw(foe)
	for shot in shots:
		if is_instance_valid(shot.visual): shot.visual.queue_free()
	shots.clear()
