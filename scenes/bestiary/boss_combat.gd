extends RefCounted
## Boss casts and tower reloads share the same simulation clock as Siege.
## Combine overlapping effects once per physics slice. In-flight projectiles,
## aim times and the original shot timestamps remain independent of reload.
const RALLY = preload("res://scenes/bestiary/rally.gd")
const TOWERS := ["turret", "cannon", "catapult"]
const GROUP := &"emberwatch_towers"
const LANG = preload("res://scenes/language.gd")
const SIEGE := 2.5
const VULNERABLE := 1.5
const BREAK_SECONDS := 4.0
var _rates := {}

static func disrupted(foe: Dictionary, now: float) -> bool:
	return now<float(foe.get("disrupted_until",0.0))

# Direct hero contact, never a tower's similar-looking recoil or a poison tick.
static func disrupt(battle: Node3D, foe: Dictionary) -> void:
	if foe.get("threat",0)!=6: return
	if not disrupted(foe,battle.elapsed):
		battle.g._say(LANG.t("Натиск сбит · Босс получает на 50% больше урона"))
		battle.g.events.append({"kind":"bossDisrupted","target":foe.id})
	foe.disrupted_until=battle.elapsed+BREAK_SECONDS

func begin_tick() -> void:
	_rates.clear()

func step(battle: Node3D, foe: Dictionary, dt: float) -> bool:
	if RALLY.POWERS.has(foe.bestiary):
		return foe.node.skill.step(battle, foe, dt)
	if foe.bestiary not in ["B01-gorr", "B02-matriarch"]:
		return false
	var skill: Node3D = foe.node.skill
	skill.remaining = maxf(0.0, skill.remaining - dt)
	if skill.elapsed >= 0.0:
		skill._tick(skill.elapsed + dt)
		for tower in skill.affected:
			_rates[tower] = minf(_rates.get(tower, 1.0), skill.fire_rate_factor(tower))
	elif skill.remaining <= 0.0 and battle.elapsed >= float(foe.get("boss_probe", 0.0)):
		if foe.stun > 0.0 or foe.has("gust") or foe.has("wall_order") or foe.has("hero_swing") or foe.has("forge_sheep"):
			return false
		foe.boss_probe = battle.elapsed + 0.15
		_try_cast(battle, foe, skill)
	if not skill.is_casting():
		return false
	foe.node.sync_skill()
	return true

func _try_cast(battle: Node3D, foe: Dictionary, skill: Node3D) -> void:
	var target: Node3D
	var best := INF
	var candidates: Array[Node3D] = []
	var at: Vector2 = foe.at
	for row in battle.g.build.records.values():
		if row.type not in TOWERS or row.hp <= 0:
			continue
		var tower: Node3D = row.node
		if not is_instance_valid(tower) or tower.is_queued_for_deletion():
			continue
		if not tower.is_in_group(GROUP):
			tower.add_to_group(GROUP)
		candidates.append(tower)
		var distance := at.distance_to(Vector2(row.x, row.z))
		# The hammer lands in front of Gorr, not at his feet.
		var gap := distance if skill.web else absf(distance - skill.hammer_contact.length())
		if gap > (15.0 if skill.web else skill.radius) or gap >= best:
			continue
		if absf(tower.global_position.y - skill.global_position.y) >= 2.5:
			continue
		best = gap
		target = tower
	if not target:
		return
	var aim := target.global_position
	foe.node.rotation.y = battle._yaw(at.direction_to(Vector2(aim.x, aim.z)))
	if skill.cast(aim, candidates, battle.g):
		if not skill.web:
			battle._trace_swing(foe,{"contact":battle.elapsed+skill.HAMMER_TIME},"hammer")
		battle.g.events.append({"kind":"bossCast", "source":foe.id, "model":foe.bestiary, "at":aim, "origin":at, "time":battle.elapsed})
		# Use the skill's contact signal, so an interrupted cast stays silent.
		var contact: Callable = battle.g.siege_audio.actors.boss_landed.bind(skill.web)
		if not skill.landed.is_connected(contact): skill.landed.connect(contact, CONNECT_ONE_SHOT)

func rate(row: Dictionary) -> float:
	return _rates.get(row.node, 1.0) if not _rates.is_empty() else 1.0

func apply(records: Dictionary, dt: float) -> void:
	if _rates.is_empty():
		return
	for row in records.values():
		if row.hp <= 0 or row.type not in TOWERS:
			continue
		var loss := dt * (1.0 - rate(row))
		if loss <= 0.0:
			continue
		if row.has("last_shot"):
			if row.get("boss_reload_shot") != row.last_shot:
				row.boss_reload_shot = row.last_shot
				row.boss_reload_lag = 0.0
			row.boss_reload_lag += loss
		if row.has("forge_crows"):
			row.forge_crows += loss

func ready(row: Dictionary, now: float, interval: float) -> bool:
	if rate(row) <= 0.0:
		return false
	if not row.has("last_shot"):
		return true
	var lag := float(row.get("boss_reload_lag", 0.0)) if row.get("boss_reload_shot") == row.last_shot else 0.0
	return now - float(row.last_shot) - lag >= interval
