extends SceneTree

var failures: PackedStringArray=[]
func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, why: String) -> void:
	if not ok: failures.append(why)

func key(g: Node3D, code: int, shift:=false) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	event.shift_pressed=shift
	g.updating=true
	g._unhandled_input(event)
	g.updating=false

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in ["compact","frontier"]:
		fort._open_live(map_id)
		var g: Node3D=fort.session
		g.updating=false
		var b: Node3D=g.build
		var workers: Node3D=g.hired_builders
		g.position_xz=Vector2(0,3.8)
		key(g,KEY_K)
		check(workers.team.size()==1 and g.progress.coins==0,map_id+": first hire should be free")
		key(g,KEY_K)
		check(workers.team.size()==1 and g.progress.coins==0,map_id+": second hire wrongly available without cash")
		g.progress.coins=40
		g.position_xz=Vector2(0,8.0)
		key(g,KEY_K)
		check(workers.team.size()==1 and g.progress.coins==40,map_id+": remote hire spent cash")
		g.position_xz=Vector2(0,3.8)
		for _i in range(4): key(g,KEY_K)
		check(workers.team.size()==3 and g.progress.coins==24,map_id+": three hires cost/cap")
		var draft:=""
		for p in [Vector2(10,8),Vector2(11,7),Vector2(13,9),Vector2(8,6),Vector2(6,5)]:
			g.position_xz=Vector2(p)+Vector2.DOWN*2.7
			draft=b.stake_blueprint("wall",p,0)
			if not draft.is_empty(): break
		check(draft!="",map_id+": no valid wall location in test")
		if draft=="": continue
		var cost: Dictionary=b.blueprint_remaining(draft)
		var row: Dictionary=b.blueprints[draft]
		g.stock.wood=30
		var initial: int=g.stock.wood
		g.position_xz=Vector2(row.x,row.z)+Vector2.DOWN*1.85
		g.bag.wood=1
		key(g,KEY_E)
		check(g.bag.wood==0,map_id+": host interaction did not apply own bag")
		g.position_xz=Vector2(0,4)
		var started:=false
		for i in range(1250):
			g.tick(.03,Vector2.ZERO)
			for w: Dictionary in workers.team:
				if not Dictionary(w.cargo).is_empty() and Vector2(w.at).distance_to(workers.stash)>2.0: started=true
			if not b.blueprints.has(draft): break
		check(started,map_id+": never observed physical walk carrying inventory")
		check(not b.blueprints.has(draft),map_id+": recruited workers never completed host's blueprint")
		check(g.stock.wood==initial-int(cost.wood)+1,map_id+": worker deliveries spent wrong amount")
		var delivery: bool=g.events.any(func(e): return e.kind=="builderDelivery")
		check(delivery,map_id+": no delivery event")
		print("RECRUIT ",map_id," hires=",workers.team.size()," stock=",g.stock.wood," active=",b.blueprints.size()," delivery=",delivery)
		# Co-op contributes from shared stock. Cancel after a recruit reserves
		# a separate batch and verify the full pre-draft inventory is restored.
		var cancelled:=""
		for p in [Vector2(12,7),Vector2(13,7),Vector2(12,4),Vector2(9,4),Vector2(8,5)]:
			g.position_xz=Vector2(p)+Vector2.DOWN*2.7
			cancelled=b.stake_blueprint("wall",p,0)
			if not cancelled.is_empty(): break
		check(cancelled!="",map_id+": no cancel-test placement")
		if cancelled!="":
			var cancel_row: Dictionary=b.blueprints[cancelled]
			var stock_before: Dictionary=g.stock.duplicate()
			g.crew.set_local(true)
			g.crew.local_keys_armed=true
			var action_at:=Vector2(cancel_row.x,cancel_row.z)+Vector2.DOWN*1.35
			g.crew.at=action_at
			key(g,KEY_SLASH)
			check(int(g.stock.wood)==int(stock_before.wood)-1,map_id+": local second player could not add material")
			g.position_xz=Vector2(0,4)
			var carried:=false
			for i in range(500):
				g.tick(.03,Vector2.ZERO)
				if workers.team.any(func(w): return not Dictionary(w.cargo).is_empty()):
					carried=true
					break
			check(carried,map_id+": no reservation before cancel")
			g.position_xz=action_at
			key(g,KEY_DELETE)
			g.tick(.03,Vector2.ZERO)
			check(not b.blueprints.has(cancelled) and g.stock==stock_before,map_id+": cancel lost delivered or reserved materials")

		fort._leave_live()
		await process_frame
	for f in failures: push_error(f)
	quit(0 if failures.is_empty() else 1)
