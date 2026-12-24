extends SceneTree
## Multiple squads can reuse one portal. Their effects must follow actual
## spawns and never restart or anticipate a squad held at the living cap.

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var game: Node3D=preload("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var passed:=true
	for map in [preload("res://scenes/main_mode.gd").MAP_ID]:
		game._open_live(map)
		var g: Node3D=game.session
		g.updating=false
		g.engineering.spawn_switch.button_pressed=true
		var raid: Node3D=g.siege
		var rift: Node3D=raid.rifts
		raid.wave=2
		raid.begin()
		var started_at: float=raid.elapsed
		var base: Dictionary=raid.opening.queue.front()
		var gate:=int(base.get("gate",base.portal))
		var queue: Array[Dictionary]=[]
		for data in [[.10,0],[1.50,1],[1.64,1]]:
			var entry: Dictionary=base.duplicate()
			entry.startAt=started_at+data[0]
			entry.raid_pack=data[1]
			queue.append(entry)
		raid.opening={"queue":queue,"cap":1}
		raid.tick(.11)
		var first: float=rift.arrived.get(gate,-1.0)
		var opened: bool=first>started_at and rift.slots[gate].sweep.visible
		if raid.enemies.is_empty(): push_error("First packet did not spawn"); quit(1); return
		for _i in 35: raid.tick(.04)
		var waits: bool=raid.spawn_index==1 and not rift.slots[gate].sweep.visible and rift.reinforcement_times.is_empty()
		raid.enemies.front().node.queue_free()
		raid.enemies.front().hp=0
		raid.tick(.07)
		var impulse: float=rift.reinforcement_times.get(gate,-1.0)
		var pulses: bool=raid.spawn_index==2 and impulse>started_at+1.5 and rift.slots[gate].sweep.visible and rift.arrived[gate]==first
		if raid.enemies.is_empty(): push_error("Second packet did not spawn"); quit(1); return
		raid.enemies.front().node.queue_free()
		raid.enemies.front().hp=0
		raid.tick(.19)
		var no_replay: bool=raid.spawn_index==3 and rift.reinforcement_times.get(gate,-2.0)==impulse
		raid.tick(.70)
		var faded: bool=rift.slots[gate].base.visible and not rift.slots[gate].sweep.visible
		rift.reset()
		var reset: bool=rift.observed_packets.is_empty() and rift.reinforcement_times.is_empty() and rift.observed_spawns==0
		var ok:=opened and waits and pulses and no_replay and faded and reset
		passed=passed and ok
		print("PACKET RIFT ",map," opened=",opened," held=",waits," impulse=",pulses," no_replay=",no_replay," faded=",faded," reset=",reset," ok=",ok)
		game._leave_live()
		await process_frame
	quit(0 if passed else 1)
