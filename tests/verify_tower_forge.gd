extends SceneTree
## Exercise the same resolver, menu and card buttons as the game.
const RULES = preload("res://scenes/tower_recipes.gd")
const FORGE = preload("res://scenes/tower_forge.gd")
const MENU = preload("res://scenes/title_menu.gd")
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(why)
		push_error(why)

func _test_rules() -> void:
	var rules := RULES.new()
	_check(rules.catalog.size() == 95 and rules.patterns.size() == 98, "Wrong recipe count")
	var exact := {}
	for recipe in rules.patterns:
		for form in recipe.forms:
			for center in (RULES.WILDCARD if form[4] == "*" else form[4]):
				var board: String = form.replace("*",center)
				_check(not exact.has(board), "Duplicate " + board)
				exact[board] = true
				var hits := rules.resolve(board)
				_check(hits.size() == 1 and hits[0].row.id == recipe.row.id and hits[0].alternate == recipe.alternate, "Wrong match " + board)
	for id in range(61,66):
		var grid: String = rules.catalog[id].grid
		_check(grid.count(".") == 4 and not grid.contains("*"), "Legend must use five specific cards")
		for i in 9:
			if i != 4 and grid[i] != ".":
				var fewer := grid
				fewer[i] = "."
				_check(rules.resolve(fewer)[0].row.id < RULES.FIRST_LEGEND, "Short legend")
				_check(i in rules.suggestions(fewer,grid[i],id), "Missing last move %d" % id)
	_check(exact.size() == 538, "Missing rotated or reflected pattern")
	for bad in ["", "....Y....", "....I....", "....*....", "...?B....", "BBB.BBB..", "BBBBBBBBBB"]:
		_check(rules.resolve(bad).is_empty(), "Invalid board accepted " + bad)
	_check(rules.catalog[19].name == "Башня Теслы", "Tesla missing from the book")
	var retired := rules.resolve(".K..B..B.")
	_check(retired.size() == 1 and retired[0].row.id == 1, "Retired harpoon still craftable")
	for base in 3:
		var empty := "...." + RULES.WEAPONS[base] + "...."
		var slots := [0,1,2,3,5,6,7,8]
		_check(rules.suggestions(empty, "I") == slots, "Missing ice hints " + empty)
		for slot in slots:
			var icy := empty
			icy[slot] = "I"
			var hits := rules.resolve(icy)
			_check(hits.size() == 1 and hits[0].row.id == 51 + base, "Wrong ice tower " + icy)
	# Other slots can still suggest a tie with the two-card magic cannon.
	_check(8 in rules.suggestions("I...P....", "M"), "Missing time cannon hint")
	_check(rules.suggestions("I...P....", "M", 60) == [8], "Prefer last step of active riddle")
	_check(rules.suggestions(".I..P....", "I") == [7], "Opposite side for snowball")
	_check(rules.resolve("YMLFB....").size() == 4, "Four-way tie")
	_check(rules.resolve(".F.BBB.F.").size() == 2, "Two different weapons")
	_check(rules.resolve("Y.YYPY...").size() == 2, "Two forms of one weapon")
	_check(rules.suggestions("Y...P....","Y") == [2,6], "Corner hints")
	_check(rules.suggestions("...YP....","Y") == [5], "Opposite cell")
	for board in ["....B....", "...YB....", "Y.YYPY...", ".F.MKP.P.", ".Y.PPP.L."]:
		for key in RULES.DECK:
			for i in rules.suggestions(board,key):
				var placed: String = board
				placed[i] = key
				_check(i != 4 and rules.legal(placed), "Impossible hint")

func _tap(forge: Control, key: String, slot: int) -> void:
	forge._cards[key].pressed.emit()
	forge._cells[slot].pressed.emit()

func _test_new_paths() -> void:
	# Pre-versioned saves can contain the retired #19 and a corner-only unlock.
	var file := "user://test_forge_upgrade_%d.cfg" % OS.get_process_id()
	var cfg := ConfigFile.new()
	cfg.set_value("collection", "forms", [1,2,3,-18,19,50])
	_check(cfg.save(file) == OK, "Could not seed old collection")
	var forge := FORGE.new()
	forge.path = file
	root.add_child(forge)
	_check(forge.seen.has_all([18,50]) and forge.learned.has(-18), "Lost old discoveries")
	_check(not forge.seen.has(19) and not forge.learned.has(19), "Harpoon unlocked Tesla")
	_check(forge._cards.size() == 10 and is_instance_valid(forge._textures.I), "Missing ice card")
	_tap(forge, "I", 4)
	_check(forge.board == "....B...." and forge.held == "I", "Ice accepted as a weapon")
	forge._clear()
	# Each step must transform the previous tower without resetting the board.
	var paths := [
		[54, "B", [[1,"I",51], [7,"I",54]]],
		[55, "K", [[1,"I",52], [7,"I",55]]],
		[56, "P", [[1,"I",53], [7,"I",56]]],
		[19, "B", [[3,"L",6], [5,"L",19]]],
		[57, "K", [[3,"F",11], [5,"F",22], [1,"F",35], [7,"K",57]]],
		[58, "B", [[3,"M",5], [5,"M",20], [1,"M",34], [7,"M",58]]],
		[59, "P", [[3,"M",13], [5,"M",30], [1,"M",59]]],
		[60, "P", [[0,"I",53], [8,"M",60]]],
		[61, "K", [[3,"K",2], [5,"K",21], [1,"M",38], [7,"L",61]]],
		[62, "K", [[3,"I",52], [5,"I",55], [0,"P",55], [2,"F",62]]],
		[63, "P", [[3,"M",13], [5,"M",30], [1,"M",59], [8,"K",63]]],
		[64, "K", [[3,"Y",8], [5,"Y",23], [7,"Y",36], [0,"M",64]]],
		[65, "B", [[3,"M",5], [5,"M",20], [1,"F",20], [7,"F",65]]],
		[94, "D", [[1,"B",68], [7,"L",87], [5,"M",94]]],
		[95, "C", [[1,"B",78], [7,"M",93], [5,"F",95]]],
	]
	for route in paths:
		var id: int = route[0]
		forge._switch.pressed.emit()
		var tile := forge._tiles[id-1]
		_check(tile.text == "?" and tile.get_child(0).texture == null, "Spoiled tower %d" % id)
		tile.pressed.emit()
		_check(forge.target == id and forge.board == "...." + route[1] + "....", "Bad riddle %d" % id)
		for step in route[2]:
			_tap(forge, step[1], step[0])
			_check(forge.active == step[2] and forge.learned.has(step[2]), "Wrong upgrade " + forge.board)
		_check(forge.target == 0 and forge.seen.has(id), "Failed to discover tower %d" % id)
	forge.free()
	_check(cfg.load(file) == OK and cfg.get_value("collection", "version", 0) == 2, "Missing save version")
	forge = FORGE.new()
	forge.path = file
	root.add_child(forge)
	_check(forge.learned.has_all([-18,19,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65]), "Lost discoveries on v2 reload")
	_check(forge.seen.has(19) and not forge.learned.has(18), "Wrong Tesla or corner state on reload")
	forge.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _test_demo(forge: Control, id: int) -> void:
	var board: String = forge.board
	forge._demo_button.pressed.emit()
	var demo: Control = forge._demo
	_check(is_instance_valid(demo) and not forge._bench.visible, "Demo did not open %d" % id)
	if not is_instance_valid(demo):
		return
	_check(demo.field.kind == id and is_instance_valid(demo.field.tower), "Wrong model %d" % id)
	for rig: Dictionary in demo.field.actors:
		_check(rig.body.find_child("ClanHead",true,false)!=null and rig.body.find_child("ClanBody",true,false)!=null,
				"Missing Frontier outfit on target %d" % id)
	if id >= 51 and id <= 56:
		var round_mesh: Node3D = demo.field._payload
		_check(is_instance_valid(round_mesh), "No ice projectile %d" % id)
		if is_instance_valid(round_mesh):
			demo.field.pose(0.0)
			var loaded := round_mesh.transform
			demo.field.pose(0.94)
			_check(round_mesh.visible and round_mesh.position.x > loaded.origin.x + 1.0, "Ice launch %d" % id)
			if id == 53:
				# The cannon chambers a second round to shatter its first ice shell.
				demo.field.pose(2.58)
				_check(round_mesh.visible and round_mesh.position.x > loaded.origin.x + 1.0, "Cannon follow-up")
			demo.field.pose(3.02)
			_check(not round_mesh.visible, "Spent round still visible %d" % id)
			demo.field.pose(4.0)
			_check(round_mesh.visible and round_mesh.transform.is_equal_approx(loaded), "Ice reload %d" % id)
			demo.field.pose(0.0)
			_check(round_mesh.transform.is_equal_approx(loaded), "Ammo after rewind %d" % id)
	if id in [94,95]:
		var subject: Node3D = demo.field.rig["Whale" if id == 94 else "Phoenix"]
		demo.field.pose(.78)
		_check(demo.field.flight.visible and not subject.visible, "Creature left platform %d" % id)
		demo.field.pose(0.0)
		_check(not demo.field.flight.visible and subject.visible, "Creature returned on rewind %d" % id)
	for frame in 42:
		demo._process(0.1)
	if id > RULES.LAST_LEGEND:
		_check(demo.field._pool.size() > 0, "Missing attack effects %d" % id)
	_check(is_zero_approx(demo.clock) or is_equal_approx(demo.clock, 4.2), "Loop duration %d" % id)
	demo._process(0.75)
	var before: float = demo.clock
	demo._pause.pressed.emit()
	demo._process(0.3)
	_check(demo.paused and is_equal_approx(demo.clock, before), "Pause %d" % id)
	demo._restart()
	_check(not demo.paused and is_zero_approx(demo.clock), "Restart %d" % id)
	if id == 19:
		demo.closed.emit()
	else:
		forge._back()
	_check(forge._demo == null and forge._bench.visible and forge.board == board, "Return from demo %d" % id)

func _test_book() -> void:
	var file := "user://test_tower_forge_%d.cfg" % OS.get_process_id()
	var forge := FORGE.new()
	forge.path = file
	root.add_child(forge)
	_check(forge.seen.size() == 3 and forge.active == 1, "Fresh collection")
	forge._switch.pressed.emit()
	_check(forge._tiles[44].text == "?", "Bomb spoiled")
	forge._tiles[44].pressed.emit()
	_check(forge.board == "....K...." and forge.target == 45, "Riddle should reveal only its base")
	_tap(forge, "F", 1)
	_tap(forge, "P", 7)
	_check(forge.active == 25, "First bomb")
	_tap(forge, "P", 5)
	_check(forge.active == 37, "Heavy bomb")
	_tap(forge, "M", 3)
	_check(forge.active == 45 and forge.target == 0, "Magic bomb")
	_tap(forge, "F", 0)
	_check(forge.board == ".F.MKP.P.", "Sixth card added")
	forge._cells[4].pressed.emit()
	_check(forge.board == ".F.MKP.P.", "Rune accepted as base")
	forge._clear()
	forge._switch.pressed.emit()
	forge._spoilers.pressed.emit()
	forge._tiles[15].pressed.emit()
	_tap(forge, "Y", 1)
	_check(not forge.seen.has(16), "Preview credited as discovery")
	forge._switch.pressed.emit()
	forge._spoilers.pressed.emit()
	forge._tiles[27].pressed.emit()
	_tap(forge,"Y",0)
	_tap(forge,"Y",2)
	_check(forge.active == 28 and forge.alternate and not forge._variant.visible, "Corner recipe should be first")
	_tap(forge,"Y",3)
	_tap(forge,"Y",5)
	_check(forge.alternate and forge._choices[0].visible, "Selected corner form lost")
	forge._choices[0].pressed.emit()
	_check(forge.active == 28 and not forge.alternate, "Could not choose the other form")
	var total := forge.learned.size()
	forge.free()
	forge = FORGE.new()
	forge.path = file
	root.add_child(forge)
	_check(forge.learned.size() == total and forge.learned.has(-28) and forge.seen.has(45), "Collection reload")
	forge._switch.pressed.emit()
	forge._tiles[27].pressed.emit()
	forge._variant.pressed.emit()
	_check(forge.board == "Y.Y.P...." and forge.alternate, "Could not revisit corner form")
	# Go through each illustration and both forms without granting progress.
	forge._switch.pressed.emit()
	forge._spoilers.pressed.emit()
	var attack: Button = forge.find_child("PreviewAttack", true, false)
	_check(forge._tiles.size() == 95 and is_instance_valid(attack), "Missing book page or attack button")
	for id in range(1,96):
		forge._tiles[id-1].pressed.emit()
		_check(forge.active == id and is_instance_valid(forge._result.texture), "Missing page %d" % id)
		if is_instance_valid(attack):
			_check(attack.is_visible_in_tree() == (id == 19 or id >= 51), "Wrong attack button state %d" % id)
		if id == 19 or id >= 51:
			_test_demo(forge, id)
		if forge._variant.visible:
			forge._variant.pressed.emit()
		forge._switch.pressed.emit()
	_check(forge.learned.size() == total, "Spoiler mode granted unlocks")
	forge.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _run() -> void:
	_test_rules()
	_test_new_paths()
	_test_book()
	var menu := MENU.new()
	root.add_child(menu)
	menu.setup()
	menu.reopen()
	var button: Button = menu.find_child("TowerForge", true, false)
	button.pressed.emit()
	await process_frame
	var forge := root.get_node("Workshop")
	_check(not menu.visible and forge.visible, "Menu focus")
	_check(forge._tiles.size()==95,"all recipes visible from the title")
	forge.select_tower(95)
	_check(forge.active==95, "last recipe selectable from the title")
	forge.closed.emit()
	await process_frame
	_check(menu.visible and menu.mode_buttons.keys() == ["arcade_horde"] and root.gui_get_focus_owner() == button, "Return to menu")
	await menu.stop_music_for_exit()
	menu.queue_free()
	await process_frame
	print("FORGE 95 towers, 98 patterns, 538 forms, ice, 46 attack previews, migration, collection, menu ok=", failures.is_empty())
	quit(0 if failures.is_empty() else 1)
