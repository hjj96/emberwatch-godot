extends Node3D
## Two fictional siege rigs. A payload resolves at its visible endpoint,
## not when the machine starts rotating. Flight and cover share one path.
const ForgeMotion = preload("res://scenes/forge_motion.gd")
const COMBOS = preload("res://scenes/forge_combos.gd")
const STARTERS = preload("res://scenes/forge_balance.gd").STARTERS
# Keep pairs in the catapult's sights across the wider marching interval.
# This tolerance affects tracking only. The blast still uses its full profile.
const CLUSTER_FRACTION := .76 * preload("res://scenes/infantry.gd").SPACING
const CONFIG := {
	"catapult":{"min":4.7,"range":STARTERS.catapult.base.max,"radius":STARTERS.catapult.base.radius,"cycle":3.85,"flight":.72,"arc":2.86},
	"cannon":{"min":.85,"range":STARTERS.cannon.base.range,"radius":STARTERS.cannon.base.radius,"cycle":3.25,"flight":.34,"arc":0.0}}
var battle: Node3D
var g: Node3D
var in_flight: Array=[]

func setup(s: Node3D,game: Node3D) -> void:
	battle=s
	g=game

func _cluster_radius(row: Dictionary) -> float:
	var branch: Dictionary=g.build.upgrades.profile(row.type,row.get("branch",""))
	return (float(branch.radius)+.32*String(row.get("forge_spares","")).count("K"))*CLUSTER_FRACTION*g.build.upgrades.run_multiplier(row,"size")

func closest_target(row: Dictionary) -> Dictionary:
	var from := Vector2(row.x,row.z)
	var profile: Dictionary=CONFIG[row.type]
	var reach: float=g.build.upgrades.firing_range(row,profile.range)
	var area: bool=row.type=="catapult"
	var points: Array[Vector2]=[]
	var squads: Array[Vector2]=[]
	# A flyer is a single moving target, never a point in the ground cluster.
	# Keep the closest clear air shot as a fallback for both ranking paths.
	var air_shot := {}
	var air_gap := INF
	var ground_gap := INF
	var close := false
	row.idle_reason=""
	for foe in battle.enemies:
		if foe.hp<=0: continue
		var point: Vector2=foe.at
		var gap := point.distance_to(from)
		if gap<float(profile.min):
			close=true
			continue
		if gap>reach: continue
		if foe.family=="flyer":
			if gap>=air_gap or battle.arcade_volley.covered(foe): continue
			var candidate := plan(row,point,foe)
			if battle.tower_clear(candidate.src,candidate.dst,row.id,row.get("mount",""),profile.arc,true):
				air_shot=candidate
				air_gap=gap
			continue
		ground_gap=minf(ground_gap,gap)
		points.append(point)
		if area and foe.get("units",1)>=2: squads.append(point)
	if points.is_empty() or air_gap<=ground_gap:
		if air_shot.is_empty(): row.idle_reason="Слишком близко" if close else "Нет цели в зоне"
		return air_shot
	# A whole infantry squad contributes one point. Prefer a clear cluster,
	# then try a single formation that still has at least two fighters.
	if air_shot.is_empty(): row.idle_reason="Жду группу" if area else "Линия огня закрыта"
	var best := _ground_target(row,points,area)
	if best.is_empty() and not squads.is_empty():
		best=_ground_target(row,squads,false)
		if not best.is_empty(): best.squad=true
	if not best.is_empty() or not air_shot.is_empty(): row.idle_reason=""
	return air_shot if best.is_empty() or air_gap<from.distance_to(best.aim) else best

func _ground_target(row: Dictionary,points: Array[Vector2],area: bool) -> Dictionary:
	if area and points.size()<2: return {}
	var from := Vector2(row.x,row.z)
	var profile: Dictionary=CONFIG[row.type]
	var radius_squared:=pow(_cluster_radius(row),2) if area else 0.0
	if battle.horde_kernel:
		var ranked: PackedVector2Array=battle.horde_kernel.ranked_aims(PackedVector2Array(points),from,profile.min,radius_squared,area)
		for aim in ranked:
			var shot := plan(row,aim)
			if battle.tower_clear(shot.src,shot.dst,row.id,row.get("mount",""),profile.arc,true):
				return shot
			row.idle_reason="Линия огня закрыта"
		return {}
	var best := {}
	var score := -INF
	for point in points:
		var aim := point
		var weight := -point.distance_to(from)
		if area:
			var count := 0
			aim=Vector2.ZERO
			for candidate in points:
				if candidate.distance_squared_to(point)>radius_squared: continue
				count+=1
				aim+=candidate
			if count<2: continue
			aim/=float(count)
			if aim.distance_to(from)<float(profile.min): continue
			weight=count-aim.distance_to(from)*.006
		if weight<=score: continue
		var shot := plan(row,aim)
		if not battle.tower_clear(shot.src,shot.dst,row.id,row.get("mount",""),profile.arc,true):
			row.idle_reason="Линия огня закрыта"
			continue
		score=weight
		best=shot
	return best

func plan(row: Dictionary,aim: Vector2,flyer := {}) -> Dictionary:
	var src := ForgeMotion.muzzle(row,aim-Vector2(row.x,row.z))
	var dst: Vector3=battle.arcade_volley.aim_point(flyer) if not flyer.is_empty() else battle._world(aim,.21 if row.type=="catapult" else .55)
	var duration := .72 if row.type=="catapult" else clampf(.095+src.distance_to(dst)*.022,.18,.42)
	var shot := {"src":src,"dst":dst,"aim":aim,"duration":duration,"type":row.type,"rig":row.id,"branch":row.get("branch","")}
	if not flyer.is_empty(): shot.flyer=flyer
	return shot

func launch(row: Dictionary,shot: Dictionary) -> void:
	var muzzle := ForgeMotion.fire(row,shot.aim-Vector2(row.x,row.z),battle.elapsed,_cycle(row))
	if not muzzle.is_finite(): return
	if not g.arcade_horde: row.ammo-=1
	row.last_shot=battle.elapsed
	row.erase("heavy_tracking")
	shot.extra=row.get("forge_spares","")
	shot.revision=row.get("revision",0)
	shot.id=2 if row.type=="catapult" else 3
	shot.damage_scale=g.build.upgrades.damage_multiplier(row)
	shot.projectile_scale=g.build.upgrades.projectile_scale(row)
	shot.area_scale=g.build.upgrades.run_multiplier(row,"size")
	shot.src=muzzle
	shot.start=battle.elapsed
	shot.last=shot.src
	shot.mount=row.get("mount","")
	in_flight.append(shot)
	g.events.append({"kind":"artilleryLaunch","item":row.type,"source":row.id,"at":Vector2(row.x,row.z),
		"origin_y":shot.src.y,"target":shot.aim,"ammo":row.ammo,"branch":shot.branch})
	g.battle_forge.combat.fx.standard_cast(shot.src,shot.dst,shot.type,shot.branch)

func impact(shot: Dictionary,p: Vector3,covered: bool) -> void:
	var count := 0
	var contacts := 0
	var at := Vector2(p.x,p.z)
	var branch: Dictionary=g.build.upgrades.profile(shot.type,shot.get("branch",""))
	var extra: String=shot.get("extra","")
	var damage_scale:=float(shot.get("damage_scale",1.0))
	var radius: float=(branch.radius+.32*extra.count("K"))*shot.get("area_scale",1.0)
	var primary: Dictionary={}
	var best := INF
	var primary_damage := 0
	if not covered:
		for foe in battle.enemies:
			if foe.hp<=0: continue
			var distance := at.distance_to(foe.at)
			if distance>radius: continue
			var contact: Vector3=battle.arcade_volley.aim_point(foe,.65)
			if foe.family=="flyer" or shot.has("flyer"):
				distance=p.distance_to(contact)
				if distance>radius: continue
			if not battle.tower_clear(p,contact,shot.rig,shot.get("mount","")): continue
			var weight := 1.0-distance/radius
			var is_catapult: bool=shot.type=="catapult"
			var slow: float=branch.get("slow",0)
			var shock: float=branch.get("shock",0)
			var damage := roundi(float(branch.base)+float(branch.impact)*weight) if is_catapult else int(branch.damage)
			if is_catapult: damage = g.build.upgrades.starter_impact(foe,damage)
			damage=roundi((damage+7*extra.count("P"))*damage_scale)
			if not extra.is_empty() and distance<best:
				best=distance
				primary=foe
				primary_damage=damage
			var arcade_arc: StringName=&""
			if g.arcade_horde and slow<=0 and shock<=0 and weight>.28 and foe.family!="champion":
				arcade_arc=[&"rising", &"side", &"overhead"][posmod(int(foe.march_id)*5+count,3)]
			if not is_catapult:
				damage=COMBOS.shatter(g.battle_forge.combat,foe,shot.rig,damage)
			if battle.tower_hit(foe,damage,at,true,arcade_arc)>0: contacts+=1
			if foe.hp>0:
				if slow>0:
					foe.slow_until=battle.elapsed+slow
					# Slime clings instead of punting the foe out of the cluster.
					foe.push=Vector2.ZERO
					foe.stun=.10
				elif shock>0 and foe.family!="champion":
					foe.stun=maxf(foe.stun,shock)
					foe.next=maxf(foe.next,battle.elapsed+shock)
					foe.push=Vector2.ZERO
				elif arcade_arc==&"" and foe.family in ["orc","runner","bone","mage"]:
					foe.stun=.28+.23*weight
					var away := at.direction_to(foe.at)
					if away.length_squared()<.001:
						away=Vector2(shot.src.x,shot.src.z).direction_to(at)
					foe.push=away*(4.7+4.4*weight)
			count+=1
	if not primary.is_empty() and g.battle_forge:
		g.battle_forge.combat.spare_hit(extra,primary,at,primary_damage)
	if contacts>0 and g.arcade_horde: g.arcade_horde.record.hit(g,shot,at,"hit",contacts)
	g.events.append({"kind":"artilleryImpact","at":at,"item":shot.type,"source":shot.rig,"count":count,"covered":covered,"branch":shot.get("branch","")})
	g.battle_forge.combat.fx.standard_hit(p,shot.type,shot.get("branch",""),radius,covered)
	if g.arcade_horde and is_instance_valid(battle.tide_fx):
		var color:=Color("#ffb960") if shot.type=="cannon" else Color("#eed4ac")
		if shot.get("branch","")=="control": color=Color("#84e9fb") if shot.type=="cannon" else Color("#aade67")
		battle.tide_fx.pulse(p,color,1.18 if covered else 1.73,not covered)

func _cycle(row: Dictionary) -> float:
	var profile: Dictionary=g.build.upgrades.profile(row.type,row.get("branch",""))
	var interval:=float(profile.interval)*(1.0-.09*String(row.get("forge_spares","")).count("B"))
	return g.build.upgrades.firing_interval(row,interval)

func _pose(row: Dictionary,dt: float) -> bool:
	ForgeMotion.tick(row,battle.elapsed)
	if row.has("aim_to"): return ForgeMotion.track(row,Vector2.UP.rotated(-float(row.aim_to)),dt)
	ForgeMotion.idle(row)
	return false

# Preserve the winning target between searches. For a stone keep the
# group under its footprint, so its live centre moves with the formation.
func _watch(row: Dictionary,shot: Dictionary) -> Array:
	if shot.is_empty(): return []
	if shot.has("flyer"): return [shot.flyer]
	if row.type=="cannon" or shot.get("squad",false):
		for foe in battle.enemies:
			if foe.hp>0 and foe.family!="flyer" and foe.at==shot.aim: return [foe]
		return []
	var group := []
	var from := Vector2(row.x,row.z)
	var reach: float=g.build.upgrades.firing_range(row,CONFIG[row.type].range)
	var radius:=_cluster_radius(row)
	for foe in battle.enemies:
		if foe.hp<=0 or foe.family=="flyer": continue
		var gap:=from.distance_to(foe.at)
		if gap>=CONFIG[row.type].min and gap<=reach and shot.aim.distance_squared_to(foe.at)<=radius*radius:
			group.append(foe)
	return group if group.size()>=2 else []

func _follow(row: Dictionary,group: Array) -> Vector2:
	var center := Vector2.ZERO
	var from := Vector2(row.x,row.z)
	var reach: float=g.build.upgrades.firing_range(row,CONFIG[row.type].range)
	for foe in group:
		if foe.hp<=0 or not is_instance_valid(foe.node): return Vector2.INF
		if row.type=="catapult" and group.size()==1 and foe.family!="flyer" and foe.get("units",1)<2: return Vector2.INF
		if foe.family=="flyer" and battle.arcade_volley.covered(foe): return Vector2.INF
		var gap:=from.distance_to(foe.at)
		if gap<CONFIG[row.type].min or gap>reach: return Vector2.INF
		center+=foe.at
	center/=group.size()
	if group.size()>1:
		if center.distance_to(from)<CONFIG[row.type].min: return Vector2.INF
		var radius:=_cluster_radius(row)
		# Reacquire when a tracked pack disperses.
		var anchor: Vector2=group[0].at
		for foe in group:
			if center.distance_squared_to(foe.at)<center.distance_squared_to(anchor): anchor=foe.at
		for foe in group:
			if anchor.distance_squared_to(foe.at)>radius*radius: return Vector2.INF
	return center

func tick(dt: float) -> void:
	for row in g.build.records.values():
		if row.hp<=0 or not CONFIG.has(row.type) or int(row.get("forge_id",0))>3: continue
		var ready: bool=row.ammo>0 and battle.boss_combat.ready(row,battle.elapsed,_cycle(row))
		var group: Array=row.get("heavy_tracking",[])
		var origin:=Vector2(row.x,row.z)
		var point:=Vector2.INF if group.is_empty() else _follow(row,group)
		var shot: Dictionary={}
		var scan: bool=battle.elapsed>=float(row.get("aim_again",0))
		if point.is_finite():
			scan=scan or (ready and ForgeMotion.near_heading(row,point-origin,dt))
		elif not group.is_empty(): scan=true
		if scan:
			# A cluster may have formed while we tracked one formation.
			var seek_pack: bool=ready and row.type=="catapult" and group.size()==1 and group[0].family!="flyer"
			if row.ammo>0 and point.is_finite() and not seek_pack:
				shot=plan(row,point,group[0] if group[0].family=="flyer" else {})
				if not battle.tower_clear(shot.src,shot.dst,row.id,row.get("mount",""),CONFIG[row.type].arc,true):
					shot={}
			if shot.is_empty():
				shot=closest_target(row) if row.ammo>0 else {}
				if not shot.is_empty(): row.idle_reason=""
				row.heavy_tracking=_watch(row,shot)
			row.aim_again=battle.elapsed+.09
			point=shot.get("aim",Vector2.INF)
		if point.is_finite(): row.aim_to=battle._yaw(point-origin)
		else: row.erase("aim_to")
		if _pose(row,dt) and ready and not shot.is_empty(): launch(row,shot)
	for i in range(in_flight.size()-1,-1,-1):
		var shot: Dictionary=in_flight[i]
		var u:=clampf((battle.elapsed-float(shot.start))/float(shot.duration),0,1)
		if shot.has("flyer") and shot.flyer.hp>0:
			shot.dst=battle.arcade_volley.aim_point(shot.flyer)
		var p: Vector3=shot.src.lerp(shot.dst,u)+Vector3.UP*sin(u*PI)*float(CONFIG[shot.type].arc)
		var covered: bool=battle.tower_blocked(shot.last,p,shot.rig,shot.get("mount",""),shot)
		if covered or u>=1:
			impact(shot,shot.get("stopped_at",p),covered)
			in_flight.remove_at(i)
		else:
			if u>=.5 and not shot.has("passed"):
				shot.passed=true
				g.events.append({"kind":"towerPhase","phase":"flyby","at":Vector2(p.x,p.z),
					"height":p.y,"tower":2 if shot.type=="catapult" else 3,"branch":shot.get("branch","")})
			shot.last=p

func reset() -> void:
	in_flight.clear()
