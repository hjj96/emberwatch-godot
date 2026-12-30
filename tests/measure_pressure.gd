extends "res://tests/measure_fusions.gd"
## Same player and inputs as measure_fusions. Observe live combat without
## changing targeting, granting resources or fast-forwarding the siege.
## godot --headless --path . --script res://tests/measure_pressure.gd -- 28 balanced
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
var sources := {}
var bosses := {}
var event_index := 0
var tail_event := {}
var at_fort := 0
var at_fire := 0
var fallen := 0
var hits := 0
var wall_hits := 0
var siege_hits := 0
var boss_hits := 0
var disruptions := 0

func _observe_hits() -> void:
	# compact_log keeps the newest half. Resume after the exact last event,
	# including when several identical attacks arrived on the same tick.
	var events: Array=g.events
	if event_index and (event_index>events.size() or not is_same(tail_event,events[event_index-1])):
		event_index=events.size()
		while event_index and not is_same(tail_event,events[event_index-1]): event_index-=1
	for i in range(event_index,events.size()):
		var e: Dictionary=events[i]
		match e.kind:
			"spawn":
				if e.threat==6:
					bosses[e.id]={"skin":e.bestiary,"distance":Vector2(e.at).length(),"hits":0}
				elif ROSTER.UNITS.get(e.bestiary,{}).has("siege"):
					sources[e.id]=true
			"raidHit":
				hits+=1
				if e.type=="wall": wall_hits+=1
				if bosses.has(e.source):
					boss_hits+=1
					bosses[e.source].hits+=1
				elif sources.has(e.source):
					siege_hits+=1
			"bossDisrupted":
				disruptions+=1
	event_index=events.size()
	if event_index: tail_event=events.back()

func _sample_approach() -> void:
	super._sample_approach()
	_observe_hits()
	for foe: Dictionary in g.siege.enemies:
		if foe.hp>0 and bosses.has(foe.id):
			var boss: Dictionary=bosses[foe.id]
			boss.distance=minf(boss.distance,foe.at.length())

func _report(opening: Dictionary, cursor_index: int) -> void:
	super._report(opening,cursor_index)
	_observe_hits()
	print("CONTACT ",previous_wave," near12=",reached_fort-at_fort," near6=",reached_fire-at_fire,
		" hits=",hits," siege=",siege_hits," chief=",boss_hits," wall=",wall_hits,
		" lost=",lost-fallen," disruptions=",disruptions)
	for id: String in bosses.keys():
		var row: Dictionary=bosses[id]
		print("CHIEF ",previous_wave," id=",id," name=",row.skin," gap=",snappedf(row.distance,.1)," hits=",row.hits)
		if not g.siege.enemies.any(func(foe): return foe.id==id and foe.hp>0): bosses.erase(id)
	at_fort=reached_fort
	at_fire=reached_fire
	fallen=lost
	hits=0
	wall_hits=0
	siege_hits=0
	boss_hits=0
	disruptions=0
