extends "res://tests/measure_frontier.gd"
## Real first hit and draft at all six sites from the design audit.
## Use -- all for the extra ten ballista/cannon sites. No scripted kills.
const SITES := [Vector2(0,-4),Vector2(-4,0),Vector2(4,0),Vector2(0,4),Vector2(-4,-4),Vector2(4,-4)]
var errors := 0
var cases := 0

func _run() -> void:
	run_seed=28
	var all_sites:=OS.get_cmdline_user_args().has("all")
	for starter in [2,1,3]:
		for site: Vector2 in SITES:
			if starter!=2 and site!=SITES[0] and not all_sites: continue
			await _opening(starter,site)
	print("OPENINGS Frontier sites=",cases," errors=",errors)
	quit(1 if errors else 0)

func _opening(starter: int, site: Vector2) -> void:
	seed(run_seed)
	var camera:=Camera3D.new()
	root.add_child(camera)
	g=preload("res://scenes/live.gd").new()
	root.add_child(g)
	g.open(MAIN.MAP_ID,camera,false)
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.experience._rng.seed=run_seed
	g.arcade_horde.route_seed=run_seed
	var forge: Node=g.battle_forge
	forge.clear_hand()
	forge.starter_id=starter
	forge.grant_card(starter)
	sites.assign([site])
	next_action=0
	next_build=0
	next_site=Vector2.INF
	move=Vector2.ZERO
	opened=0
	var first:=0.0
	var contacts:=0
	var fingerprint:=0
	var draft:=0.0
	var step:=1.0/Engine.physics_ticks_per_second
	while g.now<26 and g.siege.phase in ["wave","prep"]:
		if g.now>=next_action:
			# Let each starter take its own first shot. Otherwise the axe
			# can kill both scouts outside a rear catapult's reduced range.
			mode="casual" if first==0. else "active"
			_decide()
			next_action=g.now+.2
		g.tick(step,move,true)
		var record: RefCounted=g.arcade_horde.record
		if record.hits.has(starter) and first==0:
			first=g.siege.assault_time()
			contacts=record.hits[starter]
			fingerprint=record.cue.get("tower",0)
		if g.experience.pending:
			draft=g.siege.assault_time()
			break
	cases+=1
	print("OPENING starter=",starter," at=",site," contact=",snappedf(first,.01),
		" hits=",contacts," draft=",snappedf(draft,.01)," fire=",g.siege.fire)
	if opened!=1 or first<=0 or first>20 or fingerprint!=starter or (starter==2 and contacts<2) or draft<=first or draft>25:
		push_error("Check the opener for starter %d at %s"%[starter,site])
		errors+=1
	g.queue_free()
	camera.queue_free()
	await process_frame
	await process_frame
