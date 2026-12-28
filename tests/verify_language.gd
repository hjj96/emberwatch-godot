extends SceneTree
## Check the live HUD and modal screens without changing saved preferences.
## Optional graphical captures go to EMBERWATCH_CAPTURE_DIR.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
var cyrillic := RegEx.create_from_string("[А-Яа-яЁё]")
var failures := 0
var game: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		push_error("Language %s / %s" % [LANG.current, why])

func _key(code: Key) -> void:
	game._set_play_focus(true)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _units(en: bool) -> void:
	var times := ["1 second","2 seconds","11 seconds","21 seconds"] if en else ["1 секунда","2 секунды","11 секунд","21 секунда"]
	var values := [1,2,11,21]
	for i in values.size():
		_check(UI.seconds(int(values[i])) == times[i], "expected " + times[i])

func _english(value: String, where: String) -> void:
	_check(cyrillic.search(value) == null, where + " / " + value.left(90))

func _screen(parent: Node, tag: String) -> void:
	await process_frame
	if LANG.current == "en":
		for item in parent.find_children("*","Control",true,false):
			if not item.is_visible_in_tree(): continue
			var path := tag + "/" + str(parent.get_path_to(item))
			if item is Label or item is Button or item is RichTextLabel:
				_english(item.tr(item.text), path)
			if not item.tooltip_text.is_empty():
				_english(item.tr(item.tooltip_text), path + " tooltip")
			if item is OptionButton:
				for i in item.item_count:
					_english(item.tr(item.get_item_text(i)), path + " option " + str(i))
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var filename: String = "language-%s-%s.png" % [LANG.current, tag]
	_check(root.get_texture().get_image().save_png(dir.path_join(filename)) == OK, "save " + filename)

func _recipes(book: Control, en: bool) -> void:
	var rules: RefCounted = game.battle_forge.combat.rules
	_check(book._visible_ids.size() == 95 and rules.patterns.size() == 98, "95 recipes and 3 variants")
	for pattern in rules.patterns:
		var row: Dictionary = pattern.row
		for field in ["name","role","effect","detail","clue"]:
			var text: String = row.get(field, "")
			if field == "clue" and row.id <= 3: continue
			var key := "recipe %d (%s) %s" % [row.id, row.grid, field]
			_check(not text.is_empty(), "empty " + key)
			if en: _english(text, key)
			else: _check(cyrillic.search(text) != null, "missing Russian " + key)
	book.select_tower(19)
	_check(book._catalog[19].name == ("Tesla Tower" if en else "Башня Теслы"), "Tesla recipe")
	await _screen(book, "journal")

func _play(fort: Node3D, code: String) -> void:
	LANG.select(code)
	var en := code == "en"
	_check(LANG.current == code, "select " + code)
	_units(en)
	fort._open_live()
	game = fort.session
	game.set_physics_process(false)
	game._set_play_focus(true)
	game.tick(.1, Vector2.ZERO)
	game._update_view(.025, true)
	game._update_hud()
	var journal := "Recipe Journal" if en else "Журнал рецептов"
	var button: Button = game.field_hud.journal
	_check(button.is_visible_in_tree() and button.tr(button.text) == journal, "HUD journal")
	_check(game.readout.text == ("Sections  ×0" if en else "Секции  ×0"), "HUD wall stock")
	await _screen(game.canvas, "hud")
	_key(KEY_F1)
	_check(game.preview.visible and game.preview.tr(game.preview.text).to_lower().contains(journal.to_lower()), "F1 help")
	_check(game.preview.text.contains("Wall packs" if en else "Наборы секций"), "F1 wall packs")
	await _screen(game.field_hud, "help")
	_key(KEY_F1)
	_key(KEY_ESCAPE)
	_check(paused and game.pause_menu.opened, "pause")
	await _screen(game.pause_menu, "pause")
	var pause_rect: Rect2 = game.pause_menu.panel.get_global_rect()
	var screen: Rect2 = game.pause_menu.get_global_rect()
	_check(pause_rect.get_center().is_equal_approx(screen.get_center()), "pause panel centered")
	_key(KEY_F1)
	_check(game.pause_menu.guide.visible, "pause controls")
	await _screen(game.pause_menu, "controls")
	var help: Rect2 = game.pause_menu.guide.get_global_rect()
	_check(not help.intersects(pause_rect) and screen.encloses(help), "guide outside the panel and on screen")
	_key(KEY_F1)
	_key(KEY_ESCAPE)
	_key(KEY_F3)
	_check(paused and game.engineering.opened, "F3")
	for i in game.engineering.tabs.size():
		game.engineering.tabs[i].pressed.emit()
		await _screen(game.engineering, "engineering-%d" % i)
	_key(KEY_F3)
	_key(KEY_TAB)
	var book: Control = game.battle_forge.workbench
	_check(paused and is_instance_valid(book), "Tab opens journal")
	if is_instance_valid(book):
		await _recipes(book, en)
		_key(KEY_TAB)
	_check(not paused, "resume")
	var xp: Node=game.experience
	xp.choices.append({"stat":"size","percent":30})
	var card: Button=xp.overlay.cards[0]
	card.configure(0,xp)
	_check(card.title==("Projectile size" if en else "Размер снаряда"),"projectile size")
	_check(card.accessibility_name.contains("Wider hit area" if en else "Шире зона попадания"),"larger hit area")
	xp.choices.clear()
	fort._leave_live()
	await process_frame

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var previous: String = LANG.current
	for code in ["en","ru"]:
		await _play(fort, code)
	LANG.select(previous)
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	print("LANGUAGE en/ru failures=", failures)
	quit(0 if failures == 0 else 1)
