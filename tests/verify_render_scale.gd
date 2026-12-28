extends SceneTree
## Exercise the real menu with a disposable config, including pre-scale saves.
const LANG = preload("res://scenes/language.gd")
const MENU = preload("res://scenes/title_menu.gd")
var _path := "user://verify-render-scale-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var _host := Control.new()
var _menu: Control
var _failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
		push_error(message)

func _open() -> void:
	if is_instance_valid(_menu):
		_menu.free()
	_menu = MENU.new()
	_host.add_child(_menu)
	_menu.setup(_path)

func _press(id: String) -> void:
	var button := _menu.find_child(id,true,false) as Button
	_check(button.is_visible_in_tree(), "Button not visible: " + id)
	button.pressed.emit()

func _select(id: String) -> void:
	var button := _menu.find_child(id, true, false) as Button
	var settings := button.find_parent("SettingsOverlay")
	for i in settings._pages.size():
		if settings._pages[i].is_ancestor_of(button): _press("Page%d" % i)
	_check(button.is_visible_in_tree(), "Control hidden on its page " + id)
	button.button_pressed = true
	button.pressed.emit()

func _expect(msaa: Viewport.MSAA, factor: float) -> void:
	_check(root.msaa_3d == msaa, "Wrong MSAA mode")
	_check(is_equal_approx(root.scaling_3d_scale, factor), "Wrong 3D scale")
	for index in MENU.MSAA_MODES.size():
		var button := _menu.find_child("MSAA%d" % index, true, false) as Button
		_check(button.button_pressed == (MENU.MSAA_MODES[index] == msaa), "Wrong MSAA selection")
	for percent in [100,125]:
		var button := _menu.find_child("RenderScale%d" % percent, true, false) as Button
		_check(button.button_pressed == (percent == roundi(factor*100)), "Wrong render scale selection")

func _check_layout() -> void:
	for dims in [Vector2(1440,810), Vector2(1024,768), Vector2(800,450), Vector2(540,960), Vector2(2560,1080)]:
		_host.size = dims
		await process_frame
		await process_frame
		var settings := _menu.find_child("Settings",true,false) as Button
		var panel := _menu.find_child("Graphics", true, false) as Control
		_check(not panel.is_visible_in_tree(), "Graphics should start hidden")
		var bounds_home := _host.get_global_rect()
		var bottom := bounds_home.position.y
		for id in ["MainMode","TowerForge","Settings","ExitGame"]:
			var button := _menu.find_child(id,true,false) as Button
			var rect := button.get_global_rect()
			_check(button.is_visible_in_tree() and bounds_home.encloses(rect), "Button outside title: "+id)
			_check(absf(rect.get_center().x-bounds_home.get_center().x) < 1.0, "Off-center: "+id)
			_check(rect.position.y >= bottom, "Wrong title order: "+id)
			bottom = rect.end.y
		_press("Settings")
		await process_frame
		await process_frame
		_check(panel.is_visible_in_tree(), "Missing settings panel")
		var bounds := panel.get_global_rect()
		_check(_host.get_global_rect().encloses(bounds), "Graphics panel out of bounds at %s" % dims)
		_check(not settings.is_visible_in_tree(), "Title buttons still active behind settings")
		for i in 4:
			_press("Page%d" % i)
			await process_frame
			for child in panel.find_children("*","Control",true,false):
				if not child.is_visible_in_tree(): continue
				if child is BaseButton or child is Slider:
					_check(bounds.grow(1).encloses(child.get_global_rect()), "Option outside panel at %s: %s" % [dims,child.name])
		_press("Back")
		_check(settings.has_focus(), "Closing settings did not restore focus")

func _expect_language(code: String, caption: String) -> void:
	_check(LANG.current == code and _menu.tr("Настройки") == caption, "Expected " + caption)
	var start := _menu.find_child("MainMode",true,false) as Button
	_check(start.tr(start.text) == ("Start Defense!" if code == "en" else "Начать оборону!"), "Start button label")
	for key in LANG.CODES:
		var button := _menu.find_child("Language_" + key, true, false) as Button
		_check(button.button_pressed == (key == code), "Language selection " + key)

func _run() -> void:
	root.add_child(_host)
	_host.size = Vector2(1440,810)
	_open()
	_expect(Viewport.MSAA_2X, 1.0)
	_expect_language("en","Settings")
	_check(not FileAccess.file_exists(_path), "Opening the menu should not write defaults")

	var old := ConfigFile.new()
	old.set_value("graphics", "msaa_3d", Viewport.MSAA_4X)
	old.set_value("graphics", "other", 17)
	_check(old.save(_path) == OK, "Could not create temporary graphics config")
	_open()
	_expect(Viewport.MSAA_4X, 1.0)
	await _check_layout()
	_press("Settings")
	_select("Language_ru")
	_expect_language("ru","Настройки")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape,true)
	_check(not _menu.find_child("Graphics",true,false).is_visible_in_tree(), "Esc should close settings")
	_open()
	_expect_language("ru","Настройки")
	await _check_layout()
	_press("Settings")
	await process_frame
	await process_frame
	var panel := _menu.find_child("Graphics", true, false) as Control
	var before := panel.get_global_rect()
	var canvas := panel.get_global_transform_with_canvas()
	_select("RenderScale125")
	_expect(Viewport.MSAA_4X, 1.25)
	await process_frame
	_check(panel.get_global_rect() == before and panel.get_global_transform_with_canvas() == canvas, "3D scale changed the UI")
	for index in MENU.MSAA_MODES.size():
		_select("MSAA%d" % index)
		_expect(MENU.MSAA_MODES[index], 1.25)
	_open()
	_expect(Viewport.MSAA_4X, 1.25)
	_expect_language("ru","Настройки")
	_press("Settings")
	_select("Language_en")
	_expect_language("en","Settings")
	_select("RenderScale100")
	_expect(Viewport.MSAA_4X, 1.0)
	_open()
	_expect(Viewport.MSAA_4X, 1.0)

	_expect_language("en","Settings")
	var saved := ConfigFile.new()
	_check(saved.load(_path) == OK and saved.get_value("graphics","other",0) == 17, "Unrelated graphics setting was lost")
	saved.set_value("interface", "language", "invalid")
	saved.set_value("graphics", "scaling_3d_scale", 9.0)
	_check(saved.save(_path) == OK, "Could not write invalid scale fixture")
	_open()
	_expect(Viewport.MSAA_4X, 1.0)
	_expect_language("en","Settings")
	saved.set_value("graphics", "scaling_3d_scale", 1.25)
	saved.set_value("graphics", "msaa_3d", "invalid")
	_check(saved.save(_path) == OK, "Could not write invalid MSAA fixture")
	_open()
	_expect(Viewport.MSAA_2X, 1.25)
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(_path)) == OK, "Could not remove temporary graphics config")
	print("RU/EN, 3D scale 100/125%, MSAA, layout, save and reload ok=", _failures.is_empty())
	quit(0 if _failures.is_empty() else 1)
