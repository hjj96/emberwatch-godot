extends RefCounted
## Add specialists to authored queues without changing gates, timing or size.
const ARCHER := {"type":"runner","archer":true,"palette":"Crest","hp":40}
const THROWER := {"type":"runner","thrower":true,"palette":"Ash","hp":47}
const MAGE := {"type":"runner","mage":true,"palette":"CreamCrest","hp":48}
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

static func arcade(queue: Array, wave: int) -> void:
	place(queue,ARCHER,.21)
	if wave >= 2:
		place(queue,THROWER,.16)
		place(queue,MAGE,.48)
		place(queue,{"type":"flyer","hp":28+mini(wave,10)},.36)
		place(queue,{"type":"flyer","hp":28+mini(wave,10)},.72)
	if wave >= 3:
		place(queue,SKELETON,.29)
		place(queue,SKELETON,.62)
		place(queue,{"type":"brute","hp":84+mini(wave,10)*3},.52)
	if wave >= 5:
		place(queue,GUARDIAN,.41)
		place(queue,ARCHER,.81)
	if wave >= 7:
		place(queue,WARLORD,.56)
