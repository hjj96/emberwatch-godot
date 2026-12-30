extends Node3D
## Pooled streaks. Ballista damage and recoil happen at the actual bolt contact.
const COUNT := 56
const BOLT_SPEED := 32.0
# A low ballista needs a shallow arc to clear its own curtain wall. Short
# shots stay flat and the descending bolt still meets distant cover.
const RISE_PER_METRE := .11
const MAX_RISE := 1.35
const WIDTH := .060
var battle: Node3D
var g: Node3D
var streaks: MultiMesh
var bolts: Array[Dictionary]=[]
var serial := 0
var free_slots: Array[int] = []
var slots := 0
# Keyed by the actual scene instance; scripted lab units can share logical IDs.
var promised := {}
# Homing rounds and charged discharges share the same target budget as
# ordinary bolts. An area effect does not guarantee a hit and claims no HP.
var assigned := {}

func remaining(foe: Dictionary) -> int:
	if foe.hp <= 0: return 0
	var key: int = foe.node.get_instance_id()
	var damage:=int(promised.get(key,0))+int(assigned.get(key,0))
	return int(foe.hp)+int(foe.get("plate",0))-battle.tower_impact(foe,damage)

func covered(foe: Dictionary) -> bool:
	return remaining(foe)<=0

func claim(strike: Dictionary) -> void:
	var key: int = strike.target.node.get_instance_id()
	var amount := roundi(strike.damage * float(strike.get("damage_scale",1.0)))
	assigned[key] = int(assigned.get(key,0))+amount
	strike.claim_key = key
	strike.claim_amount = amount

func unclaim(strike: Dictionary) -> void:
	if not strike.has("claim_key"): return
	var key: int = strike.claim_key
	var left := int(assigned.get(key,0))-int(strike.claim_amount)
	if left>0: assigned[key] = left
	else: assigned.erase(key)
	strike.erase("claim_key")
	strike.erase("claim_amount")

func _release(shot: Dictionary) -> void:
	var left:=int(promised.get(shot.key,0))-int(shot.damage)
	if left>0: promised[shot.key]=left
	else: promised.erase(shot.key)

func setup(live: Node3D, siege: Node3D) -> void:
	g=live
	battle=siege
	if DisplayServer.get_name()=="headless": return
	streaks=MultiMesh.new()
	streaks.transform_format=MultiMesh.TRANSFORM_3D
	streaks.use_colors=true
	var mesh:=BoxMesh.new()
	mesh.size=Vector3.ONE
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo=true
	mesh.material=paint
	streaks.mesh=mesh
	streaks.instance_count=COUNT
	var batch:=MultiMeshInstance3D.new()
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh=streaks
	add_child(batch)
	for i in COUNT: _hide(i)

func _hide(slot: int) -> void:
	if streaks: streaks.set_instance_transform(slot,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))

func reset() -> void:
	for shot in bolts: _hide(shot.slot)
	bolts.clear()
	free_slots.clear()
	slots = 0
	promised.clear()
	assigned.clear()

func _reserve_slot() -> int:
	# A long-range bolt may still be flying when the same gun fires again.
	# Reuse only retired streaks. Growing the renderer cannot cancel a hit.
	if not free_slots.is_empty(): return free_slots.pop_back()
	var slot := slots
	slots += 1
	if streaks and slot >= streaks.instance_count:
		streaks.instance_count *= 2
		for i in range(slot,streaks.instance_count): _hide(i)
		for shot in bolts:
			_draw(shot.slot,shot.pos,shot.pos.move_toward(shot.goal,.12),shot.tone,shot.branch=="power",shot.projectile_scale)
	return slot

# The sight line must match the path as the bolt descends past cover.
func aim_point(foe: Dictionary, height := .93) -> Vector3:
	return battle._world(foe.at,float(foe.get("hit_height",height*battle.ThreatRoster.FIELD_SCALE))+float(foe.get("lift",0)))

static func bolt_arc(muzzle: Vector3, goal: Vector3) -> float:
	return minf(MAX_RISE,muzzle.distance_to(goal)*RISE_PER_METRE)

func launch(row: Dictionary, foe: Dictionary, muzzle: Vector3, damage: int) -> void:
	var from:=Vector2(row.x,row.z)
	var branch: String=row.get("branch","")
	var initial := aim_point(foe)
	var speed:=BOLT_SPEED*(1.12 if branch=="control" else .91 if branch=="power" else 1.0)
	var spin:=serial*37+int(foe.march_id)*13
	var style: StringName=&"side"
	if branch=="power" or posmod(spin,5)==0: style=&"rising"
	elif posmod(spin,4)==0: style=&"overhead"
	var tone:=Color("#ffe49e") if branch=="" else Color("#ff904a") if branch=="power" else Color("#83f3ff")
	var slot:=_reserve_slot()
	var scale_at_launch: float=g.build.upgrades.projectile_scale(row)
	serial+=1
	var key: int=foe.node.get_instance_id()
	var extra: String=row.get("forge_spares","")
	# Keep the normal timeout but allow bolts from extended-range towers to arrive.
	var lifetime:=maxf(1.0,muzzle.distance_to(initial)*1.3/speed)
	promised[key]=int(promised.get(key,0))+damage
	var next: Vector3=muzzle.move_toward(initial,0.12)
	bolts.append({"id":1,"revision":row.get("revision",0),"slot":slot,"key":key,"from":from,"pos":next,"line":next,"arc":bolt_arc(muzzle,initial),"goal":initial,"foe":foe,"rig":row.id,
		"mount":row.get("mount",""),"projectile_scale":scale_at_launch,"damage":damage,"extra":extra,"style":style,"tone":tone,
		"life":0.0,"lifetime":lifetime,"speed":speed,"branch":branch,"part":0 if branch=="power" else posmod(spin,3)})
	_draw(slot,muzzle,next,tone,branch=="power",scale_at_launch)
	g.battle_forge.combat.fx.standard_cast(muzzle,initial,"turret",branch)
	g.events.append({"kind":"arcadeBoltLaunch","source":row.id,"target":foe.id,"at":from,"branch":branch})
	if is_instance_valid(battle.tide_fx) and from.distance_squared_to(g.position_xz)<361.0:
		battle.tide_fx.pulse(muzzle,tone,.37,false)

func _draw(slot: int, from: Vector3, to: Vector3, color: Color, power: bool, factor: float) -> void:
	if not streaks or from.distance_squared_to(to)<.00001: return
	var aim:=from.direction_to(to)
	var tail:=to-aim*factor*(1.42 if power else 1.10)
	var axes:=Basis.looking_at(aim,Vector3.UP if absf(aim.y)<.96 else Vector3.RIGHT)
	var line_width:=WIDTH*factor*(1.36 if power else 1.0)
	streaks.set_instance_color(slot,color)
	streaks.set_instance_transform(slot,Transform3D(axes*Basis.from_scale(Vector3(line_width,line_width,to.distance_to(tail))),to.lerp(tail,.5)))

# A wider single-target round can clip neighbours on impact. Use the
# actual contact heights, so a bat cannot hit the ground column below it.
static func graze_radius(scale_factor: float, tower_id := 1) -> float:
	var gain:=scale_factor-1.0
	if gain<=.00001: return 0.0
	var radius:=.72+.78*gain
	# Heavy rounds and cocoons inherit some of the parent's splash.
	# Keep this local to adjacent bodies even at maximum shot size.
	if tower_id in [23,26,39]: return minf(1.8,radius*1.5)
	return radius

func graze(foe: Dictionary, factor: float, tower_id := 1) -> Array[Dictionary]:
	var contacts: Array[Dictionary]=[]
	var radius:=graze_radius(factor/g.build.upgrades.PROJECTILE_SCALE,tower_id)
	if radius<=0: return contacts
	var point:=aim_point(foe)
	for other: Dictionary in battle.enemies:
		if other.hp<=0 or is_same(foe,other): continue
		if foe.at.distance_squared_to(other.at)>radius*radius: continue
		var tip:=aim_point(other)
		if point.distance_squared_to(tip)<=radius*radius and battle.tower_clear(point,tip,""):
			contacts.append(other)
	return contacts

func tick(dt: float) -> void:
	for i in range(bolts.size()-1,-1,-1):
		var shot: Dictionary=bolts[i]
		var foe: Dictionary=shot.foe
		if foe.hp>0: shot.goal=aim_point(foe)
		var from: Vector3=shot.pos
		var goal: Vector3=shot.goal
		# Home along the original line at the original speed. Apply lift only
		# to the visible/colliding bolt, never to the next guidance step.
		shot.line = Vector3(shot.line).move_toward(goal,float(shot.speed)*dt)
		shot.life+=dt
		var travelled: float = shot.life*shot.speed+.12
		var remaining_distance: float = shot.line.distance_to(goal)
		var progress := travelled/(travelled+remaining_distance)
		var next: Vector3 = shot.line+Vector3.UP*float(shot.arc)*sin(PI*progress)
		var reaches := remaining_distance < .01
		var blocked: bool=battle.tower_blocked(from,next,shot.rig,shot.mount,shot)
		if blocked: next=shot.get("stopped_at",next)
		if blocked or reaches or shot.life>shot.lifetime:
			_hide(shot.slot)
			free_slots.append(shot.slot)
			_release(shot)
			bolts.remove_at(i)
			if not blocked and reaches and foe.hp>0:
				var nearby:=graze(foe,shot.projectile_scale)
				var dealt: int=battle.tower_hit(foe,shot.damage,shot.from,true,shot.style,shot.part)
				var count:=int(dealt>0)
				for other in nearby:
					if battle.tower_hit(other,roundi(shot.damage*.5),shot.from,false)>0: count+=1
					if g.arcade_horde: g.arcade_horde.targets.fired(other,shot.rig)
				if not shot.extra.is_empty() and g.battle_forge:
					g.battle_forge.bolt_contact(shot.extra,foe,shot.from,shot.damage)
				if g.arcade_horde: g.arcade_horde.record.hit(g,shot,foe.at,"hit",count)
				g.events.append({"kind":"arcadeBoltHit","source":shot.rig,"target":foe.id,"at":foe.at,
					"damage":dealt,"style":shot.style,"branch":shot.branch})
			if blocked or reaches:
				g.battle_forge.combat.fx.standard_hit(next,"turret",shot.branch,.48,blocked)
			if is_instance_valid(battle.tide_fx) and Vector2(next.x,next.z).distance_squared_to(g.position_xz)<529.0:
				battle.tide_fx.pulse(next,shot.tone,.88 if shot.branch=="power" else .62,shot.branch=="power")
			continue
		shot.direction=from.direction_to(next)
		shot.pos=next
		_draw(shot.slot,from,next,shot.tone,shot.branch=="power",shot.projectile_scale)
