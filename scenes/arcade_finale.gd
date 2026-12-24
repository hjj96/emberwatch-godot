extends RefCounted
## The time limit introduces the final champion while the current attackers
## stay on the field. Based on the combat portion of Emberwatch PR #69.
const SECONDS := 15.0 * 60.0
const HP := 1200
var due := SECONDS
var boss := {}

func remaining(now: float) -> String:
	var seconds:=ceili(maxf(0.0,due-now))
	return "Вождь через %02d:%02d" % [floori(seconds/60.0),seconds%60]

func tick(game: Node3D, arcade: Node) -> void:
	var raid: Node3D=game.siege
	if raid.phase not in ["prep","wave"] or raid.fire<=0 or game.now<due or not boss.is_empty(): return
	if raid.phase=="prep" and not raid.begin(): return
	var entry: Dictionary=arcade.plan(1).queue[0].duplicate()
	for role in ["archer","thrower","mage","bone","shard"]: entry.erase(role)
	entry.merge({"type":"champion","warlord":true,"arcade_finale":true,"hp":HP,
		"startAt":raid.elapsed},true)
	var queue: Array=raid.opening.queue
	queue.resize(raid.spawn_index)
	raid.opening.erase("flank")
	queue.append(entry)
	raid._spawn(entry)
	raid.spawn_index+=1
	boss=raid.enemies.back()
	game.events.append({"kind":"arcadeBoss","id":boss.id})
	arcade.updated=-10.0

func finish(game: Node3D) -> bool:
	var raid: Node3D=game.siege
	if boss.is_empty() or boss.hp>0 or raid.phase!="wave" or raid.fire<=0: return false
	raid.phase="win"
	game.cancel_melee_input()
	game.build.hide_selection()
	raid._clear_raid_fx()
	raid.throwers.reset()
	raid.hexes.reset()
	raid.rifts.reset()
	raid.heavy.reset()
	raid.roller.prepare()
	raid.traps.reset()
	for foe in raid.enemies:
		if foe.hp>0 and is_instance_valid(foe.node):
			foe.node.hide()
			foe.node.queue_free()
	raid.enemies.clear()
	game.events.append({"kind":"arcadeVictory","id":boss.id,"wave":raid.wave})
	game._say("Вождь повержен · Костёр выстоял")
	return true
