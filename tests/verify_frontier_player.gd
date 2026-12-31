extends "res://tools/play_frontier.gd"
## godot --headless --path . --fixed-fps 20 --script res://tests/verify_frontier_player.gd
## The test stages rewards and one breach. The bot still has to navigate,
## draft, preview, rotate and hold each section in a live Frontier session.
const Plan = preload("res://tools/frontier_player/fort_plan.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	open_game()
	await process_frame
	start()
	g.arcade_horde.auto_spawn = false
	g.experience._rng.seed = 123
	check(g.map_id == MAIN.MAP_ID and not g.arcade_horde.infinite_sections,"Frontier with finite stock")
	var plan := builder.plan
	var xp: Node = g.experience
	var supplies := false
	var interrupted := false
	var breach := ""
	var opening := Vector2(0,-4)
	while elapsed < 180:
		var dt := root.get_process_delta_time()
		step(dt)
		await process_frame
		elapsed += dt
		if paused or xp.pending: continue
		plan.survey(g)
		if xp.level == 1 and plan.tower_count == 1:
			check(g.arcade_horde.sections == 0,"No free sections")
			xp._credit(xp.required())
		elif xp.level == 2 and not interrupted and g.build.wall_elapsed > .7:
			check(g.arcade_horde.sections == 5 and plan.tower_count == 2,"First draft gives five walls and a tower")
			interrupted = true
			xp._credit(xp.required())
		elif xp.level == 3 and not supplies:
			check(g.build.wall_site.is_empty() and builder.built == 0,"Reward interrupts construction")
			check(g.arcade_horde.sections in [5,10],"Cancelled hold costs nothing")
			g.arcade_horde.grant_sections(Plan.WALLS.size()+1-g.arcade_horde.sections)
			var f: Node = g.battle_forge
			# Leave enough boosts in the first page to force page switching.
			var held: int = f.cards.filter(func(card): return card is int).size()
			var towers_needed: int = Plan.TOWERS.size()-plan.tower_count-held
			f.grant_boost({"stat":"level"})
			for i in 7: f.grant_boost({"stat":"damage","percent":10})
			f.grant_card(3,towers_needed)
			supplies = true
		elif plan.core_count == Plan.CORE.size() and breach == "":
			var row: Dictionary = plan.occupied[opening]
			check(plan.tower_count == 4,"Finish the inner fort before the outposts")
			breach = row.id
			g.siege._structure_hit(row,{"id":"test"},row.hp)
		elif builder.job.is_empty() and plan.wall_count == Plan.WALLS.size() and plan.tower_count == Plan.TOWERS.size():
			if not xp.boosts.any(func(card): return card.stat=="level"): break
	report()
	check(interrupted and supplies,"Both drafts resolved")
	check(breach != "" and plan.occupied.get(opening,{}).get("id",breach) != breach,"Rebuild the breach")
	check(builder.built == 19 and g.arcade_horde.sections == 0,"One charge per finished wall")
	check(plan.wall_count == 18 and plan.tower_count == 8,"Two wings and inner fort")
	var improved := plan.occupied.values().any(func(row): return xp.LEVELS.level(row.get("forge_id",0))>=2)
	check(improved and not xp.boosts.any(func(card): return card.stat=="level"),"Spend the level card on a built tower")
	for site: Vector2 in Plan.WALLS:
		var piece: Dictionary = plan.occupied.get(site,{})
		check(piece.get("type","") == "wall" and roundi(absf(sin(piece.yaw))) == Plan.turns(site),"Wall orientation at %s" % site)
	for side in [-1,1]:
		check(controls.clear(Vector2(2*side,0),Vector2(10*side,0)),"Walk through the gates")
	print("FRONTIER PLAYER ok=",failures == 0," failures=",failures)
	await finish(0 if failures == 0 else 1)
