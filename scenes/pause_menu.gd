extends Control
## Entered from gameplay only. Other modals own their own Escape handling.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GUIDES := [
	["WASD   /   Shift", "Движение и бег"],
	["Пробел", "Прыжок"],
	["Левая кнопка", "Удар или установка"],
	["Правая кнопка", "Отменить строительство"],
	["3–9, 0", "Установка или улучшение"],
	["1   /   2", "Забор или каменная стена"],
	["Колесо мыши / R", "Поворот · с Shift точнее"],
	["У (E)", "Починить постройку"],
	["Й (Q)", "Разобрать за 0,5 секунды"],
	["Z   /   X", "Мощь или контроль"],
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
var sound_button: Button
var sliders := {}
var volume_changed := false
var restart_button: Button
var menu_button: Button
var confirm_button: Button
var cancel_button: Button
var restart := false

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
	UI.button(button, primary, 22 if primary else 18, true, title == LANG.t("Начать заново"))
	button.custom_minimum_size.y = 42 if primary else 34
	stack.add_child(button)
	button.pressed.connect(callback)
	return button

func _volume(group: String, caption: String) -> void:
	var row := HBoxContainer.new()
	actions.add_child(row)
	row.custom_minimum_size.y = 24
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 86
	label.add_theme_font_override("font", UI.body())
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",UI.TEXT)
	row.add_child(label)
	var slider := HSlider.new()
	sliders[group] = slider
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.value = g.siege_audio.levels[group]
	UI.slider(slider)
	row.add_child(slider)
	var amount := Label.new()
	amount.custom_minimum_size.x = 45
	amount.add_theme_font_override("font", UI.body())
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.add_theme_color_override("font_color",UI.MINT)
	amount.add_theme_font_size_override("font_size",16)
	amount.text = "%d%%" % slider.value
	row.add_child(amount)
	slider.value_changed.connect(func(value: float):
		amount.text = "%d%%" % value
		g.siege_audio.set_level(group,roundi(value))
		volume_changed = true)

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
	panel.offset_top = -201
	panel.offset_bottom = 201
	var crest := TextureRect.new()
	crest.texture = UI.HELM
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.position = Vector2(117, -27)
	crest.size = Vector2(80,48)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(crest)
	var title := _label(LANG.t("ПАУЗА"),Vector2(12,21),35,UI.TEXT,true)
	title.size.x = 290
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color",UI.INK)
	title.add_theme_constant_override("shadow_offset_y",2)
	stats = _label("",Vector2(12,63),15,UI.MUTED)
	stats.size.x = 290
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stack(actions)
	actions.add_theme_constant_override("separation",7)
	resume_button = _action(actions,LANG.t("Продолжить"),close_menu,true)
	sound_button = _action(actions,"",_toggle_sound)
	_volume("effects",LANG.t("Эффекты"))
	_volume("nature",LANG.t("Окружение"))
	_volume("music",LANG.t("Музыка"))
	restart_button = _action(actions,LANG.t("Начать заново"),_ask.bind(true))
	menu_button = _action(actions,LANG.t("Главное меню"),_ask.bind(false))
	_stack(question)
	prompt.add_theme_font_override("font",UI.body())
	prompt.add_theme_font_size_override("font_size",18)
	prompt.add_theme_color_override("font_color",UI.TEXT)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size.y = 92
	question.add_child(prompt)
	cancel_button = _action(question,LANG.t("Отмена"),_cancel,true)
	confirm_button = _action(question,"",_confirm)
	_label(LANG.t("Esc   Назад"),Vector2(27,362),14,UI.MUTED)
	help_button = Button.new()
	help_button.text = LANG.t("F1   Управление")
	UI.button(help_button, false, 14, true)
	help_button.position = Vector2(146,354)
	help_button.size = Vector2(142,32)
	help_button.pressed.connect(_toggle_guide)
	panel.add_child(help_button)
	guide.add_theme_stylebox_override("panel", UI.oak_box())
	add_child(guide)
	guide.set_anchors_preset(Control.PRESET_CENTER)
	guide.offset_left = panel.offset_right + 16
	guide.offset_right = guide.offset_left + 458
	guide.offset_top = panel.offset_top
	guide.offset_bottom = panel.offset_bottom
	guide.hide()
	_label(LANG.t("УПРАВЛЕНИЕ"),Vector2(28,20),22,UI.GOLD,true,guide)
	for i in GUIDES.size():
		var y := 59 + i*25
		_label(LANG.t(GUIDES[i][0]),Vector2(28,y),15,UI.MINT,false,guide)
		_label(LANG.t(GUIDES[i][1]),Vector2(190,y),15,UI.TEXT,false,guide)

func _toggle_guide() -> void:
	guide.visible = not guide.visible

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#1c0d082e"))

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
	stats.text = LANG.t("Натиск %02d   ·   Побеждено %d") % [g.siege.wave,g.arcade_horde.total_kills]
	_update_sound()
	move_to_front()
	guide.hide()
	show()
	_cancel()
	set_process_input(true)

func close_menu() -> void:
	if not opened: return
	if volume_changed:
		g.siege_audio.save_levels()
		volume_changed = false
	opened = false
	set_process_input(false)
	get_viewport().gui_release_focus()
	hide()
	get_tree().paused = false
	g.preview.visible = g.shortcuts_open
	Input.mouse_mode = old_mouse

func _ask(again: bool) -> void:
	restart = again
	prompt.text = (LANG.t("Начать заново?") if restart else LANG.t("Выйти в главное меню?")) + LANG.t("\nПрогресс текущего забега будет потерян.")
	confirm_button.text = LANG.t("Начать заново") if restart else LANG.t("Выйти в меню")
	actions.hide()
	question.show()
	cancel_button.grab_focus()

func _cancel() -> void:
	question.hide()
	actions.show()
	resume_button.grab_focus()

func _confirm() -> void:
	if not opened or not question.visible: return
	close_menu()
	if restart: g.restart_fort.emit(false)
	else: g.return_to_menu.emit()

func _toggle_sound() -> void:
	g.siege_audio.toggle()
	_update_sound()

func _update_sound() -> void:
	sound_button.text = LANG.t("Включить звук") if g.siege_audio.muted else LANG.t("Выключить звук")

func _input(event: InputEvent) -> void:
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
