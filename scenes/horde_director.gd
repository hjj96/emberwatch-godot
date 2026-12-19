extends RefCounted
## Changes the live Normal roster without mutating the authored web reference.
## Creator and Fort Test retain their handcrafted sandbox scenarios.
const OPENING_SIZES := [50, 54, 57]
const FULL_SIZE := 60
const ACTIVE_CAPS := [50, 54, 56, 58]

static func plan(reference: Dictionary, wave: int) -> Dictionary:
	var result := reference.duplicate(true)
	var authored: Array = reference.queue
	var target: int = OPENING_SIZES[wave-1] if wave <= OPENING_SIZES.size() else FULL_SIZE
	result.cap = ACTIVE_CAPS[mini(wave-1, ACTIVE_CAPS.size()-1)]
	var queue: Array = []
	if authored.size() <= target:
		queue.assign(result.queue)
		var routes: Array = reference.routes
		var ranks := {}
		for row in queue:
			ranks[row.portal] = int(ranks.get(row.portal, 0)) + 1
		var start := 5.25 if wave == 1 else float(queue.back().startAt) + .75
		for i in range(target - queue.size()):
			var group := floori(float(i)/5.0)
			var portal: int = int(routes[group % routes.size()])
			var rank: int = int(ranks.get(portal, 0))
			var extra := {"type":"runner", "portal":portal, "rank":rank, "march":true,
				"startAt":start + group * 1.08 + (i % 5) * .14}
			if wave == 1: extra.hp = 18
			if wave >= 2 and i % 11 == 8: extra.bone = true
			queue.append(extra)
			ranks[portal] = rank + 1
		queue.sort_custom(func(a,b): return float(a.startAt)<float(b.startAt))
	else:
		var selected := {}
		var seen := {}
		for i in authored.size():
			var row: Dictionary = authored[i]
			if not seen.has(row.portal):
				selected[i] = true
				seen[row.portal] = true
		# Protect distinctive threats and resource drops before downsampling rank-and-file foes.
		for role in ["champion","mage","thrower","shard","flyer","bone","brute"]:
			var matches: Array[int] = []
			for i in authored.size():
				var row: Dictionary = authored[i]
				if not selected.has(i) and (String(row.type)==role or bool(row.get(role,false))):
					matches.append(i)
			var quota := 7 if role in ["bone","brute"] else 5
			var count := mini(mini(matches.size(),quota),target-selected.size())
			for i in count:
				selected[matches[floori((i+.5)*matches.size()/count)]]=true
		var regular: Array[int] = []
		for i in authored.size():
			if not selected.has(i): regular.append(i)
		var remainder := target-selected.size()
		for i in remainder:
			selected[regular[floori((i+.5)*regular.size()/remainder)]]=true
		var ranks := {}
		for i in authored.size():
			if not selected.has(i): continue
			var old: Dictionary = authored[i]
			var row := old.duplicate()
			# Preserve opening rhythm and attack directions, but compress the longest tail.
			row.startAt = snappedf(.35 + (float(old.startAt)-.35)*.86, .001)
			row.rank = int(ranks.get(row.portal,0))
			row.march = true
			ranks[row.portal] = int(row.rank)+1
			queue.append(row)
		if reference.has("flank"):
			var first_flank := -1
			for i in queue.size():
				if queue[i].portal==reference.flank.index:
					first_flank=i
					break
			if first_flank>1:
				result.flank.warnAfter = maxi(1,first_flank-4)
			else:
				result.erase("flank")
	result.queue = queue
	return result
