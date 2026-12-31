extends SceneTree
## --script res://tests/verify_tower_fusion.gd
## Set EMBERWATCH_CAPTURE_DIR to save the in-game placement and fusion views.
const AT := Vector2(-4, 4)
const AIM := AT + Vector2.DOWN*2
const OTHER := Vector2(0, 6)
var g: Node3D
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error("Tower fusion / " + message)
	return ok

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _mouse(code: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = code
		event.position = root.get_visible_rect().get_center()
		event.pressed = down
		root.push_input(event, true)

func _view(at: Vector2, pitch := .68, yaw := 0.0) -> void:
	g.position_xz = at
	g.yaw = yaw
	g.pitch = pitch
	g._update_view(.016, true)
	g._update_hud()

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	g.set_process_unhandled_input(false)
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join("fusion-"+tag+".png")) == OK, "save "+tag)
	g.set_process_unhandled_input(true)

func _check_icons(gray: Array, context: String) -> void:
	var hud: Control = g.field_hud
	for i in hud.inventory.size():
		var card = hud.inventory[i]
		if card is int:
			var icon: Texture2D = hud._tower_icon(i)
			if gray.has(i):
				_check(icon is ImageTexture and icon.get_format()==Image.FORMAT_LA8,context+" expected gray "+str(i))
			else:
				_check(icon==load("res://assets/forge/%d.webp" % card),context+" expected color "+str(i))

func _place_reward() -> Dictionary:
	var xp: Node = g.experience
	xp.award_kill()
	if not _check(xp.xp == 220 and xp.pending == 0, "early level reward"): return {}
	xp.award_kill()
	if not _check(xp.xp == 88 and xp.pending == 1 and xp.choices.size() == 4, "four level-up choices"): return {}
	# Fix the offered tower so the input test is independent of draft RNG.
	var slot: int = xp.choices.find_custom(func(card): return card.stat == "base")
	if not _check(slot >= 0, "missing tower choice"): return {}
	xp.choices[slot].kind = "turret"
	xp.choices[slot].tower = 1
	var other := (slot+1)%4
	xp.choices[other] = {"stat":"base","kind":"catapult","tower":2}
	g._offer_level_reward()
	await create_timer(.48).timeout
	var keys := [KEY_1, KEY_2, KEY_3, KEY_4]
	_key(keys[slot])
	await create_timer(.5).timeout
	if not _check(paused and xp.picked==[slot],"first pick"): return {}
	_key(keys[other])
	await create_timer(.5).timeout
	var forge: Node = g.battle_forge
	if not _check(not paused and forge.base_count("turret") == 1 and g.build.selected == "", "XP reward"): return {}
	_view(AT + Vector2.DOWN*3)
	_key(KEY_3)
	_check(g.build.selected == "turret" and forge.base_count("turret") == 1, "preview spent the card")
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(g.build.records.size() == 1 and forge.base_count("turret") == 0, "paid placement"): return {}
	var row: Dictionary = g.build.records.values()[0]
	_check(Vector2(row.x, row.z) == AT and row.forge_id == 1, "unexpected placement")
	return row

func _ground() -> Dictionary:
	var forge: Node = g.battle_forge
	_check(forge.cards==[2],"second reward in stock")
	var camp: Dictionary = g.data.meta.camp
	_view(Vector2(camp.x, camp.z) + Vector2.DOWN*3)
	_key(KEY_F)
	_check(not paused and g.build.selected=="" and not g.has_node("TowerInventory"),"F must be inert")
	_key(KEY_3)
	_check(g.build.ghost.visible and g.build.ghost_paint==0,"blocked preview at camp")
	_mouse(MOUSE_BUTTON_LEFT)
	_check(g.build.records.size() == 1 and forge.base_count("catapult") == 1 and g.build.selected == "catapult",
		"failed placement spent the card or lost the preview")
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(g.build.selected=="" and forge.pending.is_empty() and not g.build.ghost.visible,"cancel preview")
	forge.grant_base("turret")
	forge.grant_base("cannon")
	# Hero is two metres from the first tower but looks to its side, at open ground.
	g.message_until = g.now
	_view(AIM, .53, -PI*.5)
	_check(g.build.focused_id=="" and forge.cards==[2,1,3],"order at ground beside tower")
	_check_icons([],"ground")
	await _capture("ground")
	_key(KEY_4)
	if not _check(g.build.ghost.visible and g.build.records.size()==1 and
			forge.pending.id==1 and forge.base_count("turret")==1,"selection must only preview"): return {}
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(g.build.records.size() == 2 and forge.base_count("turret") == 0 and
		g.build.selected == "", "confirm placement from inventory"): return {}
	var other: Dictionary = g.build.records.values().back()
	_check(Vector2(other.x,other.z) == OTHER and other.forge_id == 1, "incorrect ground target")
	return other

func _cancel(row: Dictionary) -> void:
	_view(AIM)
	var forge: Node = g.battle_forge
	var hand: Array = forge.cards.duplicate()
	_key(KEY_F)
	_check(g.build.focused_id==row.id and forge.cards==hand and not is_instance_valid(forge.workbench) and not paused,"F opened a menu")
	_key(KEY_F3)
	_key(KEY_3)
	_check(paused and g.engineering.opened and forge.cards==hand,"engineering modal leaked into hotbar")
	_key(KEY_F3)
	_view(AT + Vector2.DOWN*6)
	_check(g.build.focused_id=="" and not g.field_hud.matches.has(true),"walking out of range")
	_key(KEY_3)
	_check(g.build.selected=="catapult" and forge.cards==hand,"distant tower triggered fusion")
	_mouse(MOUSE_BUTTON_RIGHT)

func _merge(row: Dictionary) -> void:
	var forge: Node = g.battle_forge
	forge.grant_base("turret",2)
	forge.grant_card(14)
	var hand: Dictionary = forge.hand.duplicate()
	var sections: float = g.arcade_horde.sections
	var model: Node3D = row.node
	row.hp -= 7
	var hp: int = row.hp
	g.message_until = g.now
	_view(AIM)
	_check(g.build.focused_id==row.id and g.crosshair.hint.visible,"tower prompt")
	_check(forge.cards==[2,3,1,1,14] and g.field_hud.matches==[false,false,true,true,true],"highlight all valid recipes on first encounter")
	_check_icons([0,1],"mixed recipes")
	await _capture("compatible")
	g.build.blueprints["blocked"] = {"id":"blocked","type":"turret","x":row.x+1,"z":row.z}
	g.field_hud.refresh()
	_key(KEY_6)
	_check(g.message==forge.NO_ROOM and not g.field_hud.matches.has(true) and forge.hand==hand and row.node==model,
		"blocked upgrade highlighted or consumed")
	_check_icons([0,1,2,3,4],"blocked rotation")
	await _capture("blocked")
	g.build.blueprints.erase("blocked")
	g.field_hud.refresh()
	_check_icons([0,1],"rotation clear")
	var time: float = g.siege.elapsed
	g.tick(.05, Vector2.ZERO)
	_view(AIM)
	_check(g.siege.elapsed>time and not paused,"highlight paused simulation")
	_key(KEY_3)
	_check(g.message==forge.NO_FUSION and forge.hand==hand and row.node==model and row.forge_id==1 and
		row.hp==hp and g.build.selected=="" and forge.cards==[2,3,1,1,14],"invalid recipe changed state")
	await _capture("error")
	_key(KEY_6)
	_check(forge.armed.get("target","")==row.id and forge.hand==hand and row.forge_id==1,"fusion waits for a click")
	var preview:Control=g.field_hud.fusion
	_check(preview.visible and preview.result==16 and preview.tier==2 and preview.art==load("res://assets/forge/16.webp")
		and preview.recipe=="Баллиста  +  Баллиста" and preview.title=="Скорострел","directed recipe, tier and result thumbnail")
	_check(preview.accessibility_name.contains("3 × 120") and preview.accessibility_name.contains("12,6")
		and not preview._effect.contains("УР. 2"),"burst and range without a duplicate tier on the preview")
	_view(AIM,.53,PI*.5)
	_check(not preview.visible and g.prompt.self_modulate.a==1.,"lost target restores prompt")
	_view(AIM)
	_check(preview.visible and forge.hand==hand and preview.mouse_filter==Control.MOUSE_FILTER_IGNORE,"aim reacquired without spending")
	await _capture("preview")
	_mouse(MOUSE_BUTTON_LEFT)
	_check(not preview.visible and g.prompt.self_modulate.a==1.,"commit clears preview")
	hand.B -= 1
	_view(AIM)
	_check(forge.hand==hand and row.forge_id==16 and row.node!=model and row.hp==hp and
		g.build_slot_price(1)=="Карта ×1" and forge.cards==[2,3,1,14] and
		g.field_hud.matches==[false,false,false,true],"first fusion and hotkey shift")
	_check_icons([0,1,2],"after fusion")
	await _capture("done")
	model = row.node
	_key(KEY_6)
	_check(preview.visible and preview.result==31 and preview.tier==3,"third tier preview")
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(not preview.visible and forge.hand==hand,"cancel hides preview without spending")
	_key(KEY_6)
	_key(KEY_6)
	_check(forge.card_count(14)==0 and forge.hand.B==hand.B and forge.hand.K==hand.K and
		forge.hand.P==hand.P and row.forge_id==31 and row.node!=model and row.hp==hp and
		g.arcade_horde.sections==sections and g.build.selected=="" and forge.cards==[2,3,1],"repeat fusion consumed the wrong card")

func _target_lock(row: Dictionary, other: Dictionary) -> void:
	var forge: Node = g.battle_forge
	_view(AIM)
	_check(g.build.focused_id==row.id and not g.field_hud.matches.has(true),"unavailable pair highlighted")
	_check_icons([0,1,2],"no matching recipes")
	# Only the aim changes, not the hand or the compatibility flags.
	_view(AIM,.53,PI*.5)
	_check(g.build.focused_id=="","expected open ground")
	_check_icons([],"aim off tower")
	_view(AIM)
	_check_icons([0,1,2],"aim back on tower")
	_key(KEY_TAB)
	_check(paused and is_instance_valid(forge.workbench) and forge.workbench.active==row.forge_id, "journal must focus the fused tower")
	_key(KEY_TAB)
	_check(not paused and not is_instance_valid(forge.workbench) and forge.cards==[2,3,1],"journal spent a card")
	# Move between a rendered frame and a key event.
	g.position_xz = OTHER + Vector2.DOWN*2
	g._update_view(.016,true)
	_key(KEY_5)
	_check(other.forge_id==1 and forge.base_count("turret")==1 and g.build.selected=="","stale input redirected to a neighbor")
	_view(OTHER + Vector2.DOWN*2)
	_check(g.field_hud.matches==[false,false,true],"reacquired target")
	_key(KEY_5)
	_mouse(MOUSE_BUTTON_LEFT)
	_check(other.forge_id==16 and forge.card_count(1)==0 and not g.field_hud.matches.has(true),"repeat recipe consumed final card")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	fort._open_live()
	g = fort.session
	g.battle_forge.clear_hand() # Only the card earned by the scripted draft.
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.distance = 5.2
	_key(KEY_C)
	_check(not paused and g.build.selected=="" and not is_instance_valid(g.battle_forge.workbench), "C requires a focused tower")
	var row := await _place_reward()
	if not row.is_empty() and _check(g.siege.begin(), "start wave"):
		var other := await _ground()
		if not other.is_empty():
			_cancel(row)
			await _merge(row)
			_target_lock(row, other)
	fort._leave_live()
	await process_frame
	fort._open_live()
	_check(fort.session.battle_forge.cards==[fort.session.battle_forge.starter_id],"new run inherited previous cards")
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("TOWER FUSION Frontier errors=", errors)
	quit(1 if errors else 0)
