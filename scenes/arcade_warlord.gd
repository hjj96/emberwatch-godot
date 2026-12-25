extends RefCounted
## One siege climax. The assault clock stops with the automatic waves.
const LANG = preload("res://scenes/language.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const HP := 1800 * PRESSURE.THREATS.HP_PERCENT[5] / 100
const FURY_HEALTH := HP / 2
const LOOT := 30
const CAMP_REPAIR := 84
const NORTH_GATE := 0
var boss := {}
var furious := false
var endless_from := 0

func hint(assault_time: float) -> String:
	if endless_from>0: return LANG.t("ПРОДЕРЖИСЬ КАК МОЖНО ДОЛЬШЕ")
	if not boss.is_empty():
		var title := LANG.t("ЯРОСТЬ ВОЖДЯ") if furious else LANG.t("ВОЖДЬ ОРДЫ")
		return "%s   ·   %d / %d" % [title,boss.hp,boss.max_hp]
	var seconds := ceili(maxf(0.0,PRESSURE.BOSS_AT-assault_time))
	if seconds<=60: return LANG.t("ВОЖДЬ С СЕВЕРА   ·   %02d С") % seconds
	return LANG.t("ВОЖДЬ ЧЕРЕЗ %02d:%02d") % [floori(seconds/60.0),seconds%60]

func tick(game: Node3D, arcade: Node) -> void:
	var raid: Node3D=game.siege
	# The scheduler has already crossed the boundary, even if accumulated
	# floating-point time is a fraction of a microsecond below BOSS_AT.
	if endless_from>0 or not boss.is_empty() or raid.wave<PRESSURE.BOSS_WAVE or raid.opening.queue.is_empty(): return
	var entry: Dictionary=raid.opening.queue.front().duplicate()
	for role in ["archer","thrower","mage","bone","shard"]: entry.erase(role)
	entry.merge({"type":"champion","warlord":true,"arcade_elite":true,"hp":HP,
		"raid_pack":raid.wave*1000-1,"raid_slot":0,"raid_lane":0.0,"raid_hook":0.0,"raid_pace":1.25},true)
	# Frontier's north approach has clearance for the boss all the way
	# from the boundary. The south approach can catch his wider body.
	entry.portal=NORTH_GATE
	if entry.has("gate"): entry.gate=NORTH_GATE
	var previous: int=raid.enemies.size()
	raid._spawn(entry)
	if raid.enemies.size()==previous: return
	boss=raid.enemies.back()
	game.events.append({"kind":"arcadeBoss","id":boss.id,"wave":raid.wave})
	game._say(LANG.t("Вождь Орды наступает с севера"))
	arcade.updated=-10.0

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
	endless_from=raid.wave+1
	raid.fire=mini(camp_max,int(raid.fire)+CAMP_REPAIR)
	game.events.append({"kind":"arcadeBossDefeated","id":foe.id,"wave":raid.wave})
	boss={}
	game._say(LANG.t("Вождь повержен · Началась бесконечная Орда"))
	return true
