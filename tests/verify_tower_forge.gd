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
	_check(rules.catalog.size() == 50 and rules.patterns.size() == 53, "Wrong recipe count")
	var exact := {}
	for recipe in rules.patterns:
		for form in recipe.forms:
			for center in (RULES.WEAPONS if form[4] == "*" else form[4]):
				var board: String = form.replace("*",center)
				_check(not exact.has(board), "Duplicate " + board)
				exact[board] = true
				var hits := rules.resolve(board)
				_check(hits.size() == 1 and hits[0].row.id == recipe.row.id and hits[0].alternate == recipe.alternate, "Wrong match " + board)
	_check(exact.size() == 269, "Missing rotated or reflected pattern")
	for bad in ["", "....Y....", "....*....", "...?B....", "BBB.BBB..", "BBBBBBBBBB"]:
		_check(rules.resolve(bad).is_empty(), "Invalid board accepted " + bad)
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
	for id in range(1,51):
		forge._tiles[id-1].pressed.emit()
		_check(forge.active == id and is_instance_valid(forge._result.texture), "Missing page %d" % id)
		if forge._variant.visible:
			forge._variant.pressed.emit()
		forge._switch.pressed.emit()
	_check(forge.learned.size() == total, "Spoiler mode granted unlocks")
	forge.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _run() -> void:
	_test_rules()
	_test_book()
	var menu := MENU.new()
	root.add_child(menu)
	menu.setup()
	menu.reopen()
	menu.map_buttons.compact.pressed.emit()
	var button: Button = menu.find_child("TowerForge", true, false)
	button.pressed.emit()
	await process_frame
	var forge := root.get_node("Workshop")
	_check(not menu.visible and forge.visible, "Menu focus")
	forge._back()
	await process_frame
	_check(menu.visible and menu.selected_map == "compact" and root.gui_get_focus_owner() == button, "Return to menu")
	menu.queue_free()
	await process_frame
	print("FORGE 50 towers, 53 patterns, 269 forms, previews, collection, menu ok=", failures.is_empty())
	quit(0 if failures.is_empty() else 1)
