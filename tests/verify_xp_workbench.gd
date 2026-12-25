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
	_check(forge.hand.is_empty(),"new run must start without tower cards")
	forge.open()
	_check(forge.workbench._build_button.disabled and forge.workbench._guide.text.contains("повышении уровня"),
		"empty workbench should explain how to obtain a base")
	forge.close()
	var site := Vector2(4,4)
	g.progress.coins = 1000
	for free in [false,true]:
		g.arcade_horde.infinite_gold = free
		for kind in forge.BASES.values():
			_check(g.arcade_horde.place(kind,site)=="" and forge.place_base(kind,site)=="", "tower without card "+kind)
			g.build.items[kind] = 1
			_check(g.build.place(kind,site,0)=="" and g.build.items[kind]==1, "legacy kit bypassed cards "+kind)
			_check(g.build._blueprint_reason(g.build.snap(kind,site,0)).contains("карта"), "legacy blueprint bypassed cards "+kind)
			g.build.items[kind] = 0
			_check(forge.hand.is_empty() and g.build.records.is_empty() and g.progress.coins==1000, "unauthorized placement cost")
	g.arcade_horde.infinite_gold = false
	g.progress.coins = coins
	forge.grant_base("catapult")
	forge.open()
	_check(forge.workbench.board[4]=="K" and not forge.workbench._build_button.disabled,"auto-select only available base")
	forge.close()
	forge.hand.clear()
	forge.offers.append(PackedStringArray(["M", "Y", "F"]))
	xp._rng.seed = 430
	for i in 600:
		xp.award_kill()
		if xp.pending:
			xp.choose(xp.choices.find_custom(func(card): return card.stat == "base"))
		if forge.hand.size() == 3: break
	_check(forge.hand.size() == 3, "missing base reward")
	for kind in forge.BASES.values():
		var count: int = forge.base_count(kind)
		_check(g.arcade_horde.place(kind,site)=="" and forge.base_count(kind)==count,"direct gold placement with card")
		_check(forge.place_base(kind,Vector2.ZERO)=="" and forge.base_count(kind)==count,"invalid placement consumed "+kind)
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
	forge.grant_base("turret",100)
	_check(g.build_slot_price(2)=="Карта ×99+" and forge.base_count("turret")>=100,"clipped or lost large hand")
	print("XP WORKBENCH B/K/P, wave draft, placement, range and stat display ok=", not failed)
	g.queue_free()
	camera.queue_free()
	await process_frame
	quit(1 if failed else 0)
