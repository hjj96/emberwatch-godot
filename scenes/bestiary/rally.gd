extends Node3D
## A boss releases one rally at the impact frame of its Skill animation.
## Only allied troops and ballista records can enter the selection.
const POWERS := {
	"B03-lich":     ["rebirth", 3, 5.0, Color("#89ffd6")],
	"B04-crab":     ["shell",   4, 4.0, Color("#ffd18b")],
	"B05-elder":    ["sap",     3, 3.0, Color("#93ec64")],
	"B06-eclipse":  ["eclipse", 3, 5.0, Color("#c485fa")],
	"B07-kraken":   ["tide",    5, 4.0, Color("#5fe8da")],
	"B08-minotaur": ["charge",  5, 3.0, Color("#ff9256")],
	"B09-glacier":  ["frost",   4, 5.0, Color("#8bdfff")],
	"B10-dragon":   ["embers",  5, 4.0, Color("#ff623d")],
}
const IMPACT := 1.10
const LENGTH := 2.0
const RANGE := 8.0
var elapsed := -1.0
var remaining := 0.0
var _probe := 0.0
var seals := preload("res://scenes/bestiary/rally_fx.gd").new()

func is_casting() -> bool:
	return elapsed >= 0.0 and elapsed < LENGTH

func cancel() -> void:
	elapsed = -1.0

func _targets(battle: Node3D, foe: Dictionary, power: Array) -> Array:
	var result := []
	var origin: Vector2 = foe.at
	if power[0] == "eclipse":
		for tower in battle.g.build.records.values():
			if tower.type == "turret" and tower.hp > 0 and origin.distance_to(Vector2(tower.x,tower.z)) <= RANGE + 4.0:
				result.append(tower)
	else:
		for mob in battle.enemies:
			if mob.hp <= 0 or mob.threat >= 6 or mob.warlord or mob.get("lab", false): continue
			if origin.distance_squared_to(mob.at) > RANGE * RANGE: continue
			if power[0] == "rebirth" and mob.has("revived"): continue
			if power[0] == "sap" and mob.hp >= mob.max_hp: continue
			if power[0] == "charge" and (mob.has("native_gait") or mob.family == "flyer"): continue
			result.append(mob)
	if result.size() > int(power[1]):
		result.resize(power[1])
	return result

func step(battle: Node3D, foe: Dictionary, dt: float) -> bool:
	remaining = maxf(0.0, remaining - dt)
	var power: Array = POWERS[foe.bestiary]
	if is_casting():
		var previous := elapsed
		elapsed += dt
		if previous < IMPACT and elapsed >= IMPACT:
			for target in _targets(battle, foe, power):
				_grant(battle, target, power)
				battle.g.events.append({"kind":"bossGrant", "source":foe.id, "target":target.id, "power":power[0], "origin":foe.at})
		if elapsed >= LENGTH: cancel()
	elif remaining <= 0.0 and battle.elapsed >= _probe:
		if foe.stun > 0 or foe.has("gust") or foe.has("wall_order") or foe.has("hero_swing") or foe.has("forge_sheep"):
			return false
		_probe = battle.elapsed + .25
		if foe.has("forest_edge") or _targets(battle, foe, power).is_empty(): return false
		elapsed = 0.0
		remaining = 10.0
		battle.g.events.append({"kind":"bossCast", "source":foe.id, "model":foe.bestiary, "time":battle.elapsed, "origin":foe.at})
		if is_instance_valid(battle.tide_fx):
			battle.tide_fx.pulse(global_position + Vector3.UP * 1.2, power[3], 2.0)
	if is_casting(): foe.node.sync_skill()
	return is_casting()

func _grant(battle: Node3D, target: Dictionary, power: Array) -> void:
	var key: String = power[0]
	var until: float = battle.elapsed + power[2]
	target[key + "_until"] = until
	match key:
		"sap":
			target.sap_tick = battle.elapsed + 1.0
			target.sap_left = 3
		"frost":
			target.ice_hp = ceili(target.max_hp * .20)
		"tide":
			target.erase("slow_until")
			target.erase("forge_ice")
			target.erase("forge_shell")
			target.erase("forge_time")
	seals.receive(battle,global_position,target,power)

static func maintain(foe: Dictionary, now: float) -> void:
	if foe.has("sap_tick") and now >= foe.sap_tick:
		var gain:=mini(int(foe.max_hp-foe.hp),ceili(foe.max_hp*.05))
		foe.hp+=gain
		if foe.has("squad"): foe.squad.heal(foe,gain)
		foe.sap_left -= 1
		foe.sap_tick += 1.0
		if foe.sap_left == 0: foe.erase("sap_tick")
	if now < float(foe.get("tide_until", 0.0)):
		foe.erase("slow_until")
		foe.erase("forge_ice")
		foe.erase("forge_shell")
		foe.erase("forge_time")

static func absorb(foe: Dictionary, amount: int, now: float) -> int:
	if now < float(foe.get("shell_until", 0.0)):
		foe.erase("shell_until")
		return 0
	if now < float(foe.get("frost_until", 0.0)):
		var spent := mini(amount, foe.ice_hp)
		foe.ice_hp -= spent
		amount -= spent
	return amount

static func revive(foe: Dictionary, now: float) -> void:
	if foe.hp == 0 and now < float(foe.get("rebirth_until", 0.0)):
		foe.erase("rebirth_until")
		foe.revived = true
		foe.hp = ceili(foe.max_hp * .30)
		if foe.has("squad"): foe.hp=mini(foe.hp,foe.squad.member_hp*foe.units)
