extends RefCounted
## One interruptible wind-up for a panel, a hearth, a forged stone or a
## destructible obstruction. Choosing the target never inflicts damage.
const Reach = preload("res://scenes/enemy_reach.gd")
const Roster = preload("res://scenes/bestiary/threat_roster.gd")
const FIRE := {"id":"hearth"}
enum { PANEL, HEARTH, STONE, SCENERY }

static func panel(battle: Node3D, foe: Dictionary, row: Dictionary, facing: Vector2) -> void:
	var shape: Array=battle.g.build.shape(row)
	var point:=Reach.foot(shape,foe.at)
	_begin(battle,foe,row,PANEL,point,Reach.edge(foe,shape)+float(shape[4]),facing)

static func hearth(battle: Node3D, foe: Dictionary) -> void:
	# Paired scouts can overtake each other. Stagger in order of arrival
	# at the fire, independent of portal dispatch order or physics rate.
	if battle.wave==1 and foe.get("raid",{}).has("opening_rush") and not foe.has("hearth_ready"):
		foe.hearth_ready=battle.g.arcade_horde.PRESSURE.FIRST_HEARTH_HIT+.17*battle.opening_contacts
		battle.opening_contacts+=1
	var remaining:=float(foe.get("hearth_ready",0.))-float(battle.g.now)
	if remaining>float(foe.windup)+.000001: return
	_begin(battle,foe,FIRE,HEARTH,Vector2.ZERO,foe.hearth_reach,Vector2.UP,remaining)

static func stone(battle: Node3D, foe: Dictionary, row: Dictionary) -> void:
	_begin(battle,foe,row,STONE,row.at,foe.tower_reach+row.radius,Vector2.UP)

static func scenery(battle: Node3D, foe: Dictionary, row: Dictionary, shape: Array, facing: Vector2) -> void:
	_begin(battle,foe,row,SCENERY,Reach.foot(shape,foe.at),Reach.edge(foe,shape)+float(shape[4]),facing)
	if foe.has("wall_order"): foe.wall_order.radius=shape[4]

static func _begin(battle: Node3D, foe: Dictionary, row: Dictionary, kind: int, point: Vector2,
		reach: float, fallback: Vector2, remaining := 0.) -> void:
	var now: float=battle.elapsed
	if now+foe.windup+.000001<foe.next: return
	var gap:=Vector2(foe.at).distance_to(point)
	var duration:=Reach.wind_time(foe,gap,reach)
	var start:=now+Reach.preparation(foe,gap,reach,duration)
	var end:=now+duration
	# Keep the opening wave's scheduled beat. After a target switch,
	# the end of a cooldown alone must never produce a one-frame blow.
	var due:=maxf(float(foe.next),now+remaining)
	if due>=end-.035: end=due
	var look:=Vector2(foe.at).direction_to(point)
	if look.is_zero_approx(): look=fallback
	var target: String=row.get("id","stone")
	foe.wall_order={"row":row,"kind":kind,"look":look,"point":point,"reach":reach,
		"start":start,"contact":end,"target":target}
	battle._swing_cue(foe,start,end,end+(.34 if foe.family=="champion" else .25))
	battle.g.events.append({"kind":"orcWallWindup","source":foe.id,"target":target,"at":now,"contact":end})

static func _valid(battle: Node3D, foe: Dictionary, wind: Dictionary) -> bool:
	var g: Node3D=battle.g
	var row: Dictionary=wind.row
	var at: Vector2=foe.at
	var delta: Vector2=wind.point-at
	if delta.length()>wind.reach+.06 or delta.dot(wind.look)<0.: return false
	var radius:=Reach.HEARTH
	match wind.kind:
		PANEL:
			if not is_same(g.build.records.get(row.id),row): return false
			var shape: Array=g.build.shape(row)
			radius=shape[4]
			if Reach.foot(shape,at).distance_to(wind.point)>.28: return false
		HEARTH:
			if battle.fire<=0: return false
		STONE:
			if not is_same(g.battle_forge.combat.blocking_stone(wind.point,.01),row): return false
			radius=row.radius
		SCENERY:
			if not is_same(g.resources.get(row.id),row): return false
			radius=wind.radius
	# A closed door or newly built barrier between the two bodies can
	# stop the blow. Test to the near face, so an adjoining panel cannot
	# absorb the hit twice at the common endpoint.
	var near: Vector2=wind.point-wind.look*(radius+.045)
	return battle.projectile_clear(battle._world(at,.65),battle._world(near,.65),wind.target)

static func resolve(battle: Node3D, foe: Dictionary) -> Vector2:
	var wind: Dictionary=foe.wall_order
	var row: Dictionary=wind.row
	var look: Vector2=wind.look
	var now: float=battle.elapsed
	var g: Node3D=battle.g
	if wind.kind!=HEARTH and (row.hp<=0 or (wind.kind==PANEL and g.build.is_passable(row))):
		foe.erase("wall_order")
		foe.erase("actor_attack")
		return look
	if now+.000001<wind.contact: return look
	foe.erase("wall_order")
	foe.strike=now
	foe.next=now+float(foe.stats.interval)
	foe.wall_recover=now+(.23 if foe.family=="champion" else .16)
	if foe.family=="guardian": foe.wall_recover=now+.55
	if foe.family=="brute": foe.wall_recover=now+.31
	foe.wall_aim=look
	var cue: Dictionary=foe.get("actor_attack",{})
	if not cue.is_empty(): cue.contact=now
	if battle._skip_melee(foe) or not _valid(battle,foe,wind): return look
	match wind.kind:
		PANEL:
			battle._structure_hit(row,foe)
		HEARTH:
			battle.fire=maxi(0,battle.fire-battle.incoming_damage(foe.id,"hearth",int(foe.stats.damage)))
			g.events.append({"kind":"hearthHit","source":foe.id,"hp":battle.fire})
		STONE:
			var damage:=roundi(foe.stats.damage * Roster.DAMAGE_PERCENT[foe.threat-1] / 100.)
			row.hp=maxi(0,int(row.hp)-damage)
			g.events.append({"kind":"forgeStoneHit","source":foe.id,"at":row.at,"hp":row.hp})
		SCENERY:
			g.scenery.hit(row,foe.id)
			if row.hp<=0:
				foe.route=PackedVector2Array()
				foe.point=0
				foe.stuck=0.
				foe.probe_at=0.
				foe.replan=now
	g.events.append({"kind":"orcWallContact","source":foe.id,"target":wind.target,"at":now,
		"planned":wind.contact,"style":cue.get("style",0),"wind":float(wind.contact)-float(wind.start)})
	return look
