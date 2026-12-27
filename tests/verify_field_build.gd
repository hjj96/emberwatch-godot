extends "res://tests/verify_tower_fusion.gd"
## Hotbar previews, opening guidance, elemental placement and the wall key.
const TOWERS := [1,2,3,4,5,11,14,51]
const START := Vector2(4,9.3)

func _start(fort: Node3D, full: bool) -> void:
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	var forge: Node = g.battle_forge
	_check(forge.starter_id in [1,2,3] and forge.hand.size()==1 and forge.card_count(forge.starter_id)==1,"one starter")
	forge.clear_hand()
	if full:
		for id in TOWERS: forge.grant_card(id)
		# Boosts are for upgrading a rig, never ground shortcuts.
		forge.grant_boost({"stat":"damage","percent":15})
	g.tick(.1,Vector2.ZERO)
	g.message_until = g.now
	_view(START,.43)

func _pick(index: int) -> void:
	var distance: float = g.distance
	_key(g.battle_forge.HOTKEYS[index])
	_check(g.distance==distance and not g.melee_held and g.contact_at<0,"selection leaked into attack or zoom")

func _fine_turn(button: MouseButton) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = root.get_visible_rect().get_center()
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event,true)

func _starter_hint() -> void:
	var forge: Node = g.battle_forge
	forge.starter_id = 2
	forge.grant_card(2)
	_pick(0)
	g.build.preview()
	_mouse(MOUSE_BUTTON_LEFT)
	g._update_hud()
	_check(g.build.records.size()==1 and g.prompt.text.contains("Катапульта") and
		g.prompt.text.contains("4,7 м") and g.prompt.text.contains("топором"),"starter explains minimum range and lone ground targets")
	await _capture("starter-catapult")
	for tick in 184: g.tick(.025,Vector2.ZERO)
	g._update_hud()
	_check(not g.prompt.text.contains("топором"),"starter hint expired")

func _preview_all() -> void:
	var forge: Node = g.battle_forge
	var b: Node3D = g.build
	var stock: Dictionary = forge.hand.duplicate()
	var reserve: float = g.arcade_horde.sections
	for index in TOWERS.size():
		var id: int = TOWERS[index]
		if index==0: await _capture("build-full")
		_pick(index)
		if not _check(not paused and forge.pending.get("id")==id and
			b.ghost.visible and b.ghost_paint==1 and b.ghost_key.ends_with("/forge/%d"%id) and
			b.records.is_empty() and forge.hand==stock and g.arcade_horde.sections==reserve,"preview only %d"%id): return
		if id>3: _check(b.ghost.scene_file_path=="res://assets/forge/preview/%d.glb"%id,"elemental model %d"%id)
		_mouse(MOUSE_BUTTON_RIGHT)
		_check(b.selected=="" and not b.ghost.visible and forge.pending.is_empty() and
			forge.hand==stock and b.records.is_empty() and g.arcade_horde.sections==reserve,"cancel %d"%id)

func _elemental() -> void:
	var forge: Node = g.battle_forge
	var b: Node3D = g.build
	var stock: Dictionary = forge.hand.duplicate()
	var reserve: float = g.arcade_horde.sections
	_pick(7)
	var first: Vector3 = b.ghost.position
	_view(Vector2(0,5.3),.43)
	b.preview()
	_mouse(MOUSE_BUTTON_LEFT)
	_check(b.ghost_paint==0 and forge.pending.get("id")==51 and forge.hand==stock and
		g.arcade_horde.sections==reserve and b.records.is_empty(),"a blocked click spent or cancelled the elemental card")
	_view(START+Vector2.RIGHT*2,.43)
	var zoom: float = g.distance
	_key(KEY_R)
	b.preview()
	g._update_hud()
	var site: Vector3 = b.ghost.position
	_check(first.distance_to(site)>1.9 and b.ghost_paint==1 and is_equal_approx(g.distance,zoom) and
		is_zero_approx(angle_difference(b.ghost.rotation.y,-PI*.5)) and g.field_hud._active_slot==8,"move and rotate ice ballista")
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
		forge.hand==stock and g.arcade_horde.sections==reserve,"place for exactly one elemental card"): return
	var rig: Dictionary = b.records.values().front()
	_check(rig.forge_id==51 and Vector2(rig.x,rig.z).is_equal_approx(Vector2(site.x,site.z)) and
		is_zero_approx(angle_difference(rig.yaw,deg_to_rad(37))) and
		is_zero_approx(angle_difference(rig.node.rotation.y,facing)),"placed model matches preview")

func _sections(full: bool) -> void:
	var kind := "wall"
	var x := 1
	var b: Node3D = g.build
	var stock: Dictionary = g.battle_forge.hand.duplicate()
	var count: int = b.records.size()
	g.arcade_horde.sections = 0
	g.arcade_horde.updated = -10.0
	g.message_until = g.now
	_view(Vector2(x,9.3),.43)
	if not full: await _capture("build-empty")
	_key(KEY_2)
	if full:
		_check(is_equal_approx(b.rotation_index,37.0/90.0),"fine angle kept when switching to walls")
		for i in 7: _fine_turn(MOUSE_BUTTON_WHEEL_UP)
		for i in 2: _mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(is_zero_approx(b.rotation_index),"horizontal wall")
	b.preview()
	if not _check(b.selected==kind and b.ghost.visible and
		g.battle_forge.pending.is_empty() and b.last_hint.contains("Нет секций"),"unfunded preview "+kind): return
	_mouse(MOUSE_BUTTON_LEFT)
	_check(b.records.size()==count and g.arcade_horde.sections==0 and b.selected==kind,"empty stock "+kind)
	g.arcade_horde.sections = 2
	for i in 2:
		_view(Vector2(x+2*i,9.3),.43)
		b.preview()
		_hold_wall(3.0)
		if not _check(b.records.size()==count+i+1 and b.records.values().back().type==kind and
			b.selected==kind and b.ghost.visible and g.arcade_horde.sections==1-i and g.battle_forge.hand==stock,
			"repeat placement %s #%d / %s"%[kind,i+1,g.message]): return
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(b.selected=="" and not b.ghost.visible and b.records.size()==count+2,"end chain "+kind)

func _left(down: bool) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=root.get_visible_rect().get_center()
	event.pressed=down
	root.push_input(event,true)

func _hold_wall(seconds: float) -> void:
	_left(true)
	g.build.tick_wall(seconds)
	_left(false)

func _wall_progress() -> void:
	g.arcade_horde.grant_sections(5)
	var b: Node3D=g.build
	_key(KEY_2)
	b.preview()
	g._update_hud()
	var site: Vector3=b.ghost.position
	var stock: float=g.arcade_horde.sections
	_check(b.last_hint=="" and g.prompt.text.contains("3 секунды"),"wall hold hint")
	_hold_wall(2.999)
	b.preview()
	b.tick_wall(.5)
	_check(b.wall_site.is_empty() and b.ghost_paint==1 and g.crosshair.hold==0 and
		g.arcade_horde.sections==stock and b.records.is_empty(),"released at 2.999 seconds")
	_left(true)
	b.tick_wall(.5)
	_mouse(MOUSE_BUTTON_RIGHT)
	_left(false)
	_check(b.selected=="" and b.wall_site.is_empty(),"right click cancels wall")
	_key(KEY_2)
	_left(true)
	b.tick_wall(.5)
	_key(KEY_ESCAPE)
	_check(paused and b.wall_site.is_empty() and g.crosshair.hold==0,"pause cancels wall")
	_key(KEY_ESCAPE)
	_left(false)
	_left(true)
	g._set_play_focus(false)
	g._set_play_focus(true)
	_left(false)
	_check(b.wall_site.is_empty(),"focus loss cancels wall")
	_left(true)
	b.tick_wall(2.9)
	g.arcade_horde.sections=0
	b.tick_wall(.1)
	_left(false)
	_check(g.arcade_horde.sections==0 and b.records.is_empty(),"final stock check")
	g.arcade_horde.sections=stock
	_left(true)
	b.tick_wall(.5)
	_mouse(MOUSE_BUTTON_RIGHT)
	_left(false)
	_check(b.selected=="" and b.wall_site.is_empty() and b.records.is_empty() and g.arcade_horde.sections==stock,
		"right click cancels without paying")
	_key(KEY_2)
	_left(true)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_key(KEY_R)
	_view(START+Vector2.RIGHT*2,.43)
	b.preview()
	_check(b.ghost.position.is_equal_approx(site) and b.rotation_index==0.0,"hold locks position and rotation")
	_view(START,.43)
	# Run the actual game and input update, with no synthetic release until after completion.
	for i in range(1,181):
		g._physics_process(1.0/60)
		if i in [45,90,135,179]:
			var progress:=i/180.0
			_check(b.records.is_empty() and g.arcade_horde.sections==stock and b.ghost_paint==b.WALL_RISING and
				is_equal_approx(g.crosshair.hold,progress) and is_equal_approx(b.wall_paint.get_shader_parameter("progress"),progress)
				and not g.melee_held and g.contact_at<0,"wall in progress frame %d"%i)
			if i==90: _check(g.prompt.text.contains("50%"),"halfway feedback")
			if i!=179: await _capture("wall-"+str(i))
	if not _check(b.records.size()==1 and g.arcade_horde.sections==stock-1 and b.wall_site.is_empty() and
		b.selected=="wall" and g.crosshair.hold==0.0 and not b.ghost.visible and
		g.prompt.text.contains("Стена построена"),"one section at three seconds"): return
	await _capture("wall-complete")
	_view(START+Vector2.RIGHT*2,.43)
	b.preview()
	_check(b.ghost.visible and b.ghost_paint==1,"ready for next section")
	b.tick_wall(3.0)
	_left(false)
	_check(b.records.size()==1 and g.arcade_horde.sections==stock-1,"continued hold placed twice")
	_left(true)
	b.tick_wall(2.9)
	var other: String=g.arcade_horde.place("wall",b.aim_point())
	g.arcade_horde.sections=stock
	b.tick_wall(.1)
	_left(false)
	_check(other!="" and b.records.size()==2 and g.arcade_horde.sections==stock,"site became blocked before completion")
	_mouse(MOUSE_BUTTON_RIGHT)
	_view(START,.43)
	await _capture("wall-finished")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	_start(fort,false)
	await _starter_hint()
	fort._leave_live()
	await process_frame
	_start(fort,false)
	await _wall_progress()
	fort._leave_live()
	await process_frame
	for full in [false,true]:
		_start(fort,full)
		if full:
			await _preview_all()
			await _elemental()
		await _sections(full)
		fort._leave_live()
		await process_frame
	fort.queue_free()
	await process_frame
	print("FIELD BUILD Frontier 8 previews, ice ballista, stone wall errors=",errors)
	quit(1 if errors else 0)
