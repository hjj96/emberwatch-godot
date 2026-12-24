extends RefCounted
## Add specialists to authored queues without changing gates, timing or size.
const ARCHER := {"type":"runner","archer":true,"palette":"Crest","hp":40}
const SKELETON := {"type":"runner","bone":true,"hp":50}
const GUARDIAN := {"type":"guardian","hp":116}
const WARLORD := {"type":"champion","warlord":true,"hp":390}

static func _ordinary(row: Dictionary) -> bool:
	return row.type in ["runner","orc"] and not row.get("mage",false) and not row.get("thrower",false) and not row.get("bone",false) and not row.get("archer",false) and not row.get("shard",false) and not row.get("standard",false)

static func place(queue: Array, specialist: Dictionary, fraction: float) -> void:
	var start := clampi(roundi((queue.size()-1)*fraction),0,queue.size()-1)
	for offset in queue.size():
		var row: Dictionary = queue[(start+offset)%queue.size()]
		if not _ordinary(row): continue
		row.merge(specialist,true)
		return

static func fort(queue: Array, tide: bool) -> void:
	place(queue,ARCHER,.19)
	place(queue,ARCHER,.54)
	place(queue,SKELETON,.36)
	place(queue,SKELETON,.52)
	place(queue,GUARDIAN,.74)
	place(queue,WARLORD,.89)
	if tide:
		place(queue,{"type":"flyer","hp":33},.30)
		place(queue,{"type":"flyer","hp":33},.61)
		place(queue,{"type":"brute","hp":105},.45)
		place(queue,{"type":"brute","hp":105},.69)

static func arcade(queue: Array, wave: int) -> void:
	if wave >= 2:
		place(queue,ARCHER,.21)
		place(queue,{"type":"flyer","hp":28+wave},.36)
		place(queue,{"type":"flyer","hp":28+wave},.72)
	if wave >= 3:
		place(queue,SKELETON,.29)
		place(queue,SKELETON,.62)
		place(queue,{"type":"brute","hp":84+mini(wave,10)*3},.52)
	if wave >= 5:
		place(queue,GUARDIAN,.57)
		place(queue,ARCHER,.81)
	if wave >= 7:
		place(queue,WARLORD,.85)

static func creator(opening: Dictionary) -> Dictionary:
	var mixed := opening.duplicate(true)
	var queue: Array = mixed.queue
	place(queue,ARCHER,.12)
	place(queue,SKELETON,.26)
	place(queue,{"type":"flyer"},.39)
	place(queue,{"type":"runner","mage":true,"palette":"CreamCrest"},.51)
	place(queue,{"type":"runner","thrower":true,"palette":"Ash"},.62)
	place(queue,GUARDIAN,.71)
	place(queue,WARLORD,.85)
	return mixed
