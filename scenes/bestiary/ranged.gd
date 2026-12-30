extends Node3D
## Short, interruptible secondary attacks. Lock a position once, then simulate
## each projectile independently of its shooter, on the battle clock.
const Reach = preload("res://scenes/enemy_reach.gd")
# Element, reach in metres, recharge in seconds, fraction of melee damage.
const PROFILES := {
	"08-reaver":   ["venom", 6.4, 6.5, .76],
	"09-abyss":    ["void",  8.6, 5.2, .78],
	"12-hexer":    ["shard", 8.8, 5.7, .74],
	"17-serpent":  ["venom", 6.8, 5.8, .82],
	"21-wyvern":   ["fire",  8.2, 5.8, .80],
	"23-ray":      ["storm", 7.6, 5.4, .76],
	"24-bomber":   ["bomb",  8.5, 6.8, .95],
	"34-skull":    ["fire",  6.9, 5.2, .76],
	"43-pyro":     ["fire",  8.6, 4.8, .82],
	"44-frost":    ["ice",   8.3, 5.2, .80],
	"45-necro":    ["soul",  8.1, 5.7, .78],
	"46-storm":    ["storm", 9.0, 5.4, .76],
	"47-plague":   ["flask", 7.5, 6.0, .85],
	"48-time":     ["time",  8.0, 5.6, .75],
	"49-hydra":    ["venom", 7.5, 6.2, .80],
	"56-ballista": ["bolt", 10.0, 6.4, .96],
	"57-cauldron": ["flask", 7.3, 5.8, .85],
	"58-book":     ["rune",  7.9, 5.1, .78],
}
const TOWERS := ["turret", "catapult", "cannon"]
const HEARTH := "hearth"
const HERO_RADIUS := .48*Reach.MAIN.ACTOR_SCALE
const MIN_RANGE := 2.4
const MAX_DRAWS := 3
var battle: Node3D
var draws := {}
var shots: Array[Dictionary] = []
var poison := {}

func _target(foe: Dictionary, reach: float) -> Dictionary:
	var g: Node3D = battle.g
	var at: Vector2 = foe.at
	var gap := at.distance_to(g.position_xz)
	if gap < MIN_RANGE or (g.crew.local_player and at.distance_to(g.crew.at) < MIN_RANGE):
		return {}
	if foe.has("raid"):
		# Fire into the nearest obstruction on this front. Never select the
		# hearth or a rear gun through masonry. Real flight checks still
		# catch new cover raised after the wind-up.
		var block: Dictionary=g.arcade_horde.targets.blocker(at,.12,reach)
		if not block.is_empty():
			var face:=Reach.face(g.build.shape(block),at)
			if at.distance_to(face)<MIN_RANGE: return {}
			return {"id":block.id,"site":Vector2(block.x,block.z),"to":battle._world(face,1.0)}
		var fire:=at.normalized()*(Reach.HEARTH+.1)
		if at.distance_to(fire)<=reach:
			if at.distance_to(fire)<MIN_RANGE: return {}
			return {"id":HEARTH,"to":battle._world(fire,.8)}
	if g.hp > 0 and g.now >= g.recover_at and gap <= reach:
		return {"id":"", "to":battle._world(g.position_xz, g.air + Reach.MAIN.HERO_TORSO)}
	var closest := {}
	for row in g.build.records.values():
		if row.type not in TOWERS or row.hp <= 0: continue
		if foe.has("raid") and not g.arcade_horde.targets.on_approach(at,row): continue
		var d := at.distance_to(Vector2(row.x, row.z))
		if d < MIN_RANGE or d > reach: continue
		reach = d
		closest = {"id":row.id, "site":Vector2(row.x,row.z), "to":battle._muzzle(row, 1.0)}
	if not closest.is_empty():
		var face:=Reach.face(g.build.shape(g.build.records[closest.id]),at)
		closest.to.x=face.x
		closest.to.z=face.y
	return closest

func update(foe: Dictionary) -> bool:
	var now: float = battle.elapsed
	if foe.has("ranged_order"):
		var order: Dictionary = foe.ranged_order
		if now + .000001 >= order.contact:
			_release(foe, order)
		return true
	if not PROFILES.has(foe.bestiary) or foe.has("forest_edge") or foe.has("hex_order"): return false
	if now < maxf(foe.next, foe.get("ranged_ready", 0.0)) or draws.size() >= MAX_DRAWS or shots.size() >= 5: return false
	var profile: Array = PROFILES[foe.bestiary]
	foe.ranged_ready = now + .23
	var target := _target(foe, profile[1])
	if target.is_empty(): return false
	var at: Vector2 = foe.at
	var aim := at.direction_to(Vector2(target.to.x, target.to.z))
	var origin: Vector3 = battle._world(at + aim * .39, foe.node.crown_height * .64)
	var kind: String = profile[0]
	var arc := 1.45 if kind in ["flask", "bomb"] else .53 if kind == "venom" else .08
	if not battle.projectile_clear(origin, target.to, target.id, "", arc): return false
	foe.ranged_aim = aim
	foe.ranged_order = {"start":now, "contact":now + .68 + .05 * (int(foe.march_id) % 4),
			"kind":kind, "species":foe.bestiary, "arc":arc, "to":target.to, "target":target.id, "from":foe.node.cast_point()}
	if target.has("site"): foe.ranged_order.site=target.site
	battle.enemy_fx.aim(battle,foe.ranged_order,kind)
	draws[foe.id] = foe
	battle.g.events.append({"kind":"bestiaryAim", "source":foe.id, "element":kind, "at":target.to})
	return true

func _release(foe: Dictionary, order: Dictionary) -> void:
	var profile: Array = PROFILES[foe.bestiary]
	draws.erase(foe.id)
	foe.erase("ranged_order")
	foe.ranged_ready = battle.elapsed + profile[2]
	foe.next = battle.elapsed + .65
	foe.hex_next = maxf(foe.hex_next, foe.ranged_ready)
	var origin: Vector3 = foe.node.release_cast(foe,foe.ranged_aim,battle.elapsed)
	var speed := 16.0 if order.kind in ["bolt", "storm"] else 10.5
	order.from = origin
	order.merge({"last":origin, "source":foe.id, "launch":battle.elapsed,
			"damage":maxi(1, roundi(foe.stats.damage * profile[3])),
			"duration":maxf(.24, origin.distance_to(order.to) / speed)})
	# Carry the bonus with the projectile. The shooter may die mid-flight.
	order.building_damage=roundi(order.damage*float(foe.stats.get("siege",1.0)))
	shots.append(order)
	battle.enemy_fx.release(order,order.kind)
	battle.g.events.append({"kind":"bestiaryLaunch", "source":foe.id, "element":order.kind, "at":order.to, "origin":foe.at})

func interrupt(foe: Dictionary) -> void:
	if not foe.has("ranged_order"): return
	battle.enemy_fx.stop(foe.ranged_order)
	draws.erase(foe.id)
	foe.erase("ranged_order")
	foe.ranged_ready = battle.elapsed + 1.25

func _hit(shot: Dictionary) -> bool:
	var g: Node3D = battle.g
	if shot.target==HEARTH:
		battle.fire=maxi(0,battle.fire-battle.incoming_damage(shot.source,"hearth",shot.damage))
		g.events.append({"kind":"hearthHit","source":shot.source,"hp":battle.fire})
		return true
	if not shot.target.is_empty():
		var tower: Dictionary = g.build.records.get(shot.target, {})
		if tower.is_empty() or tower.hp <= 0 or tower.type not in g.arcade_horde.STRUCTURES: return false
		if Vector2(tower.x, tower.z).distance_to(shot.site) > .2: return false
		battle._structure_hit(tower, {"id":shot.source}, int(shot.building_damage))
		return true
	var toxic: bool = shot.kind in ["venom", "flask"]
	var tick_damage := maxi(1, roundi(shot.damage * .20)) if toxic else 0
	if not g.hurt_hero(shot.damage - 2 * tick_damage, shot.source): return false
	# Refresh a single poison instead of stacking simultaneous spits.
	if toxic and g.hp > 0:
		poison = {"source":shot.source, "damage":tick_damage, "next":battle.elapsed + .6, "left":2}
	return true

func tick() -> void:
	if not poison.is_empty():
		if battle.g.hp <= 0 or battle.g.now < battle.g.recover_at:
			poison.clear()
		elif battle.elapsed >= poison.next:
			battle.g.hurt_hero(poison.damage, poison.source)
			poison.next += .6
			poison.left -= 1
			if poison.left == 0: poison.clear()
	if shots.is_empty(): return
	var center: Vector3 = battle._world(battle.g.position_xz, battle.g.air + Reach.MAIN.HERO_TORSO)
	for i in range(shots.size() - 1, -1, -1):
		var shot := shots[i]
		var u := clampf((battle.elapsed - shot.launch) / shot.duration, 0.0, 1.0)
		var point: Vector3 = shot.from.lerp(shot.to, u)
		point.y += shot.arc * sin(PI * u)
		var closest := Geometry3D.get_closest_point_to_segment(center, shot.last, point)
		var touches: bool = shot.target.is_empty() and center.distance_to(closest) < HERO_RADIUS
		if touches: point=Reach.entry(shot.last,point,center,HERO_RADIUS)
		var blocked: bool = not battle.projectile_clear(shot.last,point,shot.target)
		if blocked or touches or u >= 1.0:
			var hit: bool = not blocked and (touches or not shot.target.is_empty()) and _hit(shot)
			battle.g.events.append({"kind":"bestiaryImpact", "source":shot.source,
					"element":shot.kind, "hit":hit, "blocked":blocked, "at":Vector2(point.x,point.z)})
			battle.enemy_fx.hit(shot,shot.kind,point)
			shots.remove_at(i)
		else:
			shot.last = point

func reset() -> void:
	for foe in draws.values(): interrupt(foe)
	for shot in shots: battle.enemy_fx.stop(shot)
	shots.clear()
	poison.clear()
