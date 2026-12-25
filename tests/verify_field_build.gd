extends "res://tests/verify_tower_fusion.gd"
## Ground F menu, including paid sections after the last available tower.
const TOWERS := [1,2,3,4,5,11,14,51]
const DIGITS := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9,KEY_0]
const START := Vector2(4,9.3)

func _start(fort: Node3D, full: bool) -> void:
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	var forge: Node = g.battle_forge
	_check(forge.starter_id in [1,2,3] and forge.hand.size()==1 and forge.card_count(forge.starter_id)==1,"one starter")
	forge.hand.clear()
	if full:
		for id in TOWERS: forge.grant_card(id,2)
		# Boosts are for upgrading a rig, never ground shortcuts.
		g.experience.boosts.append({"stat":"damage","percent":15})
	g.tick(.1,Vector2.ZERO)
	g.message_until = g.now
	_view(START,.43)

func _menu(full: bool) -> bool:
	_key(KEY_F)
	return _check(not paused and g.fusion.opened and g.fusion.is_visible_in_tree() and
		g.fusion.target_id=="" and g.fusion.page_count()==1 and g.fusion.boost_cards.is_empty() and
		g.fusion.keys==(TOWERS if full else []),"F ground menu with %d tower types"%g.fusion.keys.size())

func _fine_turn(button: MouseButton) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = root.get_visible_rect().get_center()
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event,true)

func _preview_all() -> void:
	var forge: Node = g.battle_forge
	var b: Node3D = g.build
	var stock: Dictionary = forge.hand.duplicate()
	var gold: float = g.progress.coins
	for index in TOWERS.size():
		var id: int = TOWERS[index]
		if not _menu(true): return
		if index==0: await _capture("build-full")
		_key(DIGITS[index])
		if not _check(not g.fusion.opened and not paused and forge.pending.get("id")==id and
			b.ghost.visible and b.ghost_paint==1 and b.ghost_key.ends_with("/forge/%d"%id) and
			b.records.is_empty() and forge.hand==stock and g.progress.coins==gold,"preview only %d"%id): return
		if id>3: _check(b.ghost.scene_file_path=="res://assets/forge/preview/%d.glb"%id,"elemental model %d"%id)
		_mouse(MOUSE_BUTTON_RIGHT)
		_check(b.selected=="" and not b.ghost.visible and forge.pending.is_empty() and
			forge.hand==stock and b.records.is_empty() and g.progress.coins==gold,"cancel %d"%id)

func _elemental() -> void:
	var forge: Node = g.battle_forge
	var b: Node3D = g.build
	var stock: Dictionary = forge.hand.duplicate()
	var gold: float = g.progress.coins
	if not _menu(true): return
	_key(KEY_8)
	var first: Vector3 = b.ghost.position
	_view(Vector2(0,5.3),.43)
	b.preview()
	_mouse(MOUSE_BUTTON_LEFT)
	_check(b.ghost_paint==0 and forge.pending.get("id")==51 and forge.hand==stock and
		g.progress.coins==gold and b.records.is_empty(),"a blocked click spent or cancelled the elemental card")
	_view(START+Vector2.RIGHT*2,.43)
	var zoom: float = g.distance
	_key(KEY_R)
	b.preview()
	g._update_hud()
	var site: Vector3 = b.ghost.position
	_check(first.distance_to(site)>1.9 and b.ghost_paint==1 and is_equal_approx(g.distance,zoom) and
		is_zero_approx(angle_difference(b.ghost.rotation.y,-PI*.5)) and g.field_hud._active_id==51,"move and rotate ice ballista")
	for i in 4: _mouse(MOUSE_BUTTON_WHEEL_UP)
	for i in 7: _fine_turn(MOUSE_BUTTON_WHEEL_DOWN)
	b.preview()
	g._update_hud()
	var facing: float = b.ghost.rotation.y
	_check(b.ghost.position.is_equal_approx(site) and b.ghost_paint==1 and is_equal_approx(g.distance,zoom) and
		is_zero_approx(angle_difference(facing,-deg_to_rad(37))) and g.prompt.text.contains(" 37°"),"ice ballista fine rotation")
	await _capture("build-ice-preview")
	_mouse(MOUSE_BUTTON_LEFT)
	stock[forge.card_key(51)]-=1
	if not _check(b.records.size()==1 and forge.pending.is_empty() and b.selected=="" and not b.ghost.visible and
		forge.hand==stock and g.progress.coins==gold,"place for exactly one elemental card"): return
	var rig: Dictionary = b.records.values().front()
	_check(rig.forge_id==51 and Vector2(rig.x,rig.z).is_equal_approx(Vector2(site.x,site.z)) and
		is_zero_approx(angle_difference(rig.yaw,deg_to_rad(37))) and
		is_zero_approx(angle_difference(rig.node.rotation.y,facing)),"placed model matches preview")

func _paid(full: bool, kind: String, price: int, code: Key, x: int) -> void:
	var b: Node3D = g.build
	var stock: Dictionary = g.battle_forge.hand.duplicate()
	var count: int = b.records.size()
	g.progress.coins = price-1
	g.arcade_horde.updated = -10.0
	g.message_until = g.now
	_view(Vector2(x,9.3),.43)
	if not _menu(full): return
	if not full and kind=="fence": await _capture("build-empty")
	_key(code)
	_check(is_zero_approx(b.rotation_index),"horizontal section "+kind)
	if kind=="fence":
		# Shift must also keep wooden sections on the four grid headings.
		_fine_turn(MOUSE_BUTTON_WHEEL_DOWN)
		_check(is_equal_approx(b.rotation_index,1.0),"fence used tower fine rotation")
		_fine_turn(MOUSE_BUTTON_WHEEL_UP)
		_check(is_zero_approx(b.rotation_index),"fence did not return to horizontal")
	b.preview()
	if not _check(not g.fusion.opened and b.selected==kind and b.ghost.visible and
		g.battle_forge.pending.is_empty() and b.last_hint.contains("Не хватает"),"unfunded preview "+kind): return
	_mouse(MOUSE_BUTTON_LEFT)
	_check(b.records.size()==count and g.progress.coins==price-1 and b.selected==kind,"insufficient funds "+kind)
	g.progress.coins = 2*price
	for i in 2:
		_view(Vector2(x+2*i,9.3),.43)
		b.preview()
		_mouse(MOUSE_BUTTON_LEFT)
		if not _check(b.records.size()==count+i+1 and b.records.values().back().type==kind and
			b.selected==kind and b.ghost.visible and g.progress.coins==(1-i)*price and g.battle_forge.hand==stock,
			"repeat placement %s #%d / %s"%[kind,i+1,g.message]): return
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(b.selected=="" and not b.ghost.visible and b.records.size()==count+2,"end chain "+kind)

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for full in [false,true]:
		_start(fort,full)
		if full:
			await _preview_all()
			await _elemental()
		await _paid(full,"fence",5,KEY_9 if full else KEY_1,-5)
		await _paid(full,"wall",9,KEY_0 if full else KEY_2,1)
		fort._leave_live()
		await process_frame
	fort.queue_free()
	await process_frame
	print("FIELD BUILD Frontier 8 previews, ice ballista, paid 1/2 and 9/0 errors=",errors)
	quit(1 if errors else 0)
