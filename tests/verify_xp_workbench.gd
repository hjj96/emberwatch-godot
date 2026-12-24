extends SceneTree
## Level-up cards must coexist with the independent wave draft.

var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var g := preload("res://scenes/live.gd").new()
	root.add_child(g)
	g.open(preload("res://scenes/main_mode.gd").MAP_ID, camera, true, "arcade_horde")
	g.updating = false
	g._set_play_focus(true)
	var forge: Node = g.battle_forge
	var xp: Node = g.experience
	var coins: int = g.progress.coins
	forge.hand.clear()
	forge.offers.append(PackedStringArray(["B", "Y", "F"]))
	xp._rng.seed = 430
	for i in 600:
		xp.award_kill()
		if xp.pending:
			xp.choose(xp.choices.find_custom(func(card): return card.stat == "base"))
		if forge.hand.size() == 3: break
	_check(forge.hand.size() == 3, "missing base reward")
	xp.bonuses = {"turret":{"damage":1.12, "rate":1.08, "range":1.05}, "catapult":{"range":1.2}}
	for key in "BKP":
		var before: Dictionary = forge.hand.duplicate()
		var event := InputEventKey.new()
		event.physical_keycode = KEY_TAB
		event.pressed = true
		g.updating = true
		root.push_input(event,true)
		g.updating = false
		var bench: Control = forge.workbench
		_check(paused and bench._draft.visible, "Tab with a pending wave draft")
		bench._leave_draft()
		if bench._refitting: bench.new_tower.emit()
		bench._cards[key].pressed.emit()
		bench._cells[4].pressed.emit()
		_check(not bench._build_button.disabled and bench.board[4] == key, "unusable base "+key)
		var reach := {"B":"18,9 метра", "K":"4,7–19,8 метра", "P":"0,85–15,5 метра"}
		_check(bench._targets.text.contains(reach[key]), "range "+key+": "+bench._targets.text)
		if key == "B":
			for bonus in ["+12%", "+8%", "+5%"]:
				_check(bench._bonus_line.text.contains(bonus), "missing "+bonus)
		if key == "P": _check(not bench._bonus_line.visible, "bonus leaked to cannon")
		bench._build_button.pressed.emit()
		_check(not paused and forge.hand == before and not forge.pending.is_empty(), "premature debit")
		for p in [Vector2(4,4), Vector2(-4,4), Vector2(4,-4), Vector2(-4,-4), Vector2(6,4), Vector2(-6,4)]:
			forge.place(p, 0)
			if forge.pending.is_empty(): break
		before[key] -= 1
		_check(forge.pending.is_empty() and forge.hand == before, "place "+key+" using one card")
		_check(forge.offers.size() == 1 and g.progress.coins == coins, "draft or coins consumed")
		await process_frame
	_check(g.build.records.size() == 3, "expected three deployed rigs")
	print("XP WORKBENCH B/K/P, wave draft, placement, range and stat display ok=", not failed)
	g.queue_free()
	camera.queue_free()
	await process_frame
	quit(1 if failed else 0)
