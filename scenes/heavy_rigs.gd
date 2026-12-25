extends Node3D
## Two fictional siege rigs. A payload resolves at its visible endpoint,
## not when the machine starts rotating. Flight and cover share one path.
const ForgeMotion = preload("res://scenes/forge_motion.gd")
const CONFIG := {
	"catapult":{"min":4.7,"range":16.5,"radius":2.55,"cycle":3.85,"flight":.72,"arc":2.86,"release":1.51},
	"cannon":{"min":.85,"range":15.5,"radius":2.65,"cycle":3.25,"flight":.34,"arc":0.0,"release":1.26}}
var battle: Node3D
var g: Node3D
var in_flight: Array=[]

func setup(s: Node3D,game: Node3D) -> void:
	battle=s
	g=game

func closest_target(row: Dictionary) -> Dictionary:
	var from := Vector2(row.x,row.z)
	var profile: Dictionary=CONFIG[row.type]
	var branch: Dictionary=g.build.upgrades.profile(row.type,row.get("branch",""))
	var reach: float=profile.range*g.build.upgrades.run_multiplier(row,"range")
	var points: Array[Vector2]=[]
	# A flyer is a single moving target, never a point in the ground cluster.
	# Keep the closest clear air shot as a fallback for both ranking paths.
	var air_shot := {}
	var air_gap := INF
	var ground_gap := INF
	for foe in battle.enemies:
		if foe.hp<=0: continue
		var point: Vector2=foe.at
		var gap := point.distance_to(from)
		if gap<float(profile.min) or gap>reach: continue
		if foe.family=="flyer":
			if gap>=air_gap or battle.arcade_volley.covered(foe): continue
			var candidate := plan(row,point,foe)
			if battle.projectile_clear(candidate.src,candidate.dst,row.id,row.get("mount",""),profile.arc,true):
				air_shot=candidate
				air_gap=gap
			continue
		ground_gap=minf(ground_gap,gap)
		points.append(point)
	if points.is_empty() or air_gap<=ground_gap: return air_shot
	var area: bool=row.type=="catapult"
	var radius_squared:=pow((float(branch.radius)+.32*String(row.get("forge_spares","")).count("K"))*.76,2) if area else 0.0
	if battle.horde_kernel:
		var ranked: PackedVector2Array=battle.horde_kernel.ranked_aims(PackedVector2Array(points),from,profile.min,radius_squared,area)
		for aim in ranked:
			var shot := plan(row,aim)
			if battle.projectile_clear(shot.src,shot.dst,row.id,row.get("mount",""),profile.arc,true):
				return air_shot if air_gap<from.distance_to(aim) else shot
		return air_shot
	var best := air_shot
	var score := -INF
	for point in points:
		var aim := point
		var weight := -point.distance_to(from)
		if row.type=="catapult":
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
		if not battle.projectile_clear(shot.src,shot.dst,row.id,row.get("mount",""),profile.arc,true): continue
		score=weight
		best=shot
	return air_shot if not best.is_empty() and air_gap<from.distance_to(best.aim) else best

func plan(row: Dictionary,aim: Vector2,flyer := {}) -> Dictionary:
	var from := Vector2(row.x,row.z)
	var dir := from.direction_to(aim)
	var crown := from+dir*(.65 if row.type=="catapult" else minf(1.05,from.distance_to(aim)*.44))
	var profile: Dictionary=CONFIG[row.type]
	var x: float=g.build.mounts.datum(row)+g.build.PLATFORM.HEIGHT
	var src := Vector3(crown.x,x+float(profile.release),crown.y)
	var dst: Vector3=battle.arcade_volley.aim_point(flyer) if not flyer.is_empty() else battle._world(aim,.21 if row.type=="catapult" else .55)
	var duration := .72 if row.type=="catapult" else clampf(.095+src.distance_to(dst)*.022,.18,.42)
	var shot := {"src":src,"dst":dst,"aim":aim,"duration":duration,"type":row.type,"rig":row.id,"branch":row.get("branch","")}
	if not flyer.is_empty(): shot.flyer=flyer
	return shot

func launch(row: Dictionary,shot: Dictionary) -> void:
	if not g.arcade_horde: row.ammo-=1
	row.last_shot=battle.elapsed
	shot.extra=row.get("forge_spares","")
	shot.damage_scale=g.build.upgrades.run_multiplier(row,"damage")
	shot.src=ForgeMotion.fire(row,shot.aim-Vector2(row.x,row.z),battle.elapsed,_cycle(row))
	shot.start=battle.elapsed
	shot.last=shot.src
	shot.mount=row.get("mount","")
	in_flight.append(shot)
	g.events.append({"kind":"artilleryLaunch","item":row.type,"source":row.id,"at":Vector2(row.x,row.z),
		"origin_y":shot.src.y,"target":shot.aim,"ammo":row.ammo,"branch":shot.branch})
	g.battle_forge.combat.fx.standard_cast(shot.src,shot.dst,shot.type,shot.branch)

func impact(shot: Dictionary,p: Vector3,covered: bool) -> void:
	var count := 0
	var at := Vector2(p.x,p.z)
	var branch: Dictionary=g.build.upgrades.profile(shot.type,shot.get("branch",""))
	var extra: String=shot.get("extra","")
	var damage_scale:=float(shot.get("damage_scale",1.0))
	var radius: float=branch.radius+.32*extra.count("K")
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
			if not battle.projectile_clear(p,contact,shot.rig,shot.get("mount","")): continue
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
			battle._damage(foe,damage,at,true,arcade_arc)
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
	g.events.append({"kind":"artilleryImpact","at":at,"item":shot.type,"source":shot.rig,"count":count,"covered":covered,"branch":shot.get("branch","")})
	g.battle_forge.combat.fx.standard_hit(p,shot.type,shot.get("branch",""),radius,covered)
	if g.arcade_horde and is_instance_valid(battle.tide_fx):
		var color:=Color("#ffb960") if shot.type=="cannon" else Color("#eed4ac")
		if shot.get("branch","")=="control": color=Color("#84e9fb") if shot.type=="cannon" else Color("#aade67")
		battle.tide_fx.pulse(p,color,1.18 if covered else 1.73,not covered)

func _cycle(row: Dictionary) -> float:
	var profile: Dictionary=g.build.upgrades.profile(row.type,row.get("branch",""))
	var interval:=float(profile.interval)*(1.0-.09*String(row.get("forge_spares","")).count("B"))
	return interval/g.build.upgrades.run_multiplier(row,"rate")

func _pose(row: Dictionary,dt: float) -> void:
	ForgeMotion.tick(row,battle.elapsed)
	if row.has("aim_to"): ForgeMotion.track(row,Vector2.UP.rotated(-float(row.aim_to)),dt)

func tick(dt: float) -> void:
	for row in g.build.records.values():
		if row.hp<=0 or not CONFIG.has(row.type) or int(row.get("forge_id",0))>3: continue
		_pose(row,dt)
		if row.ammo<=0: continue
		if battle.elapsed<float(row.get("aim_again",0)): continue
		row.aim_again=battle.elapsed+.09
		var shot := closest_target(row)
		if shot.is_empty(): continue
		var delta: Vector2=shot.aim-Vector2(row.x,row.z)
		row.aim_to=battle._yaw(delta)
		if battle.boss_combat.ready(row, battle.elapsed, _cycle(row)):
			launch(row,shot)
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
			shot.last=p

func reset() -> void:
	in_flight.clear()
