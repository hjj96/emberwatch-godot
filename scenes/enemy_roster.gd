extends RefCounted
## Add specialists to authored queues without changing gates, timing or size.
const ARCHER := {"type":"runner","archer":true,"palette":"Crest","hp":40}
const THROWER := {"type":"runner","thrower":true,"palette":"Ash","hp":47}
const MAGE := {"type":"runner","mage":true,"palette":"CreamCrest","hp":48}
const SKELETON := {"type":"runner","bone":true,"hp":50}
const FLYER := {"type":"flyer","hp":29}
const SPIDER := {"type":"brute","hp":93}
const GUARDIAN := {"type":"guardian","hp":116}
const WARLORD := {"type":"champion","warlord":true,"hp":390}

const OPENING_ROSTER := [
	{"type":"runner","palette":"Moss","hp":27},
	SKELETON,
	SPIDER,
	{"type":"orc","palette":"Slate","hp":43},
	GUARDIAN,
	FLYER,
	ARCHER,
	THROWER,
	MAGE,
	{"type":"champion","hp":126},
	WARLORD,
]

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
	# The queue is already sorted by departure. Reserve real slots for the
	# full roster before the live cap can delay the minute's reinforcements.
	var opening_count := mini(queue.size(),OPENING_ROSTER.size())
	for i in opening_count:
		var row: Dictionary=queue[i]
		# The ordinary formation can already have chosen a caster or thrower.
		row.erase("mage")
		row.erase("thrower")
		row.merge(OPENING_ROSTER[i],true)

	var reinforcements := queue.slice(opening_count)
	if reinforcements.is_empty(): return
	place(reinforcements,ARCHER,.21)
	if wave >= 2:
		place(reinforcements,THROWER,.16)
		place(reinforcements,MAGE,.48)
		place(reinforcements,{"type":"flyer","hp":28+mini(wave,10)},.36)
		place(reinforcements,{"type":"flyer","hp":28+mini(wave,10)},.72)
	if wave >= 3:
		place(reinforcements,SKELETON,.29)
		place(reinforcements,SKELETON,.62)
		place(reinforcements,{"type":"brute","hp":84+mini(wave,10)*3},.52)
	if wave >= 4:
		place(reinforcements,ARCHER,.40)
		place(reinforcements,THROWER,.65)
		place(reinforcements,MAGE,.85)
	if wave >= 7:
		place(reinforcements,GUARDIAN,.41)
		place(reinforcements,SPIDER,.69)
		place(reinforcements,ARCHER,.81)
	if wave >= 9:
		place(reinforcements,WARLORD,.56)
