extends Control
## Entered from gameplay only. Other modals own their own Escape handling.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GUIDES := [
	["WASD   /   Shift", "Движение и бег"],
	["Пробел", "Прыжок"],
	["V", "Вид камеры"],
	["Колесо / Shift + колесо", "Масштаб / страницы карт"],
	["G / Shift+G", "Зов от костра / от героя"],
	["Левая кнопка", "Удар или установка"],
	["Правая кнопка", "Рывок или отмена постройки"],
	["H   /   F", "Навыки или смена оружия"],
	["3–9, 0", "Установка или улучшение"],
	["2", "Стена · веди ЛКМ, 1–3 с"],
	["Колесо мыши / R", "Поворот · с Shift точнее"],
	["У (E)", "Бесплатный ремонт · до 5 с"],
	["Й (Q)", "Разобрать за 0,5 секунды"],
	["Z   /   X", "Мощь или контроль"],
	["C", "Слияние башен"],
	["Tab", "Журнал рецептов"],
	["F3", "Инженерное меню"],
	["Enter", "Начать волну досрочно"],
]
var g: Node3D
var opened := false
var old_mouse: Input.MouseMode
var panel := Panel.new()
var guide := Panel.new()
var help_button: Button
var actions := VBoxContainer.new()
var question := VBoxContainer.new()
var prompt := Label.new()
var stats: Label
var resume_button: Button
var settings_button: Button
var settings := preload("res://scenes/settings_menu.gd").new()
var restart_button: Button
var menu_button: Button
var confirm_button: Button
var cancel_button: Button
enum Action {RESTART, MENU, QUIT}
var _action_pending := Action.RESTART

func _label(caption: String, at: Vector2, px: int, tint: Color, display := false, parent: Control = panel) -> Label:
	var label := Label.new()
	label.text = caption
	label.position = at
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_override("font", UI.heading() if display else UI.body())
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _stack(stack: VBoxContainer) -> void:
	panel.add_child(stack)
	stack.position = Vector2(24,92)
	stack.size.x = 266
	stack.add_theme_constant_override("separation", 13)

func _action(stack: VBoxContainer, title: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = title
	UI.button(button, primary, 22 if primary else 18, true, title == "Начать заново")
	button.custom_minimum_size.y = 42 if primary else 38
	stack.add_child(button)
	button.pressed.connect(callback)
	return button

func setup(live: Node3D) -> void:
	name = "PauseMenu"
	g = live
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	set_process_input(false)
	panel.add_theme_stylebox_override("panel", UI.oak_box())
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -157
	panel.offset_right = 157
	panel.offset_top = -174
	panel.offset_bottom = 174
	var crest := TextureRect.new()
	crest.texture = UI.HELM
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.position = Vector2(117, -27)
	crest.size = Vector2(80,48)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(crest)
	var title := _label("ПАУЗА",Vector2(12,21),35,UI.TEXT,true)
	title.size.x = 290
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color",UI.INK)
	title.add_theme_constant_override("shadow_offset_y",2)
	stats = _label("",Vector2(12,63),15,UI.MUTED)
	stats.size.x = 290
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stack(actions)
	actions.add_theme_constant_override("separation",10)
	resume_button = _action(actions,"Продолжить",close_menu,true)
	settings_button = _action(actions,"Настройки",_open_settings)
	settings_button.name = "Settings"
	restart_button = _action(actions,"Начать заново",_ask.bind(Action.RESTART))
	menu_button = _action(actions,"Главное меню",_ask.bind(Action.MENU))
	_stack(question)
	prompt.add_theme_font_override("font",UI.body())
	prompt.add_theme_font_size_override("font_size",18)
	prompt.add_theme_color_override("font_color",UI.TEXT)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size.y = 92
	question.add_child(prompt)
	cancel_button = _action(question,"Отмена",_cancel,true)
	confirm_button = _action(question,"",_confirm)
	_label("Esc   Назад",Vector2(27,308),14,UI.MUTED)
	help_button = Button.new()
	help_button.text = "F1   Управление"
	UI.button(help_button, false, 14, true)
	help_button.position = Vector2(146,300)
	help_button.size = Vector2(142,32)
	help_button.pressed.connect(_toggle_guide)
	panel.add_child(help_button)
	guide.add_theme_stylebox_override("panel", UI.oak_box())
	add_child(guide)
	guide.set_anchors_preset(Control.PRESET_CENTER)
	guide.offset_left = panel.offset_right + 16
	guide.offset_right = guide.offset_left + 458
	guide.offset_top = -218
	guide.offset_bottom = 218
	guide.hide()
	_label("УПРАВЛЕНИЕ",Vector2(28,20),22,UI.GOLD,true,guide)
	for i in GUIDES.size():
		var y := 56 + i*20
		_label(GUIDES[i][0],Vector2(28,y),15,UI.MINT,false,guide)
		_label(GUIDES[i][1],Vector2(202,y),15,UI.TEXT,false,guide)

	add_child(settings)
	settings.setup(g.siege_audio)
	settings.closed.connect(_close_settings)
	settings.exit_requested.connect(_ask.bind(Action.QUIT))
	settings.language_changed.connect(g.refresh_language)

func _open_settings() -> void:
	guide.hide()
	panel.hide()
	settings.open()

func _close_settings() -> void:
	_refresh_stats()
	panel.show()
	settings_button.grab_focus()

func _toggle_guide() -> void:
	guide.visible = not guide.visible

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#06132789"))

func open_menu() -> void:
	if opened or get_tree().paused or not g.play_focused: return
	old_mouse = Input.mouse_mode
	if g.engineering and g.engineering.alt_cursor:
		old_mouse = Input.MOUSE_MODE_CAPTURED
		g.engineering.alt_cursor = false
	g.cancel_melee_input()
	g.build.cancel_dismantle()
	opened = true
	g.preview.hide()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_stats()
	move_to_front()
	guide.hide()
	show()
	_cancel()
	set_process_input(true)

func close_menu() -> void:
	if not opened: return
	if settings.visible: settings.close()
	opened = false
	set_process_input(false)
	get_viewport().gui_release_focus()
	hide()
	get_tree().paused = false
	g.preview.visible = g.shortcuts_open
	Input.mouse_mode = old_mouse

func _ask(action: Action) -> void:
	_action_pending = action
	match action:
		Action.RESTART:
			prompt.text = LANG.t("Начать заново?")
			confirm_button.text = "Начать заново"
		Action.MENU:
			prompt.text = LANG.t("Выйти в главное меню?")
			confirm_button.text = "Выйти в меню"
		Action.QUIT:
			settings.close()
			prompt.text = LANG.t("Выйти из игры?")
			confirm_button.text = "Выйти из игры"
	prompt.text += LANG.t("\nПрогресс текущего забега будет потерян.")
	actions.hide()
	question.show()
	cancel_button.grab_focus()

func _cancel() -> void:
	var return_to_settings := question.visible and _action_pending == Action.QUIT
	question.hide()
	actions.show()
	if return_to_settings:
		_open_settings()
		settings.find_child("ExitGame",true,false).grab_focus()
	else:
		resume_button.grab_focus()

func _confirm() -> void:
	if not opened or not question.visible: return
	if _action_pending == Action.QUIT:
		get_tree().quit()
		return
	close_menu()
	if _action_pending == Action.RESTART: g.restart_fort.emit(false)
	else: g.return_to_menu.emit()

func _refresh_stats() -> void:
	stats.text = LANG.t("Натиск %02d   ·   Побеждено %d") % [g.siege.wave,g.arcade_horde.total_kills]

func _input(event: InputEvent) -> void:
	if settings.visible: return
	if not event is InputEventKey: return
	if event.physical_keycode == KEY_F1 or event.keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo: _toggle_guide()
		return
	if event.physical_keycode != KEY_ESCAPE and event.keycode != KEY_ESCAPE: return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo: return
	if question.visible: _cancel()
	elif guide.visible: guide.hide()
	else: close_menu()

func _exit_tree() -> void:
	if opened: close_menu()
