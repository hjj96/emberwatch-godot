extends RefCounted
## The warlord enters from the perimeter while regular packs keep marching.
const INTERVAL := 300.0
const HP := 1200
var due := INTERVAL
var number := 0
var boss := {}

func hint(now: float) -> String:
	if not boss.is_empty() and boss.hp>0:
		return "ВОЖДЬ ОРДЫ   ·   %d / %d" % [boss.hp,boss.max_hp]
	var seconds := ceili(maxf(0.0,due-now))
	return "АТАКА СО ВСЕХ СТОРОН   ·   ВОЖДЬ ЧЕРЕЗ %02d:%02d" % [floori(seconds/60.0),seconds%60]

func tick(game: Node3D, arcade: Node) -> void:
	if game.now<due or game.siege.opening.queue.is_empty(): return
	var raid: Node3D=game.siege
	var entry: Dictionary=raid.opening.queue.front().duplicate()
	for role in ["archer","thrower","mage","bone","shard"]: entry.erase(role)
	entry.merge({"type":"champion","warlord":true,"arcade_elite":true,"hp":HP,
		"elite_number":number+1,"raid_pack":raid.wave*1000-1,"raid_slot":0,"raid_lane":0.0},true)
	var previous: int=raid.enemies.size()
	raid._spawn(entry)
	if raid.enemies.size()==previous: return
	boss=raid.enemies.back()
	number+=1
	due+=INTERVAL
	game.events.append({"kind":"arcadeBoss","id":boss.id,"number":number,"wave":raid.wave})
	arcade.updated=-10.0
