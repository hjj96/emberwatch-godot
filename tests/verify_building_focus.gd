extends SceneTree
## --script res://tests/verify_building_focus.gd
## Set EMBERWATCH_CAPTURE_DIR for screenshots of both cameras on Frontier.
const STEP := .025
const WALL := Vector2(1,4)
const FENCE := Vector2(3,4)
const RIG := Vector2(-4,4)
var g: Node3D
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> bool:
	if not ok:
		errors += 1
		push_error("Building focus / " + what)
	return ok

func _key(code: Key, echo := false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		event.echo = down and echo
		root.push_input(event,true)

func _look(at: Vector2, id: String) -> void:
	g.position_xz = at
	g._update_view(STEP,true)
	g._update_hud()
	var center: Vector2 = root.get_visible_rect().get_center()
	_check(g.crosshair.is_visible_in_tree() and g.crosshair.get_global_rect().get_center().distance_to(center)<.6,
		"dot moved from screen center")
	_check(g.build.focused_id==id,"expected '%s', got '%s' at %s"%[id,g.build.focused_id,at])
	var hint: Label = g.crosshair.hint
	_check(hint.is_visible_in_tree()==(id!=""),"hint visibility at "+str(at))
	if id=="": return
	var row: Dictionary = g.build.records[id]
	var title: String = g.battle_forge._rig_name(row)
	_check(hint.text.contains(title) and hint.text.contains("Del") and hint.text.contains("Разобрать"),
		"%s not identified in hint '%s'"%[title,hint.text])
	if row.hp<row.max_hp: _check(hint.text.contains("J"),"missing repair action for "+title)

func _capture(view: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join("focus-"+view+".png"))==OK,"save "+view)

func _camera(index: int) -> void:
	_key(KEY_F3)
	_check(paused and g.engineering.opened,"engineering panel")
	_key(KEY_J)
	_key(KEY_DELETE)
	var option: OptionButton = g.engineering.picks.camera
	option.select(index)
	option.item_selected.emit(index)
	_key(KEY_F3)
	_check(not paused and g.tactical_siege()==(index==0),"camera switch")

func _sections() -> void:
	g.position_xz = Vector2(2,6)
	var a: String = g.arcade_horde.place("wall",WALL)
	var b: String = g.arcade_horde.place("fence",FENCE)
	if not _check(a!="" and b!="","adjacent sections"): return
	var wall: Dictionary = g.build.records[a]
	var fence: Dictionary = g.build.records[b]
	wall.hp -= 10
	fence.hp -= 10
	var balance: int = g.progress.coins
	_look(WALL+Vector2.DOWN*2,a)
	await _capture("top")
	_key(KEY_DELETE,true)
	_check(wall.hp==wall.max_hp-10,"held Delete demolished a section")
	_key(KEY_J)
	_key(KEY_J)
	_check(wall.hp==wall.max_hp and fence.hp==fence.max_hp-10 and g.progress.coins==balance-1,
		"second repair targeted damaged neighbor or charged twice")
	# Between an input event and the next HUD update, never redirect Delete.
	g.position_xz = FENCE+Vector2.DOWN*2
	g._update_view(STEP,true)
	_key(KEY_DELETE)
	_check(wall.hp==wall.max_hp and fence.hp==fence.max_hp-10,"stale selection")
	_look(FENCE+Vector2.DOWN*2,b)
	_check(g.readout.text.contains("%d монет"%(balance-1)),"wallet after repair")
	_camera(1)
	_check(fence.hp==fence.max_hp-10 and g.progress.coins==balance-1,"J or Delete passed through F3")
	g.yaw = PI
	g.pitch = .68
	_look(FENCE+Vector2.DOWN*2,"")
	_key(KEY_J)
	_key(KEY_DELETE)
	_check(fence.hp==fence.max_hp-10,"interacted behind player")
	g.yaw = 0.0
	g.pitch = .34 # Center ray passes through the fence, but the hero is too far.
	_look(FENCE+Vector2.DOWN*5,"")
	_key(KEY_J)
	_key(KEY_DELETE)
	_check(fence.hp==fence.max_hp-10 and g.progress.coins==balance-1,"interacted out of reach")
	g.pitch = .68
	_look(FENCE+Vector2.DOWN*2,b)
	await _capture("third")
	var event_start: int = g.events.size()
	_key(KEY_DELETE)
	_key(KEY_DELETE)
	_check(fence.hp==0 and wall.hp==wall.max_hp and g.progress.coins==balance-1,"Delete affected another section or wallet")
	var changes: Array = g.events.slice(event_start)
	_check(changes.filter(func(e): return e.kind=="dismantled" and e.target==b).size()==1 and
		not changes.any(func(e): return e.kind in ["raidHit","breach"]),"manual removal reported as enemy damage or duplicated")
	_look(FENCE+Vector2.DOWN*2,"")
	var replacement: String = g.arcade_horde.place("fence",FENCE)
	if not _check(replacement!="" and replacement!=b,"rebuild before rubble cleanup"): return
	g.now += .7
	g.arcade_horde.tick()
	await process_frame
	_check(not g.build.records.has(b) and not is_instance_valid(fence.node) and g.build.records.has(replacement),
		"cleanup left old model or erased replacement")
	_look(FENCE+Vector2.DOWN*2,replacement)
	_key(KEY_DELETE)
	_camera(0)
	_look(WALL+Vector2.DOWN*2,a)
	_key(KEY_DELETE)
	_check(wall.hp==0,"cannot dismantle full-health wall from above")

func _rigs() -> void:
	var forge: Node = g.battle_forge
	var hero := RIG+Vector2.DOWN*2
	g.position_xz = hero
	for kind in ["turret","catapult","cannon","forge"]:
		var id: String
		if kind=="forge":
			forge.hand.F = 1
			forge._submit(".F..B....",7,false)
			if not _check(forge.place(RIG,0) and forge.pending.is_empty(),"F4 placement"): return
			id = g.build.records.keys().back()
			_check(g.build.records[id].forge_id==7,"wrong recipe")
		else:
			id = g.arcade_horde.place(kind,RIG)
			if not _check(id!="","place "+kind): return
		var row: Dictionary = g.build.records[id]
		var cards: Dictionary = forge.hand.duplicate()
		var balance: int = g.progress.coins
		row.hp -= 1
		_look(hero,id)
		_key(KEY_J)
		_check(row.hp==row.max_hp and g.progress.coins==balance-1,"repair "+kind)
		_look(hero,id)
		_key(KEY_DELETE)
		_check(row.hp==0 and g.progress.coins==balance-1 and forge.hand==cards,"remove "+kind+" without refund")
		_look(hero,"")

func _catalog() -> void:
	var forge: Node = g.battle_forge
	g.arcade_horde.infinite_gold = true
	var seen := {}
	for recipe in forge.combat.rules.patterns:
		var layout: String = recipe.row.grid.replace("*","P")
		var id: String = g.arcade_horde.place(forge.BASES[layout[4]],RIG)
		if not _check(id!="","place catalog rig "+str(recipe.row.id)): return
		var rig: Dictionary = g.build.records[id]
		rig.forge_board = layout
		rig.forge_id = recipe.row.id
		rig.forge_alternate = recipe.alternate
		forge.combat.fit_model(rig)
		seen[rig.forge_id] = true
		rig.hp -= 1
		_look(RIG+Vector2.DOWN*2,id)
		_key(KEY_J)
		_check(rig.hp==rig.max_hp,"catalog repair "+str(rig.forge_id))
		_key(KEY_DELETE)
		_check(rig.hp==0,"catalog dismantle "+str(rig.forge_id))
		if seen.size()%10==0:
			g.now += .7
			g.arcade_horde.tick()
			await process_frame
	_check(seen.size()==forge.combat.rules.catalog.size(),"missing forge models")
	print("Building focus / unique forge models ",seen.size())

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.progress.coins = 200
	await _sections()
	_check(g.siege.begin(),"start wave")
	_rigs()
	await _catalog()
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("BUILDING FOCUS Frontier, two cameras, adjacent sections, rigs and F4, errors=",errors)
	quit(1 if errors else 0)
