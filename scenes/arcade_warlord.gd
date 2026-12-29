extends RefCounted
## One siege climax. The assault clock stops with the automatic waves.
const LANG = preload("res://scenes/language.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const HP := roundi(1800 * PRESSURE.THREATS.HP_PERCENT[5] / 100.0 * PRESSURE.THREATS.HEALTH_SCALE)
const FURY_HEALTH := HP / 2
const CAMP_REPAIR := 84
const NORTH_GATE := 0
var boss := {}
var summoned := false
var furious := false
var defeated := false
var restored := 0
var endless_from := 0

func tick(game: Node3D) -> void:
	var raid: Node3D=game.siege
	# The scheduler has already crossed the boundary, even if accumulated
	# floating-point time is a fraction of a microsecond below BOSS_AT.
	if endless_from>0 or summoned or raid.wave<PRESSURE.BOSS_WAVE or raid.opening.queue.is_empty(): return
	if raid.enemies.size()>=raid.opening.cap: return
	var entry: Dictionary=raid.opening.queue.front().duplicate()
	for role in ["archer","thrower","mage","bone","shard"]: entry.erase(role)
	entry.merge({"type":"champion","warlord":true,"arcade_elite":true,"hp":HP,
		"raid_pack":raid.wave*1000-1,"raid_slot":0,"raid_lane":0.0,"raid_hook":0.0,"raid_pace":1.80},true)
	# Frontier's north approach has clearance for the boss all the way
	# from the boundary. The south approach can catch his wider body.
	entry.portal=NORTH_GATE
	if entry.has("gate"): entry.gate=NORTH_GATE
	var previous: int=raid.enemies.size()
	raid._spawn(entry)
	if raid.enemies.size()==previous: return
	boss=raid.enemies.back()
	summoned=true
	game.events.append({"kind":"arcadeBoss","id":boss.id,"wave":raid.wave})
	game._say(LANG.t("Вождь Орды наступает с севера"))

func check_fury(game: Node3D) -> void:
	if boss.is_empty() or furious or boss.hp<=0 or boss.hp>FURY_HEALTH: return
	furious=true
	boss.stats.damage=56
	boss.stats.interval=1.35
	game.events.append({"kind":"arcadeBossFury","id":boss.id})
	game._say(LANG.t("Вождь ярится · Его удары стали быстрее"))

func defeat(game: Node3D, foe: Dictionary, camp_max: int) -> bool:
	if not is_same(boss,foe): return false
	var raid: Node3D=game.siege
	defeated=true
	restored=mini(CAMP_REPAIR,camp_max-int(raid.fire))
	raid.fire+=restored
	game.events.append({"kind":"arcadeBossDefeated","id":foe.id,"wave":raid.wave})
	boss={}
	game._say(LANG.t("Вождь повержен · Костёр +%d")%restored if restored>0 else LANG.t("Вождь повержен"))
	return true
