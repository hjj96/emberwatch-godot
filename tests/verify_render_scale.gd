extends SceneTree
## Exercise the real menu with a disposable config, including pre-scale saves.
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

func _select(id: String) -> void:
	var button := _menu.find_child(id, true, false) as Button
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
		var panel := _menu.find_child("Graphics", true, false) as Control
		var bounds := panel.get_global_rect()
		_check(_host.get_global_rect().encloses(bounds), "Graphics panel out of bounds at %s" % dims)
		for id in ["MainMode","TowerForge"]:
			var other := _menu.find_child(id, true, false) as Control
			_check(not other.get_global_rect().intersects(bounds), "Graphics panel obscures "+id)
		for child in panel.find_children("*","Button",true,false):
			_check(bounds.encloses(child.get_global_rect()), "Option outside graphics panel: "+str(child.name))

func _run() -> void:
	root.add_child(_host)
	_host.size = Vector2(1440,810)
	_open()
	_expect(Viewport.MSAA_2X, 1.0)
	_check(not FileAccess.file_exists(_path), "Opening the menu should not write defaults")

	var old := ConfigFile.new()
	old.set_value("graphics", "msaa_3d", Viewport.MSAA_4X)
	old.set_value("graphics", "other", 17)
	_check(old.save(_path) == OK, "Could not create temporary graphics config")
	_open()
	_expect(Viewport.MSAA_4X, 1.0)
	await _check_layout()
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
	_select("RenderScale100")
	_expect(Viewport.MSAA_4X, 1.0)
	_open()
	_expect(Viewport.MSAA_4X, 1.0)

	var saved := ConfigFile.new()
	_check(saved.load(_path) == OK and saved.get_value("graphics","other",0) == 17, "Unrelated graphics setting was lost")
	saved.set_value("graphics", "scaling_3d_scale", 9.0)
	_check(saved.save(_path) == OK, "Could not write invalid scale fixture")
	_open()
	_expect(Viewport.MSAA_4X, 1.0)
	saved.set_value("graphics", "scaling_3d_scale", 1.25)
	saved.set_value("graphics", "msaa_3d", "invalid")
	_check(saved.save(_path) == OK, "Could not write invalid MSAA fixture")
	_open()
	_expect(Viewport.MSAA_2X, 1.25)
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(_path)) == OK, "Could not remove temporary graphics config")
	print("3D scale 100/125%, MSAA, layout, save and reload ok=", _failures.is_empty())
	quit(0 if _failures.is_empty() else 1)
