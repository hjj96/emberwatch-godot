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

func _place_reward() -> Dictionary:
	var xp: Node = g.experience
	for i in 13: xp.award_kill()
	if not _check(xp.xp == 1690 and xp.pending == 0, "early level reward"): return {}
	xp.award_kill()
	if not _check(xp.xp == 20 and xp.pending == 1 and xp.choices.size() == 3, "three level-up choices"): return {}
	# Fix the offered tower so the input test is independent of draft RNG.
	var slot: int = xp.choices.find_custom(func(card): return card.stat == "base")
	if not _check(slot >= 0, "missing tower choice"): return {}
	xp.choices[slot].kind = "turret"
	xp.choices[slot].tower = 1
	g._offer_level_reward()
	xp.overlay._armed_at = 0
	_key([KEY_1, KEY_2, KEY_3][slot])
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
	forge.grant_base("catapult")
	var camp: Dictionary = g.data.meta.camp
	_view(Vector2(camp.x, camp.z) + Vector2.DOWN*3)
	_check(not g.fusion.visible,"unexpected ground prompt")
	_key(KEY_F)
	_check(g.fusion.opened and g.fusion.keys == [2] and not paused, "filtered inventory")
	_key(KEY_1)
	_check(not g.fusion.opened and g.build.ghost.visible and g.build.ghost_paint==0,"blocked preview at camp")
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
	_key(KEY_F)
	if not _check(g.build.focused_id == "" and g.fusion.opened and g.fusion.target_id == "" and
		not paused and g.fusion.keys == [1,2,3], "ground aim near a tower"): return {}
	await _capture("ground")
	_key(KEY_1)
	if not _check(not g.fusion.opened and g.build.ghost.visible and g.build.records.size()==1 and
			forge.pending.id==1 and forge.base_count("turret")==1,"selection must only preview"): return {}
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(not g.fusion.opened and g.build.records.size() == 2 and forge.base_count("turret") == 0 and
		g.build.selected == "", "confirm placement from inventory"): return {}
	var other: Dictionary = g.build.records.values().back()
	_check(Vector2(other.x,other.z) == OTHER and other.forge_id == 1, "incorrect ground target")
	return other

func _cancel(row: Dictionary) -> void:
	_view(AIM)
	_key(KEY_F)
	_check(g.fusion.opened and g.fusion.target_id == row.id and g.fusion.keys == [2,3], "tower aim and filtered inventory")
	_key(KEY_ESCAPE)
	_check(not paused and not g.fusion.opened and not g.pause_menu.opened, "Esc leaked to pause")
	_key(KEY_F)
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(not g.fusion.opened, "right click")
	_key(KEY_F)
	_key(KEY_F3)
	_check(paused and g.engineering.opened and not g.fusion.opened, "modal left fusion open")
	_key(KEY_F3)
	_view(AIM)
	_key(KEY_F)
	_view(AT + Vector2.DOWN*6)
	_check(not g.fusion.opened, "walking out of range")
	_view(AT + Vector2.DOWN*5, atan2(1.6,5.0))
	_key(KEY_F)
	_check(not g.fusion.opened, "distant tower treated as empty ground")

func _merge(row: Dictionary) -> void:
	var forge: Node = g.battle_forge
	forge.grant_base("turret", 2)
	var hand: Dictionary = forge.hand.duplicate()
	var coins: float = g.progress.coins
	var model: Node3D = row.node
	row.hp -= 7
	var hp: int = row.hp
	g.message_until = g.now
	_view(AIM)
	_check(g.build.focused_id == row.id and g.fusion.is_visible_in_tree() and g.fusion.target_id == row.id, "tower prompt")
	await _capture("near")
	var mouse := Input.mouse_mode
	_key(KEY_F)
	if not _check(g.fusion.opened and not paused and not g.build_wheel.opened and Input.mouse_mode == mouse,
		"F must open fusion without pausing"): return
	_check(g.fusion.keys == [1,2,3], "inventory order and quantities")
	var time: float = g.siege.elapsed
	g.tick(.05, Vector2.ZERO)
	_view(AIM)
	_check(g.siege.elapsed > time and g.fusion.opened, "simulation during fusion")
	await _capture("open")
	_key(KEY_2)
	g._update_hud()
	_check(g.message == "Такого слияния не существует" and forge.hand == hand and row.node == model and
		row.forge_id == 1 and row.hp == hp and g.build.selected == "", "invalid recipe changed state")
	await _capture("error")
	if not g.fusion.opened: _key(KEY_F)
	_key(KEY_1)
	hand.B -= 1
	_view(AIM)
	_check(not g.fusion.opened and forge.hand == hand and row.forge_id == 16 and row.node != model and
		row.hp == hp and g.build_slot_price(2) == "Карта ×1", "first fusion")
	await _capture("done")
	model = row.node
	forge.grant_card(14, 1)
	_view(AIM)
	_key(KEY_F)
	_check(g.fusion.keys == [1,2,3,14], "elemental tower in inventory")
	_key(KEY_4)
	_check(forge.hand.get("14", 0) == 0 and forge.hand.B == hand.B and forge.hand.K == hand.K and
		forge.hand.P == hand.P and row.forge_id == 31 and row.node != model and row.hp == hp and
		g.progress.coins == coins and g.build.selected == "", "repeat fusion consumed the wrong card")

func _target_lock(row: Dictionary, other: Dictionary) -> void:
	var forge: Node = g.battle_forge
	_view(AIM)
	_key(KEY_F)
	_check(g.fusion.opened and g.fusion.target_id == row.id, "original selection")
	# A move between a rendered frame and a key event must not merge the neighbor.
	g.position_xz = OTHER + Vector2.DOWN*2
	g._update_view(.016, true)
	_key(KEY_1)
	_check(other.forge_id == 1 and forge.base_count("turret") == 1 and
		g.build.selected == "" and not g.fusion.opened, "stale input redirected to a neighbor or build slot")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.battle_forge.hand.clear() # Only the card earned by the scripted draft.
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.distance = 5.2
	_key(KEY_C)
	_check(paused and g.build_wheel.opened, "normal construction wheel")
	_key(KEY_C)
	var row := _place_reward()
	if not row.is_empty() and _check(g.siege.begin(), "start wave"):
		var other := await _ground()
		if not other.is_empty():
			_cancel(row)
			await _merge(row)
			_target_lock(row, other)
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("TOWER FUSION Frontier errors=", errors)
	quit(1 if errors else 0)
