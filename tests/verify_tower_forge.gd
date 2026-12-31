extends SceneTree
## Browse all 19 lines through the main menu and play every available demo.
const RULES = preload("res://scenes/tower_catalog.gd")
const LEVELS = preload("res://scenes/tower_levels.gd")
const MENU = preload("res://scenes/title_menu.gd")
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(why)
		push_error(why)

func _test_catalogue() -> void:
	var rules := RULES.new()
	_check(rules.catalog.size() == 95 and LEVELS.BASES.size() == 19 and LEVELS.MAX_LEVEL == 5, "Wrong tower count")
	var seen := {}
	for line: Array in LEVELS.LINES:
		_check(line.size() == 5 and line.front() in LEVELS.BASES, "Invalid tower line " + str(line))
		for i in line.size():
			var id: int = line[i]
			_check(not seen.has(id) and rules.catalog.has(id), "Unknown or duplicate tower %d" % id)
			seen[id] = true
			_check(LEVELS.line(id) == line and LEVELS.level(id) == i+1, "Line or level %d" % id)
			_check(LEVELS.family(id) == LEVELS.family(line.front()) and LEVELS.family(id) != "", "Building type changed %d" % id)
			_check(LEVELS.next(id) == (line[i+1] if i<4 else 0), "Successor %d" % id)
	_check(seen.size() == 95 and seen.has_all(rules.catalog.keys()), "Incomplete catalogue")
	for id in [-1,0,96]:
		_check(not LEVELS.is_tower(id) and LEVELS.level(id)==0 and LEVELS.next(id)==0, "Unknown tower %d" % id)

func _test_demo(forge: Control, id: int) -> void:
	forge._preview.pressed.emit()
	var demo: Control = forge._stage.get_child(0)
	_check(is_instance_valid(demo) and not forge._window.visible, "Demo did not open %d" % id)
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
	demo.closed.emit()
	_check(forge._stage == null and forge._window.visible and forge.active == id, "Return from demo %d" % id)

func _test_book(forge: Control) -> void:
	for line: Array in LEVELS.LINES:
		forge._tiles[line.front()].pressed.emit()
		_check(forge._steps.size() == 5, "Five visible levels")
		for i in line.size():
			var id: int = line[i]
			forge._steps[i].pressed.emit()
			_check(forge.active == id and forge._icons[id] is Texture2D, "Missing page %d" % id)
			var following := LEVELS.next(id)
			var hint: String = forge._next.text
			if following:
				_check(hint.contains(forge._catalog[following].name), "Wrong next level %d" % id)
			else:
				_check(hint == forge.LANG.t("Максимальный уровень"), "No cap indicator %d" % id)
			_check(forge._preview.is_visible_in_tree() == (id == 19 or id >= 51), "Wrong attack button state %d" % id)
			if id == 19 or id >= 51:
				_test_demo(forge,id)
		await process_frame

func _run() -> void:
	_test_catalogue()
	var menu := MENU.new()
	root.add_child(menu)
	menu.setup()
	menu.reopen()
	var button: Button = menu.find_child("TowerForge", true, false)
	button.pressed.emit()
	await process_frame
	var forge := root.get_node("Workshop")
	_check(not menu.visible and forge.visible, "Menu focus")
	_check(forge._tiles.size()==95,"all towers visible from the title")
	await _test_book(forge)
	forge.select_tower(95)
	_check(forge.active==95, "last tower selectable from the title")
	forge.closed.emit()
	await process_frame
	_check(menu.visible and menu.mode_buttons.keys() == ["arcade_horde"] and root.gui_get_focus_owner() == button, "Return to menu")
	await menu.stop_music_for_exit()
	menu.queue_free()
	await process_frame
	print("FORGE 19 lines, 95 towers, 46 attack previews, menu ok=", failures.is_empty())
	quit(0 if failures.is_empty() else 1)
