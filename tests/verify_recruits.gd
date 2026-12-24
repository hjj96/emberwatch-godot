extends SceneTree
## Regression test for the retired hire command, personal funding and refunds.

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
		g._set_play_focus(true)
		var b: Node3D=g.build
		var camp:=Vector2(g.data.meta.camp.x,g.data.meta.camp.z)
		for balance in [0,40]:
			g.progress.coins=balance
			for place in [camp+Vector2.DOWN*2.0,camp+Vector2.DOWN*8.0]:
				g.position_xz=place
				for i in 4: key(g,KEY_K)
				check(g.progress.coins==balance,map_id+": K spent money")
		check(not is_instance_valid(g.get("hired_builders")) and g.find_child("HiredViking_*",true,false)==null,map_id+": a builder still spawned")
		var draft:=""
		for p in [Vector2(10,8),Vector2(11,7),Vector2(13,9),Vector2(8,6),Vector2(6,5)]:
			g.position_xz=Vector2(p)+Vector2.DOWN*2.7
			draft=b.stake_blueprint("wall",p,0)
			if not draft.is_empty(): break
		check(draft!="",map_id+": no valid wall location in test")
		if draft=="":
			fort._leave_live()
			await process_frame
			continue
		var cost: Dictionary=b.blueprint_remaining(draft)
		var row: Dictionary=b.blueprints[draft]
		g.stock.wood=30
		g.stock.stone=30
		var initial: Dictionary=g.stock.duplicate()
		var wall_at:=Vector2(row.x,row.z)+Vector2.DOWN*1.85
		g.position_xz=wall_at
		g.bag.wood=1
		key(g,KEY_F)
		check(g.bag.wood==0,map_id+": host interaction did not apply own bag")
		var rest: Dictionary=b.blueprint_remaining(draft)
		g.position_xz=camp+Vector2.DOWN*3.0
		for i in 600: g.tick(.03,Vector2.ZERO)
		check(b.blueprints.has(draft) and b.blueprint_remaining(draft)==rest and g.stock==initial,map_id+": idle blueprint funded automatically")
		check(not g.events.any(func(e): return e.kind in ["builderHired","builderPickup","builderDelivery"]),map_id+": builder event")
		g.position_xz=wall_at
		for i in int(cost.wood)+int(cost.stone)-1: key(g,KEY_F,true)
		check(not b.blueprints.has(draft) and b.records.size()==1,map_id+": solo funding did not finish wall")
		check(g.stock.wood==initial.wood-int(cost.wood)+1 and g.stock.stone==initial.stone-int(cost.stone),map_id+": wrong material cost")
		# An intentional second human can contribute, then leave without
		# leaving behind an AI actor or an inventory reservation.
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
			g.crew.set_local(false)
			check(not is_instance_valid(g.crew.model) and not is_instance_valid(g.companion),map_id+": automatic worker after leaving")
			g.position_xz=action_at
			key(g,KEY_DELETE)
			g.tick(.03,Vector2.ZERO)
			check(not b.blueprints.has(cancelled) and g.stock==stock_before,map_id+": cancel lost player contribution")

		print("SOLO BUILD ",map_id," stock=",g.stock," active=",b.blueprints.size()," wallet=",g.progress.coins," failures=",failures.size())
		fort._leave_live()
		await process_frame
	for f in failures: push_error(f)
	quit(0 if failures.is_empty() else 1)
